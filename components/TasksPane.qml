import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property var tasks: []
    property var projects: []
    function projectFor(id) { return projects.find(p => p.id === id) }
    property string updated: ""
    property bool stale: false
    property string operation: "list"
    property var selectedTask: null
    property bool mutationUncertain: false
    property string validationError: ""
    function refresh() { request("list", {}) }
    function request(op, payload) {
        if (busy || (op !== "list" && (stale || mutationUncertain))) return
        operation = op
        busy = true
        worker.command = ["python3", decodeURIComponent(Qt.resolvedUrl("../providers/ticktick.py").toString().replace(/^file:\/\//, "")), op, JSON.stringify(payload)]
        worker.running = true
    }
    Process {
        id: worker
        stdout: StdioCollector { id: output }
        onExited: function(code, exitStatus) {
            pane.busy = false
            try {
                let response = JSON.parse(output.text)
                if (code !== 0 || !response.ok) {
                    pane.stale = true
                    if (pane.operation !== "list") pane.mutationUncertain = true
                    pane.detail = (pane.updated ? "Stale · " : "") + (response.error || "Request failed")
                    return
                }
                if (pane.operation !== "list") {
                    pane.mutationUncertain = true
                    if (editor.opened) editor.close()
                    pane.detail = "Operation acknowledged · refreshing"
                    Qt.callLater(pane.refresh)
                    return
                }
                pane.mutationUncertain = false
                pane.stale = false
                pane.tasks = response.items
                pane.projects = response.projects || []
                pane.updated = new Date().toLocaleTimeString()
                pane.detail = pane.tasks.length + " open tasks · " + pane.updated + (response.projectError ? " · " + response.projectError : "")
            } catch (e) {
                pane.stale = true
                if (pane.operation !== "list") pane.mutationUncertain = true
                pane.detail = "Invalid provider response · refresh before retrying"
            }
        }
    }
    function edit(task) {
        validationError = ""
        selectedTask = task
        titleInput.text = task ? task.title : ""
        projectInput.currentIndex = task ? projects.findIndex(p => p.id === task.projectId) : -1
        dueInput.text = ""
        priorityInput.currentIndex = task ? Math.max(0,[0,1,3,5].indexOf(Number(task.priority))) : 0
        clearDue.checked = false
        editor.open()
    }
    Dialog {
        id: editor
        parent: Overlay.overlay
        palette.window: pane.surface
        palette.base: "#252a2e"
        palette.text: pane.foreground
        palette.windowText: pane.foreground
        palette.button: "#30363a"
        palette.buttonText: pane.foreground
        palette.placeholderText: pane.muted
        palette.highlight: "#638a72"
        palette.highlightedText: "#ffffff"
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 24)
        modal: true
        title: pane.selectedTask ? "Edit TickTick task" : "New TickTick task"
        closePolicy: Popup.NoAutoClose
        ColumnLayout {
            width: parent.width
            TextField { id: titleInput; Layout.fillWidth: true; placeholderText: "Task title"; enabled: !pane.busy }
            ComboBox {
                id: projectInput
                Layout.fillWidth: true
                model: pane.projects
                textRole: "name"
                valueRole: "id"
                displayText: pane.selectedTask ? (pane.projectFor(pane.selectedTask.projectId)?.name || "Existing project") : currentIndex < 0 ? "Select a project" : currentText
                enabled: !pane.busy && !pane.selectedTask
            }
            TextField { id: dueInput; Layout.fillWidth: true; placeholderText: "Due: YYYY-MM-DD HH:mm (local)"; enabled: !pane.busy && !clearDue.checked }
            CheckBox { id: clearDue; text: "Remove existing due date"; visible: !!pane.selectedTask; enabled: !pane.busy }
            ComboBox { id: priorityInput; Layout.fillWidth: true; model: ["None","Low","Medium","High"]; enabled: !pane.busy }
            Text { id: validation; Layout.fillWidth: true; wrapMode: Text.Wrap; color: pane.foreground; text: pane.stale ? pane.detail + "\nClose and refresh before retrying." : pane.validationError }
            RowLayout {
                Button {
                    text: "Save"
                    enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && titleInput.text.trim().length > 0 && (!!pane.selectedTask || projectInput.currentIndex >= 0)
                    onClicked: {
                        let p = {title: titleInput.text, projectId: pane.selectedTask ? pane.selectedTask.projectId : projectInput.currentValue, priority: [0,1,3,5][priorityInput.currentIndex]}
                        if (pane.selectedTask) p.id = pane.selectedTask.id
                        if (clearDue.checked) p.due = ""
                        else if (dueInput.text.trim()) {
                            let m = /^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$/.exec(dueInput.text.trim())
                            if (!m) { pane.validationError = "Use YYYY-MM-DD HH:mm"; return }
                            let d = new Date(+m[1],+m[2]-1,+m[3],+m[4],+m[5])
                            if (d.getFullYear() !== +m[1] || d.getMonth() !== +m[2]-1 || d.getDate() !== +m[3] || d.getHours() !== +m[4] || d.getMinutes() !== +m[5]) { pane.validationError = "Invalid date"; return }
                            p.due = d.toISOString().replace(/\.\d{3}Z$/, "Z")
                        }
                        pane.request(pane.selectedTask ? "update" : "create", p)
                    }
                }
                Button { text: "Close"; enabled: !pane.busy; onClicked: editor.close() }
            }
        }
    }
    Dialog {
        id: confirmDelete
        parent: Overlay.overlay
        palette.window: pane.surface
        palette.base: "#252a2e"
        palette.text: pane.foreground
        palette.windowText: pane.foreground
        palette.button: "#30363a"
        palette.buttonText: pane.foreground
        palette.placeholderText: pane.muted
        palette.highlight: "#638a72"
        palette.highlightedText: "#ffffff"
        anchors.centerIn: parent
        modal: true
        title: "Delete TickTick task?"
        width: Math.min(360, parent.width - 24)
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: { if (pane.selectedTask) pane.request("delete",pane.selectedTask) }
        contentItem: Text { text: pane.selectedTask ? pane.selectedTask.title : ""; textFormat: Text.PlainText; color: pane.foreground; wrapMode: Text.Wrap }
    }
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            TextField { id: filter; Layout.fillWidth: true; placeholderText: "Search tasks" }
            Button { text: "+"; enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && pane.updated !== "" && pane.projects.length > 0; onClicked: pane.edit(null) }
            Button { text: "Refresh"; enabled: !pane.busy; onClicked: pane.refresh() }
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: pane.tasks.filter(t => t.title.toLowerCase().includes(filter.text.toLowerCase()))
            delegate: Column {
                required property var modelData
                width: ListView.view.width
                spacing: 3
                Text { width: parent.width; text: modelData.title; color: pane.foreground; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
                Text { width: parent.width; visible: modelData.due !== ""; text: modelData.due; color: pane.muted; font.pixelSize: 11; textFormat: Text.PlainText }
                Text { width: parent.width; text: pane.projectFor(modelData.projectId)?.name || ""; color: pane.projectFor(modelData.projectId)?.color || pane.muted; font.pixelSize: 11; textFormat: Text.PlainText }
                RowLayout {
                    width: parent.width
                    Button { text: "Complete"; enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && !!modelData.id && !!modelData.projectId; onClicked: pane.request("complete",modelData) }
                    Button { text: "Edit"; enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && !!modelData.id && !!modelData.projectId; onClicked: pane.edit(modelData) }
                    Button { text: "Delete"; enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && !!modelData.id && !!modelData.projectId; onClicked: { pane.selectedTask = modelData; confirmDelete.open() } }
                }
                Rectangle { width: parent.width; height: 1; color: pane.outline }
            }
        }
    }
}
