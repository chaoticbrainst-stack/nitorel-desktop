import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string provider: ""
    property var capabilities: ({})
    property string requestBody: ""
    property string filterMode: "Today"
    property var undoTask: null
    property string currentKey: ""
    property string mutationKey: ""
    property string mutationSignature: ""
    property var tasks: []
    onProviderChanged: {
        tasks = [];
        projects = [];
        capabilities = ({});
        stale = false;
        mutationUncertain = false;
        updated = "";
        undoTask = null;
        mutationSignature = "";
        mutationKey = "";
        editor.close();
        detail = provider ? qsTr("Refresh to load tasks") : qsTr("Choose a task provider in Settings");
        if (provider && !busy)
            Qt.callLater(refresh);
    }
    function dayKey(value) {
        if (!value)
            return "";
        if (/^\d{4}-\d{2}-\d{2}$/.test(value))
            return value;
        const local = new Date(value);
        return isNaN(local.getTime()) ? "" : Qt.formatDate(local, "yyyy-MM-dd");
    }
    function filteredTasks() {
        const today = dayKey(new Date());
        return tasks.filter(task => {
            const due = dayKey(task.due);
            return task.title.toLocaleLowerCase().includes(filter.text.toLocaleLowerCase()) && (filterMode === "All" || (due && (filterMode === "Today" ? due === today : filterMode === "Upcoming" ? due > today : due < today)));
        });
    }
    function newTask() {
        if (provider && updated && !busy && !stale && !mutationUncertain && projects.length)
            edit(null);
    }
    property var projects: []
    function projectFor(id) {
        return projects.find(p => p.id === id);
    }
    property string updated: ""
    property bool stale: false
    property string operation: "list"
    property var selectedTask: null
    property bool mutationUncertain: false
    property string validationError: ""
    property string originalRecurrence: ""
    property var dueDate: null
    property bool dueChanged: false
    property date calendarMonth: new Date()
    function chooseDate(d) {
        dueDate = new Date(d.getFullYear(), d.getMonth(), d.getDate(), hourInput.currentIndex, minuteInput.currentIndex);
        dueChanged = true;
        calendarVisible.checked = false;
    }
    function shiftMonth(n) {
        calendarMonth = new Date(calendarMonth.getFullYear(), calendarMonth.getMonth() + n, 1, 12);
    }
    function calendarDays() {
        let d = new Date(calendarMonth.getFullYear(), calendarMonth.getMonth(), 1, 12);
        d.setDate(1 - (d.getDay() + 6) % 7);
        return Array.from({
            length: 42
        }, (_, i) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + i, 12));
    }
    function refresh() {
        request("list", {});
    }
    function request(op, payload) {
        if (!provider || busy || (op !== "list" && (stale || mutationUncertain)))
            return;
        currentKey = provider;
        operation = op;
        busy = true;
        if (op === "create" && provider === "todoist") {
            const signature = JSON.stringify(payload);
            if (signature !== mutationSignature || !mutationKey) {
                mutationSignature = signature;
                const hash = Qt.md5(Date.now() + ":" + Math.random());
                mutationKey = hash.slice(0, 8) + "-" + hash.slice(8, 12) + "-" + hash.slice(12, 16) + "-" + hash.slice(16, 20) + "-" + hash.slice(20);
            }
            payload.requestId = mutationKey;
        }
        requestBody = JSON.stringify(payload);
        worker.stdinEnabled = true;
        worker.command = ["python3", decodeURIComponent(Qt.resolvedUrl("../providers/tasks.py").toString().replace(/^file:\/\//, "")), provider, op];
        worker.running = true;
    }
    Process {
        id: worker
        stdout: StdioCollector {
            id: output
        }
        onStarted: {
            write(pane.requestBody);
            stdinEnabled = false;
        }
        onExited: function (code, exitStatus) {
            pane.busy = false;
            if (pane.currentKey !== pane.provider) {
                Qt.callLater(pane.refresh);
                return;
            }
            try {
                let response = JSON.parse(output.text);
                if (code !== 0 || !response.ok) {
                    pane.stale = true;
                    if (pane.operation !== "list")
                        pane.mutationUncertain = true;
                    pane.detail = (pane.updated ? "Stale · " : "") + (response.error || "Request failed");
                    return;
                }
                if (pane.operation !== "list") {
                    if (pane.operation === "create")
                        pane.mutationKey = "";
                    if (pane.operation === "complete" && pane.capabilities.undo) {
                        const completed = JSON.parse(pane.requestBody);
                        pane.undoTask = completed.recurring ? null : completed;
                    } else if (pane.operation === "reopen")
                        pane.undoTask = null;
                    pane.mutationUncertain = true;
                    if (editor.opened)
                        editor.close();
                    pane.detail = "Operation acknowledged · refreshing";
                    Qt.callLater(pane.refresh);
                    return;
                }
                pane.mutationUncertain = false;
                pane.stale = false;
                pane.capabilities = response.capabilities || ({});
                pane.tasks = response.items;
                pane.projects = response.projects || [];
                pane.updated = new Date().toLocaleTimeString();
                pane.detail = pane.tasks.length + " open tasks · " + pane.updated + (response.projectError ? " · " + response.projectError : "");
            } catch (e) {
                pane.stale = true;
                if (pane.operation !== "list")
                    pane.mutationUncertain = true;
                pane.detail = "Invalid provider response · refresh before retrying";
            }
        }
    }
    function edit(task) {
        validationError = "";
        selectedTask = task;
        titleInput.text = task ? task.title : "";
        descriptionInput.text = task ? task.description || "" : "";
        recurrenceInput.text = task && task.recurring ? task.dueString : "";
        originalRecurrence = recurrenceInput.text;
        parentInput.currentIndex = 0;
        projectInput.currentIndex = task ? projects.findIndex(p => p.id === task.projectId) : -1;
        let existing = task && task.due ? new Date(task.due) : null;
        dueDate = existing && !isNaN(existing.getTime()) ? existing : null;
        dueChanged = false;
        calendarMonth = dueDate || new Date();
        hourInput.currentIndex = dueDate ? dueDate.getHours() : 9;
        minuteInput.currentIndex = dueDate ? dueDate.getMinutes() : 0;
        calendarVisible.checked = false;
        priorityInput.currentIndex = task ? Math.max(0, [0, 1, 3, 5].indexOf(Number(task.priority))) : 0;
        editor.open();
    }
    Dialog {
        id: editor
        parent: Overlay.overlay
        palette.window: pane.surface
        palette.base: pane.surface
        palette.text: pane.foreground
        palette.windowText: pane.foreground
        palette.button: pane.outline
        palette.buttonText: pane.foreground
        palette.placeholderText: pane.muted
        palette.highlight: pane.accent
        palette.highlightedText: pane.surface
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 24)
        modal: true
        title: pane.selectedTask ? qsTr("Edit task") : qsTr("New task")
        closePolicy: Popup.NoAutoClose
        ColumnLayout {
            width: parent.width
            WorkspaceField {
                id: titleInput
                Layout.fillWidth: true
                placeholderText: "Task title"
                enabled: !pane.busy
            }
            WorkspaceField {
                id: descriptionInput
                visible: pane.capabilities.description === true
                Layout.fillWidth: true
                placeholderText: qsTr("Description")
            }
            WorkspaceField {
                id: recurrenceInput
                visible: pane.capabilities.recurrence === true
                Layout.fillWidth: true
                placeholderText: pane.provider === "todoist" ? qsTr("Repeat, for example every Monday") : qsTr("Repeat, for example FREQ=WEEKLY")
            }
            WorkspaceSelect {
                id: parentInput
                visible: pane.capabilities.subtasks === true && !pane.selectedTask
                Layout.fillWidth: true
                model: [
                    {
                        id: "",
                        title: qsTr("No parent task")
                    }
                ].concat(pane.tasks.filter(task => task.projectId === projectInput.currentValue))
                textRole: "title"
                valueRole: "id"
            }
            WorkspaceSelect {
                id: projectInput
                Layout.fillWidth: true
                model: pane.projects
                textRole: "name"
                valueRole: "id"
                onActivated: parentInput.currentIndex = 0
                displayText: pane.selectedTask ? (pane.projectFor(pane.selectedTask.projectId)?.name || "Existing project") : currentIndex < 0 ? "Select a project" : currentText
                enabled: !pane.busy && !pane.selectedTask
            }
            RowLayout {
                Layout.fillWidth: true
                WorkspaceButton {
                    id: calendarVisible
                    Layout.fillWidth: true
                    checkable: true
                    text: pane.dueDate ? Qt.formatDateTime(pane.dueDate, "dd MMM yyyy, HH:mm") : "Select due date"
                    enabled: !pane.busy
                }
                WorkspaceButton {
                    text: "Today"
                    enabled: !pane.busy
                    onClicked: pane.chooseDate(new Date())
                }
                WorkspaceButton {
                    text: "Clear"
                    enabled: !pane.busy && pane.dueDate !== null
                    onClicked: {
                        pane.dueDate = null;
                        pane.dueChanged = true;
                        calendarVisible.checked = false;
                    }
                }
            }
            ColumnLayout {
                visible: calendarVisible.checked
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    WorkspaceButton {
                        text: "‹"
                        onClicked: pane.shiftMonth(-1)
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: Qt.formatDate(pane.calendarMonth, "MMMM yyyy")
                        color: pane.foreground
                    }
                    WorkspaceButton {
                        text: "›"
                        onClicked: pane.shiftMonth(1)
                    }
                }
                GridLayout {
                    columns: 7
                    Layout.fillWidth: true
                    Repeater {
                        model: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
                        Text {
                            required property string modelData
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: pane.muted
                        }
                    }
                    Repeater {
                        model: pane.calendarDays()
                        WorkspaceButton {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: String(modelData.getDate())
                            opacity: modelData.getMonth() === pane.calendarMonth.getMonth() ? 1 : 0.45
                            highlighted: pane.dueDate !== null && Qt.formatDate(modelData, "yyyy-MM-dd") === Qt.formatDate(pane.dueDate, "yyyy-MM-dd")
                            onClicked: pane.chooseDate(modelData)
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: pane.dueDate !== null || calendarVisible.checked
                Text {
                    text: "Time"
                    color: pane.muted
                }
                WorkspaceSelect {
                    id: hourInput
                    Layout.fillWidth: true
                    model: Array.from({
                        length: 24
                    }, (_, i) => String(i).padStart(2, "0"))
                    currentIndex: 9
                    onActivated: if (pane.dueDate) {
                        let d = new Date(pane.dueDate);
                        d.setHours(currentIndex);
                        pane.dueDate = d;
                        pane.dueChanged = true;
                    }
                }
                Text {
                    text: ":"
                    color: pane.foreground
                }
                WorkspaceSelect {
                    id: minuteInput
                    Layout.fillWidth: true
                    model: Array.from({
                        length: 60
                    }, (_, i) => String(i).padStart(2, "0"))
                    onActivated: if (pane.dueDate) {
                        let d = new Date(pane.dueDate);
                        d.setMinutes(currentIndex);
                        pane.dueDate = d;
                        pane.dueChanged = true;
                    }
                }
            }
            WorkspaceSelect {
                id: priorityInput
                Layout.fillWidth: true
                model: ["None", "Low", "Medium", "High"]
                enabled: !pane.busy
            }
            Text {
                id: validation
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: pane.foreground
                text: pane.stale ? pane.detail + "\nClose and refresh before retrying." : pane.validationError
            }
            RowLayout {
                WorkspaceButton {
                    text: "Save"
                    enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && titleInput.text.trim().length > 0 && (!!pane.selectedTask || projectInput.currentIndex >= 0)
                    onClicked: {
                        let p = {
                            title: titleInput.text,
                            projectId: pane.selectedTask ? pane.selectedTask.projectId : projectInput.currentValue,
                            priority: [0, 1, 3, 5][priorityInput.currentIndex]
                        };
                        if (pane.capabilities.description)
                            p.description = descriptionInput.text;
                        if (!pane.selectedTask && parentInput.visible && parentInput.currentValue)
                            p.parentId = parentInput.currentValue;
                        if (recurrenceInput.visible && recurrenceInput.text !== pane.originalRecurrence) {
                            p.recurrence = recurrenceInput.text.trim();
                            if (!p.recurrence && !pane.dueChanged && pane.provider === "todoist")
                                p.due = "";
                        }
                        if (pane.selectedTask)
                            p.id = pane.selectedTask.id;
                        if (pane.dueChanged)
                            p.due = pane.dueDate ? pane.dueDate.toISOString().replace(/\.\d{3}Z$/, "Z") : "";
                        pane.request(pane.selectedTask ? "update" : "create", p);
                    }
                }
                WorkspaceButton {
                    text: "Close"
                    enabled: !pane.busy
                    onClicked: editor.close()
                }
            }
        }
    }
    Dialog {
        id: moveDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        title: qsTr("Move task to project")
        modal: true
        ColumnLayout {
            WorkspaceSelect {
                id: moveTarget
                Layout.fillWidth: true
                model: pane.projects.filter(project => project.id !== pane.selectedTask?.projectId)
                textRole: "name"
                valueRole: "id"
            }
            RowLayout {
                WorkspaceButton {
                    text: qsTr("Move")
                    enabled: moveTarget.currentIndex >= 0 && !pane.busy
                    onClicked: {
                        pane.request("move", Object.assign({}, pane.selectedTask, {
                            destination: moveTarget.currentValue
                        }));
                        moveDialog.close();
                    }
                }
                WorkspaceButton {
                    text: qsTr("Cancel")
                    onClicked: moveDialog.close()
                }
            }
        }
    }
    Dialog {
        id: confirmDelete
        parent: Overlay.overlay
        palette.window: pane.surface
        palette.base: pane.surface
        palette.text: pane.foreground
        palette.windowText: pane.foreground
        palette.button: pane.outline
        palette.buttonText: pane.foreground
        palette.placeholderText: pane.muted
        palette.highlight: pane.accent
        palette.highlightedText: pane.surface
        anchors.centerIn: parent
        modal: true
        title: qsTr("Delete task?")
        width: Math.min(360, parent.width - 24)
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: {
            if (pane.selectedTask)
                pane.request("delete", pane.selectedTask);
        }
        contentItem: Text {
            text: pane.selectedTask ? pane.selectedTask.title : ""
            textFormat: Text.PlainText
            color: pane.foreground
            wrapMode: Text.Wrap
        }
    }
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            WorkspaceField {
                id: filter
                Layout.fillWidth: true
                placeholderText: "Search tasks"
            }
            WorkspaceButton {
                text: "+"
                enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && pane.updated !== "" && pane.projects.length > 0
                onClicked: pane.edit(null)
            }
            WorkspaceButton {
                text: "Refresh"
                enabled: !pane.busy
                onClicked: pane.refresh()
            }
        }
        RowLayout {
            Layout.fillWidth: true
            WorkspaceSelect {
                model: ["Today", "Upcoming", "Overdue", "All"]
                onActivated: pane.filterMode = currentText
            }
            WorkspaceButton {
                visible: pane.undoTask !== null && pane.capabilities.undo === true
                text: qsTr("Undo completion")
                enabled: !pane.busy && !pane.stale && !pane.mutationUncertain
                onClicked: pane.request("reopen", pane.undoTask)
            }
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            ScrollBar.vertical: ScrollBar {}
            model: pane.filteredTasks()
            delegate: Column {
                required property var modelData
                width: ListView.view.width
                spacing: 3
                Text {
                    width: parent.width
                    text: modelData.title
                    color: pane.foreground
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
                Text {
                    width: parent.width
                    visible: modelData.due !== ""
                    text: modelData.due.length === 10 ? modelData.due : Qt.formatDateTime(new Date(modelData.due), "d MMM · HH:mm")
                    color: pane.muted
                    font.pixelSize: 11
                    textFormat: Text.PlainText
                }
                Text {
                    width: parent.width
                    text: pane.projectFor(modelData.projectId)?.name || ""
                    color: pane.projectFor(modelData.projectId)?.color || pane.muted
                    font.pixelSize: 11
                    textFormat: Text.PlainText
                }
                RowLayout {
                    width: parent.width
                    WorkspaceButton {
                        text: "Complete"
                        enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && !!modelData.id && !!modelData.projectId
                        onClicked: pane.request("complete", modelData)
                    }
                    WorkspaceButton {
                        text: "Edit"
                        enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && !!modelData.id && !!modelData.projectId
                        onClicked: pane.edit(modelData)
                    }
                    WorkspaceButton {
                        text: qsTr("Move")
                        visible: pane.capabilities.move === true && pane.projects.length > 1
                        enabled: !pane.busy && !pane.stale && !pane.mutationUncertain
                        onClicked: {
                            pane.selectedTask = modelData;
                            moveTarget.currentIndex = 0;
                            moveDialog.open();
                        }
                    }
                    WorkspaceButton {
                        text: "Delete"
                        enabled: !pane.busy && !pane.stale && !pane.mutationUncertain && !!modelData.id && !!modelData.projectId
                        onClicked: {
                            pane.selectedTask = modelData;
                            confirmDelete.open();
                        }
                    }
                }
                Rectangle {
                    width: parent.width
                    height: 1
                    color: pane.outline
                }
            }
        }
    }
}
