import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PanelFrame {
    id: pane
    required property var account
    property bool active: false
    // "" is the Inbox (notes without a [[list]] link); other values are server list names.
    property string selectedList: ""
    property string loadedList: ""
    property bool loaded: false
    property var notes: []
    property var lists: []
    property int noteCount: 0
    property string submittedSignature: ""
    property string submittedBody: ""
    property string operationKey: ""
    property bool refreshPending: false
    property string message: ""
    property alias draft: editor.text
    readonly property bool canRead: account.connected && account.capabilities.dumpRead === true
    readonly property bool canWrite: account.connected && account.capabilities.dumpWrite === true
    readonly property var scopes: [""].concat(lists)
    readonly property string scopeName: selectedList === "" ? qsTr("Inbox") : selectedList

    busy: account.busy
    // Panel.qml assigns an initial detail; the Binding keeps the live status authoritative.
    Binding {
        target: pane
        property: "detail"
        value: !pane.account.connected ? qsTr("Connect Nitorel in Settings")
          : !pane.canRead && !pane.canWrite ? qsTr("Dump is unavailable on the connected Nitorel service")
          : pane.message !== "" ? pane.message
          : !pane.canRead ? qsTr("Authorize Dump read access in Settings to browse notes")
          : pane.loaded ? (pane.noteCount === 1 ? qsTr("%1 · 1 note").arg(pane.scopeName) : qsTr("%1 · %2 notes").arg(pane.scopeName).arg(pane.noteCount))
          : qsTr("Loading %1").arg(pane.scopeName)
    }

    function same(a, b) {
        return a.toLocaleLowerCase() === b.toLocaleLowerCase();
    }
    function refresh() {
        if (active && canRead)
            refreshPending = !account.request("dump-list", {
                list: selectedList
            });
    }
    function selectList(name) {
        if (same(name, selectedList) && loaded)
            return refresh();
        selectedList = name;
        message = "";
        loaded = false;
        notes = [];
        targetInput.currentIndex = Math.max(0, scopes.findIndex(scope => same(scope, name)));
        refresh();
    }
    function focusDraft() {
        editor.forceActiveFocus();
    }
    function submit() {
        const body = editor.text;
        if (!canWrite || busy || body.trim().length === 0)
            return;
        const input = {
            text: body,
            list: scopes[targetInput.currentIndex] || "",
            tags: tagsInput.text.split(",").map(value => value.trim().replace(/^#/, "")).filter(value => value)
        };
        const fingerprint = JSON.stringify(input);
        if (!operationKey || fingerprint !== submittedSignature) {
            operationKey = Qt.md5(Date.now() + ":" + Math.random());
            submittedSignature = fingerprint;
        }
        submittedBody = body;
        input.operationId = operationKey;
        message = "";
        if (!account.request("dump-capture", input))
            message = qsTr("Nitorel is busy; try again");
    }
    // Hides the [[link]] for the list being viewed; other links stay readable.
    function displayText(text) {
        return text.replace(/\[\[([^[\]]+?)\]\]/g, (match, name) => same(name.trim(), selectedList) ? "" : name.trim()).replace(/[ \t]+$/gm, "").trim();
    }
    function age(createdAt) {
        if (typeof createdAt !== "number")
            return "";
        const minutes = Math.max(0, Math.floor((Date.now() - createdAt) / 60000));
        if (minutes < 1)
            return qsTr("now");
        if (minutes < 60)
            return qsTr("%1m").arg(minutes);
        if (minutes < 1440)
            return qsTr("%1h").arg(Math.floor(minutes / 60));
        if (minutes < 10080)
            return qsTr("%1d").arg(Math.floor(minutes / 1440));
        return Qt.formatDate(new Date(createdAt), "d MMM");
    }

    onActiveChanged: if (active)
        refresh()
    Connections {
        target: pane.account
        function onAccountChanged() {
            pane.notes = [];
            pane.lists = [];
            pane.noteCount = 0;
            pane.loaded = false;
            pane.selectedList = "";
            pane.message = "";
            pane.refresh();
        }
        function onFinished(operation, result) {
            if (operation === "dump-list") {
                if (!result.ok)
                    pane.message = result.error;
                else if (!pane.same(result.data.list, pane.selectedList))
                    pane.refreshPending = true; // A response for a list the user already left.
                else {
                    const target = pane.scopes[targetInput.currentIndex] || "";
                    pane.lists = result.data.lists;
                    pane.notes = result.data.items;
                    pane.noteCount = result.data.count;
                    pane.loadedList = result.data.list;
                    pane.loaded = true;
                    pane.message = "";
                    targetInput.currentIndex = Math.max(0, pane.scopes.findIndex(scope => pane.same(scope, target)));
                    if (pane.selectedList !== "" && !pane.lists.some(name => pane.same(name, pane.selectedList))) {
                        pane.selectedList = "";
                        pane.loaded = false;
                        pane.refreshPending = true;
                    }
                }
            } else if (operation === "dump-capture") {
                if (result.ok) {
                    if (editor.text === pane.submittedBody)
                        editor.clear();
                    pane.operationKey = "";
                    const saved = result.data.list || "";
                    if (!pane.same(saved, pane.selectedList)) {
                        pane.selectedList = saved;
                        pane.loaded = false;
                        pane.notes = [];
                    }
                    pane.message = qsTr("Saved to %1").arg(saved || qsTr("Inbox"));
                    savedNotice.notice = pane.message;
                    savedNotice.restart();
                    pane.refreshPending = true;
                } else
                    pane.message = result.error;
            }
            if (pane.refreshPending && pane.active)
                Qt.callLater(pane.refresh);
        }
    }
    Timer {
        id: savedNotice
        interval: 4000
        property string notice: ""
        onTriggered: if (pane.message === notice)
            pane.message = ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: pane.rowSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: pane.canRead
            ListView {
                id: scopeBar
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                orientation: ListView.Horizontal
                spacing: 4
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: pane.scopes
                delegate: WorkspaceButton {
                    required property string modelData
                    required property int index
                    readonly property bool current: pane.same(modelData, pane.selectedList)
                    implicitHeight: 26
                    leftPadding: 9
                    rightPadding: 9
                    font.pixelSize: 11
                    font.bold: current
                    primary: current
                    text: index === 0 ? qsTr("Inbox") : modelData
                    enabled: !pane.busy || current
                    Accessible.name: index === 0 ? qsTr("Show Inbox") : qsTr("Show list %1").arg(modelData)
                    onClicked: pane.selectList(modelData)
                }
                onCountChanged: positionViewAtIndex(Math.max(0, pane.scopes.findIndex(scope => pane.same(scope, pane.selectedList))), ListView.Contain)
            }
            WorkspaceButton {
                implicitHeight: 26
                text: "↻"
                font.pixelSize: 13
                enabled: !pane.busy
                Accessible.name: qsTr("Refresh %1").arg(pane.scopeName)
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Refresh")
                onClicked: pane.refresh()
            }
        }

        ListView {
            id: noteList
            visible: pane.canRead
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 40
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: pane.notes
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }
            delegate: Rectangle {
                required property var modelData
                width: ListView.view.width
                implicitHeight: row.implicitHeight + 10
                radius: 4
                color: hover.hovered ? pane.elevated : "transparent"
                HoverHandler {
                    id: hover
                }
                RowLayout {
                    id: row
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 8
                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 6
                        implicitWidth: 4
                        implicitHeight: 4
                        radius: 2
                        color: pane.accent
                    }
                    Text {
                        Layout.fillWidth: true
                        text: pane.displayText(modelData.text) || modelData.text
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        color: pane.foreground
                        font.pixelSize: 12
                    }
                    Text {
                        Layout.alignment: Qt.AlignTop
                        text: pane.age(modelData.createdAt)
                        textFormat: Text.PlainText
                        color: pane.muted
                        font.pixelSize: 10
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 16
                visible: pane.loaded && pane.notes.length === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: pane.selectedList === "" ? qsTr("Inbox is clear") : qsTr("No open notes in %1").arg(pane.selectedList)
                color: pane.muted
                font.pixelSize: 12
            }
            Text {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                visible: pane.loaded && pane.noteCount > pane.notes.length && noteList.atYEnd
                text: qsTr("Showing %1 of %2").arg(pane.notes.length).arg(pane.noteCount)
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 10
            }
        }

        Item {
            visible: !pane.canRead
            Layout.fillHeight: true
        }

        Rectangle {
            visible: pane.canWrite
            Layout.fillWidth: true
            implicitHeight: 1
            color: pane.outline
        }

        ScrollView {
            visible: pane.canWrite || editor.text.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: pane.expanded ? 120 : 56
            Layout.maximumHeight: pane.expanded ? 200 : 80
            WorkspaceEditor {
                id: editor
                placeholderText: qsTr("Capture a thought…  Ctrl+Enter to save")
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

        RowLayout {
            visible: pane.canWrite
            Layout.fillWidth: true
            spacing: 4
            WorkspaceSelect {
                id: targetInput
                Layout.fillWidth: true
                Layout.preferredWidth: 3
                implicitHeight: 28
                model: pane.scopes.map((name, index) => index === 0 ? qsTr("Inbox") : name)
                enabled: !pane.busy
                Accessible.name: qsTr("Save to list")
                ToolTip.visible: hovered && !popup.visible
                ToolTip.text: qsTr("Save to list")
            }
            WorkspaceField {
                id: tagsInput
                Layout.fillWidth: true
                Layout.preferredWidth: 3
                implicitHeight: 28
                placeholderText: qsTr("tags, comma separated")
                enabled: !pane.busy
                onAccepted: pane.submit()
            }
            WorkspaceButton {
                implicitHeight: 28
                primary: true
                text: qsTr("Save")
                enabled: pane.canWrite && !pane.busy && editor.text.trim().length > 0
                onClicked: pane.submit()
            }
        }
    }
}
