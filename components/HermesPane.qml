import QtQuick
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
                pane.detail = result.error;
                if (operation === "list")
                    pane.connected = false;
                pane.loadingNew = false;
                return;
            }
            if (operation === "list") {
                pane.sessions = result.sessions;
                pane.connected = true;
                pane.detail = qsTr("Hermes gateway connected");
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
            pane.toolStatus = result.ok ? (operation === "stop" ? qsTr("Stop requested") : qsTr("Approval sent")) : result.error;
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
                        pane.toolStatus = qsTr("Running %1").arg(data.tool_name);
                    else if (data.event === "tool.completed")
                        pane.toolStatus = qsTr("Finished %1").arg(data.tool_name);
                    else if (data.event === "tool.failed")
                        pane.toolStatus = qsTr("Tool failed · %1").arg(data.tool_name);
                    else if (data.event === "approval.request") {
                        pane.approval = data;
                        pane.runId = data.run_id || pane.runId;
                        pane.toolStatus = qsTr("Hermes is waiting for an approval");
                    } else if (data.event?.startsWith("run."))
                        pane.terminalStatus = data.event;
                    else if (data.ok === false)
                        pane.detail = data.error;
                } catch (error) {
                    pane.detail = qsTr("Hermes sent an unreadable event");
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
                pane.detail = qsTr("Response received");
                Qt.callLater(pane.history);
            } else if (pane.terminalStatus === "run.cancelled") {
                pane.detail = qsTr("Hermes stopped the response");
            } else if (pane.terminalStatus === "run.failed") {
                pane.detail = qsTr("Hermes could not complete the turn");
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            WorkspaceSelect {
                Layout.fillWidth: true
                model: pane.sessions
                textRole: "title"
                valueRole: "id"
                displayText: pane.sessionId ? (pane.sessions.find(item => item.id === pane.sessionId)?.title || qsTr("Current chat")) : qsTr("Select chat")
                enabled: !pane.busy && pane.sessions.length > 0
                onActivated: {
                    pane.sessionId = currentValue;
                    pane.messages = [];
                    pane.streamText = "";
                    pane.history();
                }
            }
            WorkspaceButton {
                text: qsTr("New")
                enabled: pane.connected && !pane.busy
                onClicked: client.request("new", {})
            }
            WorkspaceButton {
                text: qsTr("Refresh")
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
            ScrollBar.vertical: ScrollBar {}
            delegate: Column {
                width: ListView.view.width
                required property var modelData
                Label {
                    text: modelData.role === "user" ? qsTr("You") : qsTr("Hermes")
                    color: pane.muted
                }
                TextEdit {
                    width: parent.width
                    color: pane.foreground
                    text: modelData.role === "assistant" ? pane.cleanMarkdown(modelData.content) : modelData.content
                    textFormat: modelData.role === "assistant" ? TextEdit.MarkdownText : TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                }
            }
            footer: TextEdit {
                width: timeline.width
                visible: pane.streamText.length > 0
                text: pane.cleanMarkdown(pane.streamText)
                textFormat: TextEdit.MarkdownText
                readOnly: true
                selectByMouse: true
                color: pane.foreground
                wrapMode: TextEdit.Wrap
                onTextChanged: Qt.callLater(timeline.positionViewAtEnd)
            }
        }
        Label {
            visible: pane.connected && pane.messages.length === 0 && !pane.streaming
            text: qsTr("Select a chat or send a message to start one.")
            color: pane.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }
        Label {
            text: pane.toolStatus
            visible: text !== ""
            color: pane.muted
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            WorkspaceEditor {
                id: composer
                placeholderText: pane.connected ? qsTr("Message Hermes") : qsTr("Connect Hermes in Settings")
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
                        pane.submit();
                        event.accepted = true;
                    }
                }
            }
        }
        RowLayout {
            WorkspaceButton {
                text: qsTr("Send")
                enabled: pane.connected && !pane.busy && composer.text.trim().length > 0
                onClicked: pane.submit()
            }
            WorkspaceButton {
                text: qsTr("Review approval")
                visible: !!pane.approval
                onClicked: review.open()
            }
            WorkspaceButton {
                text: qsTr("Stop")
                visible: pane.streaming && pane.runId !== ""
                enabled: !stopClient.busy
                onClicked: stopClient.request("stop", {
                    id: pane.runId
                })
            }
        }
    }
    Dialog {
        id: review
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent.width - 24, 560)
        modal: true
        title: qsTr("Review Hermes approval")
        ColumnLayout {
            width: parent.width
            Label {
                Layout.fillWidth: true
                text: pane.approval?.description || pane.approval?.command || qsTr("Review this request in Hermes.")
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
            }
            RowLayout {
                Repeater {
                    model: [
                        {
                            key: "once",
                            label: qsTr("Allow once")
                        },
                        {
                            key: "deny",
                            label: qsTr("Deny")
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
                    text: qsTr("Close")
                    onClicked: review.close()
                }
            }
        }
    }
}
