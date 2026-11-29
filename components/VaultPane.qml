import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string vaultPath: ""
    property string dailyFolder: ""
    property bool configured: false
    property bool initialized: false
    function restore() { if (!initialized && !busy) { initialized = true; request("settings", "") } else if (initialized) refreshList() }
    property bool refreshPending: false
    function refreshList() {
        if (!configured) return
        if (busy) { refreshPending = true; return }
        refreshPending = false
        request("list", "")
    }
    onBusyChanged: if (!busy && refreshPending) Qt.callLater(function() { pane.refreshList() })
    property var notes: []
    property string activeNote: ""
    property string noteRevision: ""
    property string savedText: ""
    property bool dirty: preview.text !== savedText
    property string sentNoteText: ""
    function saveNote() {
        if (!configured || busy || !noteRevision || !dirty) return
        sentNoteText = preview.text
        request("edit", JSON.stringify({path:activeNote,revision:noteRevision,content:sentNoteText}))
    }
    property string operation: ""
    property string submittedText: ""
    property string adapterPath: Qt.resolvedUrl("../providers/vault.py").toString().replace(/^file:\/\//, "")
    function request(op, value) {
        if (busy || (op !== "settings" && !vaultPath.trim())) return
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
                if (pane.operation === "settings" || pane.operation === "configure") {
                    pane.vaultPath = result.vault
                    pane.dailyFolder = result.dailyFolder
                    pathInput.text = result.vault
                    folderInput.text = result.dailyFolder
                    pane.configured = !!result.vault
                    if (pane.configured) Qt.callLater(function() { pane.request("list", "") })
                    else pane.detail = "Choose your vault"
                } else if (pane.operation === "list") {
                    pane.notes = result.items
                    pane.detail = result.items.length + " Markdown files"
                } else if (pane.operation === "read") {
                    pane.noteRevision = result.revision
                    pane.savedText = result.content
                    preview.text = result.content
                    pane.detail = pane.activeNote
                } else if (pane.operation === "edit") {
                    pane.noteRevision = result.revision
                    pane.savedText = pane.sentNoteText
                    pane.detail = "Saved · " + pane.activeNote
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
            }
            Button {
                text: "Load"
                enabled: !pane.busy && !pane.dirty
                onClicked: {
                    pane.noteRevision = ""
                    pane.savedText = ""
                    pane.configured = false
                    pane.vaultPath = pathInput.text
                    pane.notes = []
                    pane.activeNote = ""
                    preview.clear()
                    pane.request("configure", folderInput.text)
                }
            }
        }
        TextField { id: folderInput; Layout.fillWidth: true; placeholderText: "Daily folder (relative; blank = vault root)"; enabled: !pane.busy }
        RowLayout {
            Layout.fillWidth: true
            TextField { id: filter; Layout.fillWidth: true; placeholderText: "Filter Markdown files" }
            Button { text: "Refresh"; enabled: pane.configured && !pane.busy; onClicked: pane.refreshList() }
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: pane.notes.filter(n => n.toLowerCase().includes(filter.text.toLowerCase()))
            delegate: ItemDelegate {
                required property string modelData
                width: ListView.view.width
                text: modelData
                enabled: !pane.busy && !pane.dirty
                onClicked: {
                    pane.noteRevision = ""
                    pane.savedText = ""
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
                readOnly: !pane.noteRevision || pane.busy
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) { pane.saveNote(); event.accepted = true }
                }
                wrapMode: TextEdit.Wrap
                color: pane.foreground
                textFormat: TextEdit.PlainText
                placeholderText: "Select a note"
            }
        }
        RowLayout {
            Button { text: "Save note"; enabled: pane.dirty && !!pane.noteRevision && !pane.busy; onClicked: pane.saveNote() }
            Button { text: "Discard edits"; visible: pane.dirty; enabled: !pane.busy; onClicked: discardDialog.open() }
        }
        Dialog { id: discardDialog; title: "Discard unsaved note changes?"; modal: true; standardButtons: Dialog.Yes | Dialog.No; onAccepted: preview.text = pane.savedText }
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
            enabled: !pane.busy && pane.configured && capture.text.trim().length > 0
            onClicked: {
                pane.submittedText = capture.text
                pane.request("capture", capture.text)
            }
        }
    }
}
