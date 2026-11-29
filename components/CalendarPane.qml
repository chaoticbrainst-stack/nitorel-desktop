import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

PanelFrame {
    id: pane
    property bool active: false
    property var tasks: []
    property string taskProvider: ""
    property date cursor: new Date()
    property string mode: "Week"
    property var calendars: []
    property var events: []
    property var connected: []
    property var selectedEvent: null
    property string requestKey: ""
    property string requestFingerprint: ""
    property string dialogError: ""
    property bool refreshPending: false
    property string loadedRange: ""
    property string requestedRange: ""

    Settings {
        id: preferences
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-layout.ini"
        category: "Calendar"
        property string hidden: "[]"
    }
    function key(d) {
        return Qt.formatDate(d, "yyyy-MM-dd");
    }
    function dayFor(stamp) {
        if (!stamp)
            return "";
        if (/^\d{4}-\d{2}-\d{2}$/.test(stamp))
            return stamp;
        const local = new Date(stamp);
        return isNaN(local.getTime()) ? "" : key(local);
    }
    function range() {
        const first = new Date(cursor.getFullYear(), cursor.getMonth(), mode === "Month" ? 1 : cursor.getDate(), 12);
        if (mode !== "Day")
            first.setDate(first.getDate() - (first.getDay() + 6) % 7);
        const days = mode === "Month" ? 42 : mode === "Week" ? 7 : 1;
        return Array.from({
            length: days
        }, (_, index) => new Date(first.getFullYear(), first.getMonth(), first.getDate() + index, 12));
    }
    function move(interval) {
        const d = new Date(cursor);
        if (mode === "Month") {
            d.setDate(1);
            d.setMonth(d.getMonth() + interval);
        } else
            d.setDate(d.getDate() + interval * (mode === "Week" ? 7 : 1));
        cursor = d;
    }
    function isHidden(calendar) {
        return JSON.parse(preferences.hidden).some(pair => pair[0] === calendar.provider && pair[1] === calendar.id);
    }
    function toggleCalendar(calendar) {
        const hidden = JSON.parse(preferences.hidden);
        preferences.hidden = JSON.stringify(isHidden(calendar) ? hidden.filter(pair => pair[0] !== calendar.provider || pair[1] !== calendar.id) : hidden.concat([[calendar.provider, calendar.id]]));
        refresh();
    }
    function entries(day) {
        const date = key(day);
        const from = new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime();
        const to = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1).getTime();
        const visibleEvents = events.filter(event => event.allDay ? event.start <= date && date < event.end : new Date(event.start).getTime() < to && new Date(event.end).getTime() > from);
        const datedTasks = tasks.filter(task => dayFor(task.due) === date).map(task => ({
                    title: task.title,
                    task: true,
                    start: task.due,
                    allDay: task.due.length === 10 || task.allDay,
                    calendarName: taskProvider === "todoist" ? "Todoist" : "TickTick"
                }));
        return visibleEvents.concat(datedTasks).sort((a, b) => Number(b.allDay) - Number(a.allDay) || a.start.localeCompare(b.start));
    }
    function refresh() {
        if (!active)
            return;
        if (client.busy) {
            refreshPending = true;
            return;
        }
        const dates = range();
        const from = key(dates[0]);
        const to = key(dates[dates.length - 1]);
        requestedRange = from + ":" + to;
        client.request("list", {
            from: from,
            to: to,
            hidden: JSON.parse(preferences.hidden)
        });
    }
    function openEvent(event) {
        if (client.busy || (!event && !calendars.some(calendar => calendar.writable && !isHidden(calendar))))
            return;
        selectedEvent = event;
        dialogError = "";
        requestKey = "";
        requestFingerprint = "";
        titleField.text = event ? event.title : "";
        description.text = event ? event.description || "" : "";
        allDay.checked = event ? event.allDay : false;
        recurrence.text = "";
        calendarPicker.currentIndex = event ? calendarPicker.model.findIndex(item => item.id === event.calendar && item.provider === event.provider) : 0;
        const fmt = stamp => allDay.checked ? stamp : Qt.formatDateTime(new Date(stamp), "yyyy-MM-dd HH:mm");
        startField.text = event ? fmt(event.start) : key(cursor) + " 09:00";
        endField.text = event ? fmt(event.end) : key(cursor) + " 10:00";
        editor.open();
    }
    function saveEvent(op) {
        const calendar = calendarPicker.currentIndex >= 0 ? calendarPicker.model[calendarPicker.currentIndex] : selectedEvent;
        if (!calendar)
            return;
        const selected = selectedEvent;
        const payload = {
            provider: calendar.provider,
            calendar: selected ? selected.calendar : calendar.id,
            id: selected ? selected.id : "",
            etag: selected ? selected.etag : "",
            title: titleField.text,
            description: description.text,
            start: startField.text.trim().replace(" ", "T"),
            end: endField.text.trim().replace(" ", "T"),
            allDay: allDay.checked,
            recurrence: recurrence.text.trim()
        };
        const signature = JSON.stringify(payload);
        if (signature !== requestFingerprint) {
            requestFingerprint = signature;
            const hash = Qt.md5(Date.now() + ":" + Math.random());
            requestKey = hash.slice(0, 8) + "-" + hash.slice(8, 12) + "-" + hash.slice(12, 16) + "-" + hash.slice(16, 20) + "-" + hash.slice(20);
        }
        payload.requestId = requestKey;
        client.request(op, payload);
    }
    onActiveChanged: if (active)
        Qt.callLater(refresh)
    onCursorChanged: rangeDebounce.restart()
    onModeChanged: rangeDebounce.restart()
    Timer {
        id: rangeDebounce
        interval: 200
        onTriggered: pane.refresh()
    }
    ProviderProcess {
        id: client
        adapter: "calendar_provider.py"
        timeout: 120000
        onFinished: (operation, result) => {
            if (operation === "list") {
                if (result.ok) {
                    pane.connected = result.connected;
                    pane.calendars = result.calendars;
                    pane.events = result.events;
                    pane.loadedRange = pane.requestedRange;
                    const errors = Object.keys(result.errors).map(name => name + ": " + result.errors[name]);
                    pane.detail = errors.length ? errors.join(" · ") : pane.connected.length ? qsTr("%1 calendars").arg(pane.calendars.length) : qsTr("Connect Google Calendar or iCloud in Settings");
                } else
                    pane.detail = result.error;
            } else if (result.ok) {
                editor.close();
                pane.refreshPending = true;
            } else
                pane.dialogError = result.error;
            if (pane.refreshPending) {
                pane.refreshPending = false;
                Qt.callLater(pane.refresh);
            }
        }
    }
    Shortcut {
        sequence: "Alt+Left"
        enabled: pane.active && pane.expanded && !editor.opened
        onActivated: pane.move(-1)
    }
    Shortcut {
        sequence: "Alt+Right"
        enabled: pane.active && pane.expanded && !editor.opened
        onActivated: pane.move(1)
    }
    busy: client.busy

    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            WorkspaceButton {
                text: "‹"
                Accessible.name: qsTr("Previous range")
                onClicked: pane.move(-1)
            }
            WorkspaceButton {
                text: qsTr("Today")
                onClicked: pane.cursor = new Date()
            }
            WorkspaceButton {
                text: "›"
                Accessible.name: qsTr("Next range")
                onClicked: pane.move(1)
            }
            Item {
                Layout.fillWidth: true
            }
            WorkspaceSelect {
                model: ["Day", "Week", "Month"]
                currentIndex: 1
                onActivated: pane.mode = currentText
            }
            WorkspaceButton {
                text: qsTr("Calendars")
                enabled: pane.calendars.length > 0
                onClicked: calendarsMenu.popup()
            }
            WorkspaceButton {
                text: "+"
                Accessible.name: qsTr("Create event")
                enabled: !client.busy && pane.calendars.some(item => item.writable && !pane.isHidden(item))
                onClicked: pane.openEvent(null)
            }
        }
        Label {
            text: Qt.formatDate(pane.cursor, pane.mode === "Month" ? "MMMM yyyy" : "ddd, d MMMM yyyy")
            font.pixelSize: 17
            color: pane.foreground
        }
        ScrollView {
            id: schedule
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            GridLayout {
                width: schedule.availableWidth
                columns: pane.mode === "Month" ? 7 : 1
                columnSpacing: 3
                rowSpacing: 3
                Repeater {
                    model: pane.range()
                    Rectangle {
                        id: cell
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredHeight: Math.max(pane.mode === "Day" ? 80 : 54, contents.implicitHeight + 10)
                        color: pane.surface
                        border.color: pane.key(modelData) === pane.key(new Date()) ? pane.accent : pane.outline
                        Column {
                            id: contents
                            width: parent.width - 8
                            x: 4
                            y: 4
                            Label {
                                width: parent.width
                                text: Qt.formatDate(cell.modelData, pane.mode === "Month" ? "ddd d" : "dddd d")
                                elide: Text.ElideRight
                                color: pane.foreground
                            }
                            Repeater {
                                model: pane.entries(cell.modelData)
                                delegate: ItemDelegate {
                                    required property var modelData
                                    width: parent.width
                                    Accessible.name: modelData.title + " · " + modelData.calendarName
                                    onClicked: if (!modelData.task)
                                        pane.openEvent(modelData)
                                    background: Rectangle {
                                        color: modelData.task ? Qt.alpha(pane.accent, 0.16) : Qt.alpha(modelData.color || pane.foreground, 0.14)
                                    }
                                    contentItem: Label {
                                        text: (modelData.task ? "□ " : "") + (modelData.allDay ? "" : Qt.formatTime(new Date(modelData.start), "HH:mm") + " ") + modelData.title
                                        textFormat: Text.PlainText
                                        color: pane.foreground
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Menu {
        id: calendarsMenu
        Instantiator {
            model: pane.calendars
            delegate: MenuItem {
                required property var modelData
                text: modelData.name
                checkable: true
                checked: !pane.isHidden(modelData)
                onTriggered: pane.toggleCalendar(modelData)
            }
            onObjectAdded: (index, item) => calendarsMenu.insertItem(index, item)
            onObjectRemoved: (index, item) => calendarsMenu.removeItem(item)
        }
    }

    Dialog {
        id: editor
        width: 440
        parent: Overlay.overlay
        anchors.centerIn: parent
        title: pane.selectedEvent ? qsTr("Event details") : qsTr("New event")
        modal: true
        readonly property bool editable: !pane.selectedEvent || pane.selectedEvent.writable
        ColumnLayout {
            width: parent.width
            WorkspaceSelect {
                id: calendarPicker
                Layout.fillWidth: true
                visible: !pane.selectedEvent
                model: pane.calendars.filter(calendar => calendar.writable && !pane.isHidden(calendar))
                textRole: "name"
            }
            Label {
                visible: !!pane.selectedEvent
                text: pane.selectedEvent?.calendarName || ""
                textFormat: Text.PlainText
            }
            WorkspaceField {
                id: titleField
                readOnly: !editor.editable
                Layout.fillWidth: true
                placeholderText: qsTr("Title")
            }
            CheckBox {
                id: allDay
                text: qsTr("All day")
                enabled: editor.editable
            }
            Label {
                text: allDay.checked ? qsTr("Start and exclusive end (YYYY-MM-DD)") : qsTr("Start and end in local time (YYYY-MM-DD HH:MM)")
            }
            WorkspaceField {
                id: startField
                readOnly: !editor.editable
                Layout.fillWidth: true
                Accessible.name: qsTr("Start")
            }
            WorkspaceField {
                id: endField
                readOnly: !editor.editable
                Layout.fillWidth: true
                Accessible.name: qsTr("End")
            }
            WorkspaceField {
                id: recurrence
                visible: !pane.selectedEvent
                Layout.fillWidth: true
                placeholderText: qsTr("Optional recurrence, e.g. FREQ=WEEKLY")
            }
            WorkspaceEditor {
                id: description
                readOnly: !editor.editable
                Layout.fillWidth: true
                placeholderText: qsTr("Description")
                textFormat: TextEdit.PlainText
            }
            Label {
                visible: pane.dialogError !== ""
                text: pane.dialogError
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
            }
            RowLayout {
                WorkspaceButton {
                    text: qsTr("Save")
                    visible: editor.editable
                    enabled: !client.busy && titleField.text.trim().length > 0
                    onClicked: pane.saveEvent(pane.selectedEvent ? "update" : "create")
                }
                WorkspaceButton {
                    text: qsTr("Delete")
                    visible: !!pane.selectedEvent && editor.editable
                    enabled: !client.busy
                    onClicked: confirmDelete.open()
                }
                WorkspaceButton {
                    text: qsTr("Close")
                    enabled: !client.busy
                    onClicked: editor.close()
                }
            }
        }
    }
    Dialog {
        id: confirmDelete
        parent: Overlay.overlay
        anchors.centerIn: parent
        title: qsTr("Delete this event?")
        modal: true
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: pane.saveEvent("delete")
    }
}
