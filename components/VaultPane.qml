import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string vaultPath: ""
    property var notes: []
    property string activeNote: ""
    property string operation: ""
    property string submittedText: ""
    property string adapterPath: Qt.resolvedUrl("../providers/vault.py").toString().replace(/^file:\/\//, "")
    function request(op, value) {
        if (busy || !vaultPath.trim()) return
        operation = op
        busy = true
        detail = ""
        worker.command = ["python3", decodeURIComponent(adapterPath), vaultPath, op, value || ""]
        worker.running = true
    }
    Process {
        id: worker
        stdout: StdioCollector { id: output }
        onExited: function(code, exitStatus) {
            pane.busy = false
            try {
                let result = JSON.parse(output.text)
                if (!result.ok || code !== 0) {
                    pane.detail = result.error || "Vault request failed"
                    return
                }
                if (pane.operation === "list") {
                    pane.notes = result.items
                    pane.detail = result.items.length + " Markdown files"
                } else if (pane.operation === "read") {
                    preview.text = result.content
                    pane.detail = pane.activeNote
                } else if (pane.operation === "capture") {
                    if (capture.text === pane.submittedText) capture.clear()
                    pane.detail = "Created: " + result.path
                    Qt.callLater(function() { pane.request("list", "") })
                }
            } catch (e) {
                pane.detail = "Vault response failed: " + e
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 5
        RowLayout {
            Layout.fillWidth: true
            TextField {
                id: pathInput
                Layout.fillWidth: true
                placeholderText: "Absolute vault path"
                text: pane.vaultPath
                enabled: !pane.busy
                onEditingFinished: pane.vaultPath = text
            }
            Button {
                text: "Load"
                enabled: !pane.busy
                onClicked: {
                    pane.vaultPath = pathInput.text
                    pane.notes = []
                    pane.activeNote = ""
                    preview.clear()
                    pane.request("list", "")
                }
            }
        }
        TextField { id: filter; Layout.fillWidth: true; placeholderText: "Filter Markdown files" }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: pane.notes.filter(n => n.toLowerCase().includes(filter.text.toLowerCase()))
            delegate: ItemDelegate {
                required property string modelData
                width: ListView.view.width
                text: modelData
                enabled: !pane.busy
                onClicked: {
                    pane.activeNote = modelData
                    preview.clear()
                    pane.request("read", modelData)
                }
            }
        }
        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 100
            TextArea {
                id: preview
                readOnly: true
                wrapMode: TextEdit.Wrap
                color: pane.foreground
                textFormat: TextEdit.PlainText
                placeholderText: "Select a note"
            }
        }
        TextArea {
            id: capture
            Layout.fillWidth: true
            Layout.preferredHeight: 65
            wrapMode: TextEdit.Wrap
            color: pane.foreground
            placeholderText: "New Markdown capture"
        }
        Button {
            text: "Create note"
            enabled: !pane.busy && pane.vaultPath.trim().length > 0 && capture.text.trim().length > 0
            onClicked: {
                pane.submittedText = capture.text
                pane.request("capture", capture.text)
            }
        }
    }
}
