import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string vaultPath: ""
    property string dailyFolder: ""
    property string dailyFormat: "yyyy-MM-dd"
    property string notePath: ""
    property bool active: false
    property bool previewing: false
    property bool externalChange: false
    property string requestBody: ""
    Settings {
        id: preference
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-layout.ini"
        category: "DailyNote"
        property bool autosave: false
    }
    function openToday() {
        day = Qt.formatDate(new Date(), "yyyy-MM-dd")
        if (!dirty && !busy) request("daily-read")
    }
    onActiveChanged: if (active && !dirty) openToday()
    FileView {
        path: pane.notePath && pane.vaultPath ? pane.vaultPath + "/" + pane.notePath : ""
        watchChanges: pane.active && !!pane.notePath
        printErrors: false
        onFileChanged: {
            reload()
            if (pane.busy) return
            if (pane.dirty) pane.externalChange = true
            else pane.request("daily-read")
        }
    }
    Timer {
        id: autosaveTimer
        interval: 2000
        onTriggered: if (pane.active && preference.autosave && pane.dirty && !pane.externalChange && !pane.busy)
            pane.request("daily-save")
    }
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
        running: pane.active
        onTriggered: if (!pane.dirty && !pane.busy) pane.day = Qt.formatDate(new Date(),"yyyy-MM-dd")
    }
    property string targetKey: JSON.stringify([vaultPath,dailyFolder,dailyFormat,day])
    property bool dirty: editor.text !== savedNoteText
    onTargetKeyChanged: autoLoad.restart()
    Timer {
        id: autoLoad
        interval: 250
        onTriggered: if (pane.active && pane.vaultPath && !pane.dirty && !pane.busy && pane.loadedKey !== pane.targetKey) pane.request("daily-read")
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
        let p = {folder:dailyFolder,day:day,format:dailyFormat}
        if (op === "daily-save") { p.content = sentBody; p.revision = revision }
        requestBody = JSON.stringify(p)
        worker.stdinEnabled = true
        worker.command = ["python3",decodeURIComponent(Qt.resolvedUrl("../providers/vault.py").toString().replace(/^file:\/\//,"")),vaultPath,op,"--stdin"]
        worker.running = true
    }
    Process {
        id: worker
        stdout: StdioCollector { id: output }
        onStarted: {
            write(pane.requestBody)
            stdinEnabled = false
            pane.requestBody = ""
        }
        onExited: function(code, exitStatus) {
            pane.busy = false
            try {
                let r = JSON.parse(output.text)
                if (code !== 0 || !r.ok) {
                    pane.detail = pane.strings.t(r.error || "Daily note request failed")
                    if (pane.operation === "daily-save") pane.externalChange = true
                    return
                }
                if (pane.sentKey !== pane.targetKey) { pane.detail = pane.strings.t("Vault or date changed; load the selected note"); return }
                if (pane.operation === "daily-read") {
                    pane.savedNoteText = r.content
                    editor.text = r.content
                    pane.loadedKey = pane.sentKey
                    pane.notePath = r.path
                    pane.externalChange = false
                } else pane.savedNoteText = pane.sentBody
                pane.revision = r.revision
                pane.detail = (pane.operation === "daily-save" ? pane.strings.t("Saved · %1") : pane.strings.t("Loaded · %1")).arg(pane.sentDay)
            } catch(e) { pane.detail = pane.strings.t("Invalid vault response") }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: pane.formatDate(new Date(pane.day + "T12:00:00"), "dddd, d MMMM")
                color: pane.foreground
                font.pixelSize: 13
                font.bold: true
                textFormat: Text.PlainText
            }
            Rectangle {
                visible: pane.dirty
                Layout.leftMargin: 4
                implicitWidth: 7
                implicitHeight: 7
                radius: 3.5
                color: pane.warning
                ToolTip.visible: dirtyHover.hovered
                ToolTip.text: strings.t("Unsaved changes")
                HoverHandler { id: dirtyHover }
            }
            Item { Layout.fillWidth: true }
            WorkspaceButton {
                subtle: true
                checkable: true
                checked: preference.autosave
                text: strings.t("Autosave")
                font.pixelSize: 11
                onToggled: preference.autosave = checked
            }
            WorkspaceButton { subtle: true; text: pane.previewing ? strings.t("Edit") : strings.t("Preview"); enabled: !!pane.loadedKey; onClicked: pane.previewing = !pane.previewing }
            WorkspaceButton {
                subtle: true
                text: strings.t("Obsidian")
                enabled: pane.notePath !== "" && pane.revision !== "missing"
                onClicked: Qt.openUrlExternally("obsidian://open?path=" + encodeURIComponent(pane.vaultPath + "/" + pane.notePath))
            }
            WorkspaceButton { subtle: true; text: "↻"; font.pixelSize: 14; Accessible.name: strings.t("Reload daily note"); ToolTip.visible: hovered; ToolTip.text: strings.t("Reload"); enabled: !pane.busy && !!pane.active && pane.vaultPath && !pane.dirty; onClicked: pane.request("daily-read") }
            WorkspaceButton { subtle: true; danger: true; text: strings.t("Revert"); visible: pane.dirty; enabled: !pane.busy; onClicked: revertDialog.open() }
            WorkspaceButton { primary: true; text: strings.t("Save"); visible: !preference.autosave || pane.dirty; enabled: !pane.busy && pane.loadedKey === pane.targetKey && pane.dirty; onClicked: pane.request("daily-save") }
        }
        Label {
            textFormat: Text.PlainText
            visible: pane.externalChange
            text: strings.t("The note changed on disk. Your draft is still open.")
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: pane.accent
        }
        ScrollView {
            visible: pane.previewing
            Layout.fillWidth: true
            Layout.fillHeight: true
            WorkspaceEditor {
                text: editor.text.replace(/</g, "&lt;").replace(/!\[/g, "[")
                textFormat: TextEdit.MarkdownText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
            }
        }
        ScrollView {
            visible: !pane.previewing
            Layout.fillWidth: true
            Layout.fillHeight: true
            WorkspaceEditor {
                id: editor
                onTextChanged: if (pane.dirty && preference.autosave) autosaveTimer.restart()
                enabled: !pane.busy && pane.loadedKey !== ""
                readOnly: pane.loadedKey !== pane.targetKey
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: "monospace"
                font.pixelSize: 12
                placeholderText: strings.t("Configure the vault in Settings to load today's note")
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
        title: strings.t("Discard unsaved draft?")
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: editor.text = pane.savedNoteText
    }
}
