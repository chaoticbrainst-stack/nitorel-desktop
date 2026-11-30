import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

PanelFrame {
    id: pane
    property bool active: false
    // The home card: a Monday–Sunday strip with each day's load, then the selected day's list.
    // Calendar events and dated TickTick tasks share it; the full calendar opens on its own page.
    property bool strip: false
    property date stripDay: new Date()
    needsSetup: loadedRange !== "" && connected.length === 0 && tasks.length === 0
    setupPage: 1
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
                    calendarName: "TickTick"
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
    onStripChanged: if (strip) {
        mode = "Week";
        cursor = new Date();
        stripDay = new Date();
    }
    Component.onCompleted: if (strip)
        mode = "Week"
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
                    pane.detail = errors.length ? errors.join(" · ") : pane.connected.length ? pane.strings.tn("%1 calendars", pane.calendars.length).arg(Commons.I18n.formatNumber(pane.calendars.length)) : strings.t("Connect Google Calendar or iCloud in Settings");
                } else
                    pane.detail = pane.strings.t(result.error);
            } else if (result.ok) {
                editor.close();
                pane.refreshPending = true;
            } else
                pane.dialogError = pane.strings.t(result.error);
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

    function title() {
        if (mode === "Month")
            return formatDate(cursor, "MMMM yyyy");
        if (mode === "Day")
            return formatDate(cursor, "dddd, d MMMM");
        const days = range();
        const first = days[0], last = days[days.length - 1];
        return first.getMonth() === last.getMonth() ? formatDate(first, "d") + " – " + formatDate(last, "d MMMM yyyy") : formatDate(first, "d MMM") + " – " + formatDate(last, "d MMM yyyy");
    }
    function entryText(entry) {
        return (entry.allDay ? "" : formatDate(new Date(entry.start), "HH:mm") + "  ") + entry.title;
    }
    readonly property string todayKey: key(new Date())
    readonly property var modes: [["Day", strings.t("Day")], ["Week", strings.t("Week")], ["Month", strings.t("Month")]]

    component EntryChip: AbstractButton {
        id: chip
        required property var entry
        property bool dense: false
        implicitHeight: dense ? 18 : 24
        hoverEnabled: true
        Accessible.name: entry.title + " · " + entry.calendarName
        ToolTip.visible: hovered && dense
        ToolTip.text: pane.entryText(entry) + " · " + entry.calendarName
        ToolTip.delay: 400
        onClicked: if (!entry.task)
            pane.openEvent(entry)
        background: Rectangle {
            radius: 4
            color: chip.entry.task ? Qt.alpha(pane.accent, chip.hovered ? 0.22 : 0.12) : Qt.alpha(chip.entry.color || pane.accent, chip.hovered ? 0.26 : 0.15)
            Rectangle {
                width: 3
                height: parent.height
                radius: 1.5
                color: chip.entry.task ? pane.accent : chip.entry.color || pane.accent
            }
        }
        contentItem: Text {
            leftPadding: 8
            rightPadding: 4
            verticalAlignment: Text.AlignVCenter
            text: (chip.entry.task ? "○ " : "") + pane.entryText(chip.entry)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: pane.foreground
            font.pixelSize: chip.dense ? 10 : 12
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8
        RowLayout {
            visible: pane.strip
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: pane.strip ? pane.range() : []
                AbstractButton {
                    id: stripCell
                    required property var modelData
                    readonly property bool today: pane.key(modelData) === pane.todayKey
                    readonly property bool chosen: pane.key(modelData) === pane.key(pane.stripDay)
                    readonly property int load: pane.entries(modelData).length
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 54
                    hoverEnabled: true
                    Accessible.name: pane.formatDate(modelData, "dddd d MMMM")
                    onClicked: pane.stripDay = modelData
                    background: Rectangle {
                        radius: 7
                        color: stripCell.chosen ? Qt.alpha(pane.accent, 0.16) : stripCell.hovered ? pane.elevated : "transparent"
                        border.color: stripCell.chosen ? pane.accent : stripCell.today ? Qt.alpha(pane.accent, 0.5) : Qt.alpha(pane.outline, 0.7)
                        border.width: 1
                    }
                    contentItem: Column {
                        spacing: 1
                        topPadding: 5
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: pane.formatDate(stripCell.modelData, "ddd")
                            textFormat: Text.PlainText
                            color: stripCell.today ? pane.accent : pane.muted
                            font.pixelSize: 10
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: Qt.formatDate(stripCell.modelData, "d")
                            textFormat: Text.PlainText
                            color: stripCell.today ? pane.accent : pane.foreground
                            font.pixelSize: 17
                            font.bold: stripCell.today
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 2
                            height: 5
                            Repeater {
                                model: Math.min(stripCell.load, 4)
                                Rectangle {
                                    width: 4
                                    height: 4
                                    radius: 2
                                    color: pane.accent
                                }
                            }
                        }
                    }
                }
            }
        }
        Text {
            visible: pane.strip
            Layout.fillWidth: true
            text: pane.formatDate(pane.stripDay, "dddd, d MMMM")
            textFormat: Text.PlainText
            color: pane.muted
            font.pixelSize: 11
            font.bold: true
        }
        ListView {
            visible: pane.strip
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 3
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            model: pane.strip ? pane.entries(pane.stripDay) : []
            delegate: EntryChip {
                required property var modelData
                entry: modelData
                width: ListView.view.width
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 16
                visible: parent.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: pane.strings.t("Nothing dated on this day. Events and dated tasks show up here.")
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 12
            }
        }
        RowLayout {
            visible: !pane.strip
            Layout.fillWidth: true
            spacing: 4
            WorkspaceButton {
                subtle: true
                text: Commons.I18n.rightToLeft ? "›" : "‹"
                font.pixelSize: 15
                Accessible.name: strings.t("Previous range")
                onClicked: pane.move(-1)
            }
            WorkspaceButton {
                text: strings.t("Today")
                onClicked: pane.cursor = new Date()
            }
            WorkspaceButton {
                subtle: true
                text: Commons.I18n.rightToLeft ? "‹" : "›"
                font.pixelSize: 15
                Accessible.name: strings.t("Next range")
                onClicked: pane.move(1)
            }
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                text: pane.title()
                font.pixelSize: 15
                font.bold: true
                color: pane.foreground
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            Rectangle {
                implicitWidth: modeRow.implicitWidth + 4
                implicitHeight: 30
                radius: 7
                color: Qt.alpha(pane.outline, 0.35)
                Row {
                    id: modeRow
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: pane.modes
                        WorkspaceButton {
                            required property var modelData
                            implicitHeight: 26
                            leftPadding: 9
                            rightPadding: 9
                            font.pixelSize: 11
                            subtle: pane.mode !== modelData[0]
                            primary: pane.mode === modelData[0]
                            text: modelData[1]
                            onClicked: pane.mode = modelData[0]
                        }
                    }
                }
            }
            WorkspaceButton {
                subtle: true
                text: strings.t("Calendars")
                enabled: pane.calendars.length > 0
                onClicked: calendarsMenu.popup()
            }
            WorkspaceButton {
                primary: true
                text: "+"
                font.pixelSize: 15
                Accessible.name: strings.t("Create event")
                ToolTip.visible: hovered
                ToolTip.text: strings.t("New event")
                enabled: !client.busy && pane.calendars.some(item => item.writable && !pane.isHidden(item))
                onClicked: pane.openEvent(null)
            }
        }
        ScrollView {
            id: schedule
            visible: !pane.strip && pane.mode !== "Month"
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            Column {
                width: schedule.availableWidth
                Repeater {
                    model: pane.mode !== "Month" ? pane.range() : []
                    Rectangle {
                        id: dayRow
                        required property var modelData
                        required property int index
                        readonly property bool today: pane.key(modelData) === pane.todayKey
                        readonly property var dayEntries: pane.entries(modelData)
                        width: parent.width
                        height: Math.max(pane.mode === "Day" ? 120 : 44, dayEntries.length * 27 + 12)
                        radius: 6
                        color: today ? Qt.alpha(pane.accent, 0.07) : "transparent"
                        Rectangle {
                            visible: dayRow.index > 0
                            width: parent.width
                            height: 1
                            color: Qt.alpha(pane.outline, 0.55)
                        }
                        Column {
                            id: dayLabel
                            x: 8
                            y: 7
                            width: 52
                            Text {
                                textFormat: Text.PlainText
                                text: pane.formatDate(dayRow.modelData, "ddd").toLocaleUpperCase()
                                color: dayRow.today ? pane.accent : pane.muted
                                font.pixelSize: 10
                                font.bold: true
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: Qt.formatDate(dayRow.modelData, "d")
                                color: dayRow.today ? pane.accent : pane.foreground
                                font.pixelSize: 18
                                font.bold: dayRow.today
                            }
                        }
                        Column {
                            x: 68
                            y: 7
                            width: parent.width - 76
                            spacing: 3
                            Repeater {
                                model: dayRow.dayEntries
                                EntryChip {
                                    required property var modelData
                                    entry: modelData
                                    width: parent.width
                                }
                            }
                        }
                    }
                }
            }
        }
        ColumnLayout {
            visible: !pane.strip && pane.mode === "Month"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                spacing: 3
                Repeater {
                    model: pane.mode === "Month" ? pane.range().slice(0, 7) : []
                    Text {
                        textFormat: Text.PlainText
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        horizontalAlignment: Text.AlignHCenter
                        text: pane.formatDate(modelData, "ddd")
                        color: pane.muted
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7
                columnSpacing: 3
                rowSpacing: 3
                Repeater {
                    model: pane.mode === "Month" ? pane.range() : []
                    Rectangle {
                        id: cell
                        required property var modelData
                        readonly property bool today: pane.key(modelData) === pane.todayKey
                        readonly property bool inMonth: modelData.getMonth() === pane.cursor.getMonth()
                        readonly property var dayEntries: pane.entries(modelData)
                        readonly property int fits: Math.max(0, Math.floor((height - 26) / 20))
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        Layout.minimumHeight: 48
                        radius: 6
                        color: today ? Qt.alpha(pane.accent, 0.08) : inMonth ? Qt.alpha(pane.outline, 0.18) : "transparent"
                        clip: true
                        Rectangle {
                            x: 4
                            y: 4
                            width: 20
                            height: 20
                            radius: 10
                            color: cell.today ? pane.accent : "transparent"
                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: cell.modelData.getDate()
                                color: cell.today ? pane.baseBackground : cell.inMonth ? pane.foreground : pane.muted
                                font.pixelSize: 11
                                font.bold: cell.today
                            }
                        }
                        Column {
                            x: 3
                            y: 26
                            width: parent.width - 6
                            spacing: 2
                            Repeater {
                                model: cell.dayEntries.length > cell.fits ? cell.dayEntries.slice(0, Math.max(0, cell.fits - 1)) : cell.dayEntries
                                EntryChip {
                                    required property var modelData
                                    entry: modelData
                                    dense: true
                                    width: parent.width
                                }
                            }
                            Text {
                                textFormat: Text.PlainText
                                visible: cell.dayEntries.length > cell.fits
                                text: strings.t("+%1 more").arg(cell.dayEntries.length - Math.max(0, cell.fits - 1))
                                color: pane.muted
                                font.pixelSize: 10
                                leftPadding: 4
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            onDoubleClicked: {
                                pane.cursor = cell.modelData;
                                pane.mode = "Day";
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
                id: calendarItem
                required property var modelData
                contentItem: Text {
                    leftPadding: !calendarItem.mirrored && calendarItem.indicator ? calendarItem.indicator.width + calendarItem.spacing : 0
                    rightPadding: calendarItem.mirrored && calendarItem.indicator ? calendarItem.indicator.width + calendarItem.spacing : 0
                    text: calendarItem.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    color: calendarItem.palette.text
                    font: calendarItem.font
                }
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
        title: pane.selectedEvent ? strings.t("Event details") : strings.t("New event")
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
                placeholderText: strings.t("Title")
            }
            CheckBox {
                id: allDay
                text: strings.t("All day")
                enabled: editor.editable
            }
            Label {
                textFormat: Text.PlainText
                text: allDay.checked ? strings.t("Start and exclusive end (YYYY-MM-DD)") : strings.t("Start and end in local time (YYYY-MM-DD HH:MM)")
            }
            WorkspaceField {
                id: startField
                readOnly: !editor.editable
                Layout.fillWidth: true
                Accessible.name: strings.t("Start")
            }
            WorkspaceField {
                id: endField
                readOnly: !editor.editable
                Layout.fillWidth: true
                Accessible.name: strings.t("End")
            }
            WorkspaceField {
                id: recurrence
                visible: !pane.selectedEvent
                Layout.fillWidth: true
                placeholderText: strings.t("Optional recurrence, e.g. FREQ=WEEKLY")
            }
            WorkspaceEditor {
                id: description
                readOnly: !editor.editable
                Layout.fillWidth: true
                placeholderText: strings.t("Description")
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
                    text: strings.t("Save")
                    visible: editor.editable
                    enabled: !client.busy && titleField.text.trim().length > 0
                    onClicked: pane.saveEvent(pane.selectedEvent ? "update" : "create")
                }
                WorkspaceButton {
                    text: strings.t("Delete")
                    visible: !!pane.selectedEvent && editor.editable
                    enabled: !client.busy
                    onClicked: confirmDelete.open()
                }
                WorkspaceButton {
                    text: strings.t("Close")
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
        title: strings.t("Delete this event?")
        modal: true
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: pane.saveEvent("delete")
    }
}
