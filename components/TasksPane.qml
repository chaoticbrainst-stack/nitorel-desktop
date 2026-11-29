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
    property var dueDate: null
    property bool dueChanged: false
    property date calendarMonth: new Date()
    function chooseDate(d) {
        dueDate = new Date(d.getFullYear(), d.getMonth(), d.getDate(), hourInput.currentIndex, minuteInput.currentIndex)
        dueChanged = true
        calendarVisible.checked = false
    }
    function shiftMonth(n) {
        calendarMonth = new Date(calendarMonth.getFullYear(), calendarMonth.getMonth()+n, 1, 12)
    }
    function calendarDays() {
        let d = new Date(calendarMonth.getFullYear(), calendarMonth.getMonth(), 1, 12)
        d.setDate(1 - (d.getDay()+6)%7)
        return Array.from({length:42}, (_,i) => new Date(d.getFullYear(),d.getMonth(),d.getDate()+i,12))
    }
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
        let existing = task && task.due ? new Date(task.due) : null
        dueDate = existing && !isNaN(existing.getTime()) ? existing : null
        dueChanged = false
        calendarMonth = dueDate || new Date()
        hourInput.currentIndex = dueDate ? dueDate.getHours() : 9
        minuteInput.currentIndex = dueDate ? dueDate.getMinutes() : 0
        calendarVisible.checked = false
        priorityInput.currentIndex = task ? Math.max(0,[0,1,3,5].indexOf(Number(task.priority))) : 0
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
            RowLayout {
                Layout.fillWidth: true
                Button {
                    id: calendarVisible
                    Layout.fillWidth: true
                    checkable: true
                    text: pane.dueDate ? Qt.formatDateTime(pane.dueDate, "dd MMM yyyy, HH:mm") : "Select due date"
                    enabled: !pane.busy
                }
                Button { text: "Today"; enabled: !pane.busy; onClicked: pane.chooseDate(new Date()) }
                Button { text: "Clear"; enabled: !pane.busy && pane.dueDate !== null; onClicked: { pane.dueDate = null; pane.dueChanged = true; calendarVisible.checked = false } }
            }
            ColumnLayout {
                visible: calendarVisible.checked
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    Button { text: "‹"; onClicked: pane.shiftMonth(-1) }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: Qt.formatDate(pane.calendarMonth,"MMMM yyyy"); color: pane.foreground }
                    Button { text: "›"; onClicked: pane.shiftMonth(1) }
                }
                GridLayout {
                    columns: 7
                    Layout.fillWidth: true
                    Repeater {
                        model: ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
                        Text { required property string modelData; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: modelData; color: pane.muted }
                    }
                    Repeater {
                        model: pane.calendarDays()
                        Button {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: String(modelData.getDate())
                            opacity: modelData.getMonth() === pane.calendarMonth.getMonth() ? 1 : 0.45
                            highlighted: pane.dueDate !== null && Qt.formatDate(modelData,"yyyy-MM-dd") === Qt.formatDate(pane.dueDate,"yyyy-MM-dd")
                            onClicked: pane.chooseDate(modelData)
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: pane.dueDate !== null || calendarVisible.checked
                Text { text: "Time"; color: pane.muted }
                ComboBox {
                    id: hourInput
                    Layout.fillWidth: true
                    model: Array.from({length:24},(_,i)=>String(i).padStart(2,"0"))
                    currentIndex: 9
                    onActivated: if (pane.dueDate) { let d = new Date(pane.dueDate); d.setHours(currentIndex); pane.dueDate = d; pane.dueChanged = true }
                }
                Text { text: ":"; color: pane.foreground }
                ComboBox {
                    id: minuteInput
                    Layout.fillWidth: true
                    model: Array.from({length:60},(_,i)=>String(i).padStart(2,"0"))
                    onActivated: if (pane.dueDate) { let d = new Date(pane.dueDate); d.setMinutes(currentIndex); pane.dueDate = d; pane.dueChanged = true }
                }
            }
            ComboBox { id: priorityInput; Layout.fillWidth: true; model: ["None","Low","Medium","High"]; enabled: !pane.busy }
            Text { id: validation; Layout.fillWidth: true; wrapMode: Text.Wrap; color: pane.foreground; text: pane.stale ? pane.detail + "\nClose and refresh before retrying." : pane.validationError }
            RowLayout {
                Button {
                    text: "Save"
                    enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && titleInput.text.trim().length > 0 && (!!pane.selectedTask || projectInput.currentIndex >= 0)
                    onClicked: {
                        let p = {title: titleInput.text, projectId: pane.selectedTask ? pane.selectedTask.projectId : projectInput.currentValue, priority: [0,1,3,5][priorityInput.currentIndex]}
                        if (pane.selectedTask) p.id = pane.selectedTask.id
                        if (pane.dueChanged) p.due = pane.dueDate ? pane.dueDate.toISOString().replace(/\.\d{3}Z$/, "Z") : ""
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
