import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io

PanelFrame {
    id: pane
    property var sessions: []
    property var messages: []
    property string sessionId: ""
    property string streamText: ""
    property string submitted: ""
    property string runId: ""
    property string toolStatus: ""
    property string terminalStatus: ""
    property var approval: null
    property bool streaming: false
    property bool connected: false
    property bool notConfigured: false
    needsSetup: notConfigured && !connected
    setupPage: 4
    property bool active: false
    property bool initialized: false
    onActiveChanged: if (active && !initialized) {
        initialized = true;
        Qt.callLater(refresh);
    }
    property bool loadingNew: false

    busy: client.busy || streaming
    function refresh() {
        if (!streaming)
            client.request("list", {});
    }
    function focusComposer() {
        composer.forceActiveFocus();
    }
    function submit() {
        if (busy || !connected || !composer.text.trim() || composer.text.length > 20000)
            return;
        if (!sessionId) {
            loadingNew = true;
            client.request("new", {});
            return;
        }
        submitted = composer.text;
        streamText = "";
        runId = "";
        toolStatus = "";
        terminalStatus = "";
        approval = null;
        streaming = true;
        worker.stdinEnabled = true;
        const path = decodeURIComponent(Qt.resolvedUrl("../providers/hermes.py").toString().replace(/^file:\/\//, ""));
        worker.command = ["python3", path, "send"];
        worker.running = true;
    }
    function cleanMarkdown(value) {
        return value.replace(/</g, "&lt;").replace(/!\[/g, "[");
    }
    function history() {
        if (sessionId)
            client.request("history", {
                session: sessionId
            });
    }

    ProviderProcess {
        id: client
        adapter: "hermes.py"
        onFinished: (operation, result) => {
            if (!result.ok) {
                pane.notConfigured = operation === "list" && result.error === "Connect the Hermes gateway in Settings";
                pane.detail = pane.strings.t(result.error);
                if (operation === "list")
                    pane.connected = false;
                pane.loadingNew = false;
                return;
            }
            if (operation === "list") {
                pane.sessions = result.sessions;
                pane.connected = true;
                pane.detail = strings.t("Hermes gateway connected");
            } else if (operation === "new") {
                pane.sessions = [result.session].concat(pane.sessions);
                pane.sessionId = result.session.id;
                pane.messages = [];
                if (pane.loadingNew) {
                    pane.loadingNew = false;
                    Qt.callLater(pane.submit);
                }
            } else if (operation === "history") {
                pane.messages = result.messages;
                pane.streamText = "";
                Qt.callLater(timeline.positionViewAtEnd);
            }
        }
    }
    ProviderProcess {
        id: stopClient
        adapter: "hermes.py"
        onFinished: (operation, result) => {
            pane.toolStatus = result.ok ? (operation === "stop" ? strings.t("Stop requested") : strings.t("Approval sent")) : result.error;
            if (result.ok && operation === "approval") {
                pane.approval = null;
                review.close();
            }
        }
    }
    Process {
        id: worker
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(line);
                    if (data.event === "run.started")
                        pane.runId = data.run_id;
                    else if (data.event === "assistant.delta")
                        pane.streamText += data.delta;
                    else if (data.event === "assistant.completed")
                        pane.streamText = data.content || pane.streamText;
                    else if (data.event === "tool.started")
                        pane.toolStatus = strings.t("Running %1").arg(data.tool_name);
                    else if (data.event === "tool.completed")
                        pane.toolStatus = strings.t("Finished %1").arg(data.tool_name);
                    else if (data.event === "tool.failed")
                        pane.toolStatus = strings.t("Tool failed · %1").arg(data.tool_name);
                    else if (data.event === "approval.request") {
                        pane.approval = data;
                        pane.runId = data.run_id || pane.runId;
                        pane.toolStatus = strings.t("Hermes is waiting for an approval");
                    } else if (data.event?.startsWith("run."))
                        pane.terminalStatus = data.event;
                    else if (data.ok === false)
                        pane.detail = pane.strings.t(data.error);
                } catch (error) {
                    pane.detail = strings.t("Hermes sent an unreadable event");
                }
            }
        }
        onStarted: {
            write(JSON.stringify({
                session: pane.sessionId,
                text: pane.submitted
            }));
            stdinEnabled = false;
        }
        onExited: function (code) {
            pane.streaming = false;
            pane.runId = "";
            pane.approval = null;
            review.close();
            if (code === 0 && pane.terminalStatus === "run.completed") {
                if (composer.text === pane.submitted)
                    composer.clear();
                pane.detail = strings.t("Response received");
                Qt.callLater(pane.history);
            } else if (pane.terminalStatus === "run.cancelled") {
                pane.detail = strings.t("Hermes stopped the response");
            } else if (pane.terminalStatus === "run.failed") {
                pane.detail = strings.t("Hermes could not complete the turn");
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            WorkspaceSelect {
                Layout.fillWidth: true
                model: pane.sessions
                textRole: "title"
                valueRole: "id"
                displayText: pane.sessionId ? (pane.sessions.find(item => item.id === pane.sessionId)?.title || strings.t("Current chat")) : strings.t("Select chat")
                enabled: !pane.busy && pane.sessions.length > 0
                onActivated: {
                    pane.sessionId = currentValue;
                    pane.messages = [];
                    pane.streamText = "";
                    pane.history();
                }
            }
            WorkspaceButton {
                text: strings.t("New chat")
                enabled: pane.connected && !pane.busy
                onClicked: client.request("new", {})
            }
            WorkspaceButton {
                subtle: true
                text: "↻"
                font.pixelSize: 14
                Accessible.name: strings.t("Refresh chats")
                ToolTip.visible: hovered
                ToolTip.text: strings.t("Refresh")
                enabled: !pane.busy
                onClicked: pane.refresh()
            }
        }
        ListView {
            id: timeline
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: pane.messages
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            onCountChanged: Qt.callLater(positionViewAtEnd)
            delegate: Item {
                id: message
                required property var modelData
                readonly property bool mine: modelData.role === "user"
                width: ListView.view.width
                implicitHeight: bubble.height
                Rectangle {
                    id: bubble
                    anchors.right: message.mine ? parent.right : undefined
                    anchors.left: message.mine ? undefined : parent.left
                    width: Math.min(message.width * (message.mine ? 0.85 : 1), body.implicitWidth + 24)
                    height: body.implicitHeight + 16
                    radius: 10
                    color: message.mine ? Qt.alpha(pane.accent, 0.16) : pane.elevated
                    TextEdit {
                        id: body
                        x: 12
                        y: 8
                        width: Math.min(implicitWidth, message.width * (message.mine ? 0.85 : 1) - 24)
                        color: pane.foreground
                        font.pixelSize: 13
                        text: message.mine ? message.modelData.content : pane.cleanMarkdown(message.modelData.content)
                        textFormat: message.mine ? TextEdit.PlainText : TextEdit.MarkdownText
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                    }
                }
            }
            footer: Item {
                width: timeline.width
                height: pane.streamText.length > 0 ? streamBubble.height + 8 : pane.streaming ? 28 : 0
                Rectangle {
                    id: streamBubble
                    visible: pane.streamText.length > 0
                    y: 8
                    width: Math.min(timeline.width, stream.implicitWidth + 24)
                    height: stream.implicitHeight + 16
                    radius: 10
                    color: pane.elevated
                    TextEdit {
                        id: stream
                        x: 12
                        y: 8
                        width: Math.min(implicitWidth, timeline.width - 24)
                        text: pane.cleanMarkdown(pane.streamText)
                        textFormat: TextEdit.MarkdownText
                        readOnly: true
                        selectByMouse: true
                        color: pane.foreground
                        font.pixelSize: 13
                        wrapMode: TextEdit.Wrap
                        onTextChanged: Qt.callLater(timeline.positionViewAtEnd)
                    }
                }
                Text {
                    textFormat: Text.PlainText
                    visible: pane.streaming && pane.streamText.length === 0
                    y: 10
                    text: strings.t("Hermes is typing…")
                    color: pane.muted
                    font.pixelSize: 11
                    font.italic: true
                }
            }
            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                width: parent.width - 24
                visible: pane.messages.length === 0 && !pane.streaming
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: pane.connected ? strings.t("Select a chat or send a message to start one.") : strings.t("Connect the Hermes gateway in Settings.")
                color: pane.muted
                font.pixelSize: 12
            }
        }
        Text {
            text: pane.toolStatus
            visible: text !== ""
            color: pane.muted
            font.pixelSize: 11
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: composer.activeFocus || composer.text.length > 0 ? 72 : 34
                Behavior on Layout.preferredHeight {
                    NumberAnimation {
                        duration: Commons.Style.duration(120)
                        easing.type: Easing.OutCubic
                    }
                }
                WorkspaceEditor {
                    id: composer
                    placeholderText: pane.connected ? strings.t("Message Hermes  ·  Ctrl+Enter sends") : strings.t("Connect Hermes in Settings")
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    font.pixelSize: 12
                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
                            pane.submit();
                            event.accepted = true;
                        }
                    }
                }
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignBottom
                spacing: 4
                WorkspaceButton {
                    Layout.fillWidth: true
                    text: strings.t("Review")
                    visible: !!pane.approval
                    onClicked: review.open()
                }
                WorkspaceButton {
                    Layout.fillWidth: true
                    danger: true
                    text: strings.t("Stop")
                    visible: pane.streaming && pane.runId !== ""
                    enabled: !stopClient.busy
                    onClicked: stopClient.request("stop", {
                        id: pane.runId
                    })
                }
                WorkspaceButton {
                    Layout.fillWidth: true
                    primary: true
                    text: strings.t("Send")
                    implicitHeight: 34
                    enabled: pane.connected && !pane.busy && composer.text.trim().length > 0
                    onClicked: pane.submit()
                }
            }
        }
    }
    Dialog {
        id: review
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent.width - 24, 560)
        modal: true
        title: strings.t("Review Hermes approval")
        ColumnLayout {
            width: parent.width
            Label {
                Layout.fillWidth: true
                text: pane.approval?.description || pane.approval?.command || strings.t("Review this request in Hermes.")
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
            }
            RowLayout {
                Repeater {
                    model: [
                        {
                            key: "once",
                            label: strings.t("Allow once")
                        },
                        {
                            key: "deny",
                            label: strings.t("Deny")
                        }
                    ]
                    WorkspaceButton {
                        required property var modelData
                        text: modelData.label
                        visible: pane.approval?.choices?.includes(modelData.key) === true
                        enabled: !!pane.approval?.request_id && !!pane.runId && !stopClient.busy
                        onClicked: stopClient.request("approval", {
                            id: pane.runId,
                            requestId: pane.approval.request_id,
                            choice: modelData.key
                        })
                    }
                }
                WorkspaceButton {
                    text: strings.t("Close")
                    onClicked: review.close()
                }
            }
        }
    }
}
