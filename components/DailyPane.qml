import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string vaultPath: ""
    property string dailyFolder: ""
    property string day: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property string loadedKey: ""
    property string revision: ""
    property string savedNoteText: ""
    property string operation: ""
    property string sentBody: ""
    property string sentKey: ""
    property string sentDay: ""
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: if (!pane.dirty && !pane.busy) pane.day = Qt.formatDate(new Date(),"yyyy-MM-dd")
    }
    property string targetKey: JSON.stringify([vaultPath,dailyFolder,day])
    property bool dirty: editor.text !== savedNoteText
    onTargetKeyChanged: autoLoad.restart()
    Timer {
        id: autoLoad
        interval: 250
        onTriggered: if (pane.vaultPath && !pane.dirty && !pane.busy && pane.loadedKey !== pane.targetKey) pane.request("daily-read")
    }
    function request(op) {
        if (busy || !vaultPath) return
        if (op === "daily-read" && dirty) return
        if (op === "daily-save" && (loadedKey !== targetKey || !revision)) return
        operation = op
        sentKey = targetKey
        sentDay = day
        sentBody = editor.text
        busy = true
        let p = {folder:dailyFolder,day:day}
        if (op === "daily-save") { p.content = sentBody; p.revision = revision }
        worker.command = ["python3",decodeURIComponent(Qt.resolvedUrl("../providers/vault.py").toString().replace(/^file:\/\//,"")),vaultPath,op,JSON.stringify(p)]
        worker.running = true
    }
    Process {
        id: worker
        stdout: StdioCollector { id: output }
        onExited: function(code, exitStatus) {
            pane.busy = false
            try {
                let r = JSON.parse(output.text)
                if (code !== 0 || !r.ok) { pane.detail = r.error || "Daily note request failed"; return }
                if (pane.sentKey !== pane.targetKey) { pane.detail = "Vault or date changed; load the selected note"; return }
                if (pane.operation === "daily-read") {
                    pane.savedNoteText = r.content
                    editor.text = r.content
                    pane.loadedKey = pane.sentKey
                } else pane.savedNoteText = pane.sentBody
                pane.revision = r.revision
                pane.detail = pane.operation === "daily-save" ? "Saved · " + pane.sentDay : "Loaded · " + pane.sentDay
            } catch(e) { pane.detail = "Invalid vault response" }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            Text { text: pane.day; color: pane.muted }
            Item { Layout.fillWidth: true }
            Button { text: "Load"; enabled: !pane.busy && !!pane.vaultPath && !pane.dirty; onClicked: pane.request("daily-read") }
            Button { text: "Save"; enabled: !pane.busy && pane.loadedKey === pane.targetKey && pane.dirty; onClicked: pane.request("daily-save") }
            Button { text: "Revert draft"; visible: pane.dirty; enabled: !pane.busy; onClicked: revertDialog.open() }
        }
        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            TextArea {
                id: editor
                enabled: !pane.busy && pane.loadedKey !== ""
                readOnly: pane.loadedKey !== pane.targetKey
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: "monospace"
                placeholderText: "Configure vault and load daily note"
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
                        pane.request("daily-save")
                        event.accepted = true
                    }
                }
            }
        }
    }
    Dialog {
        id: revertDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: "Discard unsaved draft?"
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: editor.text = pane.savedNoteText
    }
}
