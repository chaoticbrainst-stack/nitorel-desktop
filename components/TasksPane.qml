import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string provider: ""
    needsSetup: provider === ""
    setupPage: 0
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
        detail = provider ? strings.t("Refresh to load tasks") : strings.t("Choose a task provider in Settings");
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
                    pane.detail = (pane.updated ? pane.strings.t("Stale · %1") : "%1").arg(pane.strings.t(response.error || "Request failed"));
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
                    pane.detail = pane.strings.t("Operation acknowledged · refreshing");
                    Qt.callLater(pane.refresh);
                    return;
                }
                pane.mutationUncertain = false;
                pane.stale = false;
                pane.capabilities = response.capabilities || ({});
                pane.tasks = response.items;
                pane.projects = response.projects || [];
                pane.updated = Qt.formatTime(new Date(), "HH:mm");
                pane.detail = strings.t("%1 open · updated %2").arg(pane.tasks.length).arg(pane.updated) + (response.projectError ? " · " + response.projectError : "");
            } catch (e) {
                pane.stale = true;
                if (pane.operation !== "list")
                    pane.mutationUncertain = true;
                pane.detail = pane.strings.t("Invalid provider response · refresh before retrying");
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
        title: pane.selectedTask ? strings.t("Edit task") : strings.t("New task")
        closePolicy: Popup.NoAutoClose
        ColumnLayout {
            width: parent.width
            WorkspaceField {
                id: titleInput
                Layout.fillWidth: true
                placeholderText: strings.t("Task title")
                enabled: !pane.busy
            }
            WorkspaceField {
                id: descriptionInput
                visible: pane.capabilities.description === true
                Layout.fillWidth: true
                placeholderText: strings.t("Description")
            }
            WorkspaceField {
                id: recurrenceInput
                visible: pane.capabilities.recurrence === true
                Layout.fillWidth: true
                placeholderText: pane.provider === "todoist" ? strings.t("Repeat, for example every Monday") : strings.t("Repeat, for example FREQ=WEEKLY")
            }
            WorkspaceSelect {
                id: parentInput
                visible: pane.capabilities.subtasks === true && !pane.selectedTask
                Layout.fillWidth: true
                model: [
                    {
                        id: "",
                        title: strings.t("No parent task")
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
                displayText: pane.selectedTask ? (pane.projectFor(pane.selectedTask.projectId)?.name || strings.t("Existing project")) : currentIndex < 0 ? strings.t("Select a project") : currentText
                enabled: !pane.busy && !pane.selectedTask
            }
            RowLayout {
                Layout.fillWidth: true
                WorkspaceButton {
                    id: calendarVisible
                    Layout.fillWidth: true
                    checkable: true
                    text: pane.dueDate ? pane.formatDate(pane.dueDate, "d MMM yyyy, HH:mm") : strings.t("Select due date")
                    enabled: !pane.busy
                }
                WorkspaceButton {
                    text: strings.t("Today")
                    enabled: !pane.busy
                    onClicked: pane.chooseDate(new Date())
                }
                WorkspaceButton {
                    text: strings.t("Clear")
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
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: pane.formatDate(pane.calendarMonth, "MMMM yyyy")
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
                        model: [0, 1, 2, 3, 4, 5, 6].map(offset => pane.formatDate(new Date(2024, 0, 1 + offset, 12), "ddd"))
                        Text {
                            textFormat: Text.PlainText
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
                    textFormat: Text.PlainText
                    text: strings.t("Time")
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
                    textFormat: Text.PlainText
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
                model: [strings.t("No priority"), strings.t("Low"), strings.t("Medium"), strings.t("High")]
                enabled: !pane.busy
            }
            Text {
                textFormat: Text.PlainText
                id: validation
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: pane.foreground
                text: pane.stale ? pane.detail + "\nClose and refresh before retrying." : pane.validationError
            }
            RowLayout {
                WorkspaceButton {
                    text: strings.t("Save")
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
                    text: strings.t("Close")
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
        title: strings.t("Move task to project")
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
                    text: strings.t("Move")
                    enabled: moveTarget.currentIndex >= 0 && !pane.busy
                    onClicked: {
                        pane.request("move", Object.assign({}, pane.selectedTask, {
                            destination: moveTarget.currentValue
                        }));
                        moveDialog.close();
                    }
                }
                WorkspaceButton {
                    text: strings.t("Cancel")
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
        title: strings.t("Delete task?")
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
    function priorityColor(priority) {
        const value = Number(priority);
        return value >= 5 ? "#d1453b" : value >= 3 ? "#e08a1e" : value >= 1 ? "#3f7fd8" : pane.muted;
    }
    function dueLabel(due) {
        if (!due)
            return "";
        const day = dayKey(due);
        const today = dayKey(new Date());
        const tomorrow = dayKey(new Date(Date.now() + 86400000));
        const name = day === today ? strings.t("Today") : day === tomorrow ? strings.t("Tomorrow") : pane.formatDate(new Date(day + "T12:00:00"), "d MMM");
        return due.length === 10 ? name : name + " · " + pane.formatDate(new Date(due), "HH:mm");
    }
    readonly property bool canMutate: !busy && !stale && !mutationUncertain
    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            WorkspaceSelect {
                Layout.preferredWidth: 104
                model: [strings.t("Today"), strings.t("Upcoming"), strings.t("Overdue"), strings.t("All")]
                onActivated: pane.filterMode = ["Today", "Upcoming", "Overdue", "All"][currentIndex]
            }
            WorkspaceField {
                id: filter
                Layout.fillWidth: true
                placeholderText: strings.t("Search tasks")
            }
            WorkspaceButton {
                primary: true
                text: "+"
                font.pixelSize: 15
                Accessible.name: strings.t("New task")
                ToolTip.visible: hovered
                ToolTip.text: strings.t("New task")
                enabled: pane.canMutate && pane.updated !== "" && pane.projects.length > 0
                onClicked: pane.edit(null)
            }
            WorkspaceButton {
                subtle: true
                text: "↻"
                font.pixelSize: 14
                Accessible.name: strings.t("Refresh tasks")
                ToolTip.visible: hovered
                ToolTip.text: strings.t("Refresh")
                enabled: !pane.busy
                onClicked: pane.refresh()
            }
        }
        Rectangle {
            visible: pane.undoTask !== null && pane.capabilities.undo === true
            Layout.fillWidth: true
            implicitHeight: 30
            radius: 6
            color: Qt.alpha(pane.accent, 0.12)
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 3
                Text {
                    Layout.fillWidth: true
                    text: strings.t("Completed “%1”").arg(pane.undoTask ? pane.undoTask.title : "")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: pane.foreground
                    font.pixelSize: 12
                }
                WorkspaceButton {
                    subtle: true
                    implicitHeight: 24
                    text: strings.t("Undo")
                    enabled: pane.canMutate
                    onClicked: pane.request("reopen", pane.undoTask)
                }
            }
        }
        ListView {
            id: taskList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 1
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            model: pane.filteredTasks()
            delegate: Rectangle {
                id: taskRow
                required property var modelData
                required property int index
                readonly property bool actionable: pane.canMutate && !!modelData.id && !!modelData.projectId
                readonly property bool overdue: !!modelData.due && pane.dayKey(modelData.due) < pane.dayKey(new Date())
                readonly property var project: pane.projectFor(modelData.projectId)
                readonly property bool showActions: rowHover.hovered || editAction.activeFocus || moveAction.activeFocus || deleteAction.activeFocus
                width: ListView.view.width
                implicitHeight: Math.max(36, taskColumn.implicitHeight + 12)
                radius: 6
                color: rowHover.hovered ? pane.elevated : "transparent"
                HoverHandler {
                    id: rowHover
                }
                Rectangle {
                    visible: taskRow.index > 0
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 34
                    height: 1
                    color: Qt.alpha(pane.outline, 0.5)
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 4
                    spacing: 8
                    AbstractButton {
                        id: completeButton
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 7
                        implicitWidth: 18
                        implicitHeight: 18
                        hoverEnabled: true
                        enabled: taskRow.actionable
                        Accessible.name: strings.t("Complete %1").arg(taskRow.modelData.title)
                        onClicked: pane.request("complete", taskRow.modelData)
                        background: Rectangle {
                            radius: 9
                            color: completeButton.hovered ? Qt.alpha(pane.priorityColor(taskRow.modelData.priority), 0.18) : "transparent"
                            border.width: completeButton.visualFocus ? 2 : 1.5
                            border.color: completeButton.visualFocus ? pane.accent : pane.priorityColor(taskRow.modelData.priority)
                            opacity: completeButton.enabled ? 1 : 0.45
                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                visible: completeButton.hovered
                                text: "✓"
                                font.pixelSize: 11
                                color: pane.priorityColor(taskRow.modelData.priority)
                            }
                        }
                    }
                    ColumnLayout {
                        id: taskColumn
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: taskRow.modelData.title
                            color: pane.foreground
                            font.pixelSize: 13
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        RowLayout {
                            visible: !!taskRow.modelData.due || !!taskRow.project
                            spacing: 6
                            Text {
                                visible: !!taskRow.modelData.due
                                text: pane.dueLabel(taskRow.modelData.due)
                                color: taskRow.overdue ? pane.errorColor : pane.muted
                                font.pixelSize: 11
                                textFormat: Text.PlainText
                            }
                            Rectangle {
                                visible: !!taskRow.project
                                implicitWidth: 6
                                implicitHeight: 6
                                radius: 3
                                color: taskRow.project?.color || pane.muted
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: !!taskRow.project
                                text: taskRow.project?.name || ""
                                color: pane.muted
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }
                    }
                    Row {
                        id: actions
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        opacity: taskRow.showActions ? 1 : 0
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Commons.Style.duration(90)
                            }
                        }
                        WorkspaceButton {
                            id: editAction
                            subtle: true
                            implicitHeight: 24
                            leftPadding: 7
                            rightPadding: 7
                            font.pixelSize: 11
                            text: strings.t("Edit")
                            enabled: taskRow.actionable
                            onClicked: pane.edit(taskRow.modelData)
                        }
                        WorkspaceButton {
                            id: moveAction
                            subtle: true
                            implicitHeight: 24
                            leftPadding: 7
                            rightPadding: 7
                            font.pixelSize: 11
                            text: strings.t("Move")
                            visible: pane.capabilities.move === true && pane.projects.length > 1
                            enabled: pane.canMutate
                            onClicked: {
                                pane.selectedTask = taskRow.modelData;
                                moveTarget.currentIndex = 0;
                                moveDialog.open();
                            }
                        }
                        WorkspaceButton {
                            id: deleteAction
                            subtle: true
                            danger: true
                            implicitHeight: 24
                            leftPadding: 7
                            rightPadding: 7
                            font.pixelSize: 11
                            text: strings.t("Delete")
                            enabled: taskRow.actionable
                            onClicked: {
                                pane.selectedTask = taskRow.modelData;
                                confirmDelete.open();
                            }
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 16
                visible: pane.updated !== "" && taskList.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: filter.text ? strings.t("No tasks match “%1”").arg(filter.text) : pane.filterMode === "Today" ? strings.t("✓  Nothing due today") : pane.filterMode === "Overdue" ? strings.t("Nothing overdue") : strings.t("No tasks here")
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 12
            }
        }
    }
}
