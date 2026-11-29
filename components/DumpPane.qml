import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

CapturePane {
    id: pane
    required property var account
    property bool active: false
    property var inbox: []
    property var lists: []
    property int inboxCount: 0
    property string submittedSignature: ""
    property string submittedBody: ""
    property string operationKey: ""
    property bool refreshPending: false

    available: account.connected && account.capabilities.dumpWrite === true
    busy: account.busy
    function refresh() {
        if (active && account.capabilities.dumpRead === true)
            refreshPending = !account.request("dump-list", {});
    }
    onActiveChanged: if (active)
        refresh()
    onSubmitted: body => {
        const input = {
            text: body,
            list: target.text.trim(),
            tags: tags.text.split(",").map(value => value.trim()).filter(value => value)
        };
        const fingerprint = JSON.stringify(input);
        if (!operationKey || fingerprint !== submittedSignature) {
            operationKey = Qt.md5(Date.now() + ":" + Math.random());
            submittedSignature = fingerprint;
        }
        submittedBody = body;
        input.operationId = operationKey;
        account.request("dump-capture", input);
    }
    Connections {
        target: pane.account
        function onAccountChanged() {
            pane.inbox = [];
            pane.lists = [];
            pane.inboxCount = 0;
            pane.detail = !pane.account.connected ? qsTr("Connect Nitorel in Settings") : pane.account.capabilities.dumpRead ? qsTr("Loading inbox") : qsTr("Dump is unavailable on the connected Nitorel service");
            pane.refresh();
        }
        function onFinished(operation, result) {
            if (operation === "dump-list") {
                if (result.ok) {
                    pane.inbox = result.data.items;
                    pane.inboxCount = result.data.count;
                    pane.lists = result.data.lists || [];
                    pane.detail = qsTr("%1 notes in inbox").arg(pane.inboxCount);
                } else
                    pane.detail = result.error;
            } else if (operation === "dump-capture") {
                if (result.ok) {
                    pane.confirmSaved(pane.submittedBody);
                    pane.operationKey = "";
                    pane.detail = qsTr("Saved to Nitorel Dump");
                    pane.refreshPending = true;
                } else
                    pane.detail = result.error;
            }
            if (pane.refreshPending && pane.active)
                Qt.callLater(pane.refresh);
        }
    }
    headerContent: [
        RowLayout {
            Layout.fillWidth: true
            WorkspaceField {
                id: target
                Layout.fillWidth: true
                placeholderText: qsTr("Inbox or list")
                visible: pane.available
            }
            WorkspaceField {
                id: tags
                Layout.fillWidth: true
                placeholderText: qsTr("Tags, comma separated")
                visible: pane.available
            }
            WorkspaceButton {
                text: qsTr("Refresh")
                visible: pane.account.capabilities.dumpRead === true
                enabled: !pane.busy
                onClicked: pane.refresh()
            }
        },
        ListView {
            visible: pane.inbox.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            clip: true
            model: pane.inbox
            delegate: Label {
                required property var modelData
                width: ListView.view.width
                text: modelData.title || modelData.text || ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: pane.foreground
            }
        }
    ]
}
