import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

// Daily note stored in Nitorel Marks: one note per day, kept in the Marks inbox.
PanelFrame {
    id: pane
    required property var account
    property bool active: false
    property bool previewing: false
    property string day: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property string loadedDay: ""
    property string savedText: ""
    property var updatedAt: null
    property var conflict: null
    property string operationKey: ""
    property string operationFingerprint: ""
    property string sentBody: ""
    property string sentDay: ""
    property string savedAt: ""
    property alias draft: editor.text
    readonly property bool dirty: loadedDay === day && editor.text !== savedText
    readonly property bool canRead: account.connected && account.capabilities.dailyRead === true
    readonly property bool canWrite: account.connected && account.capabilities.dailyWrite === true
    readonly property bool isToday: day === Qt.formatDate(new Date(), "yyyy-MM-dd")
    needsSetup: !account.busy && !client.busy && !canRead
    setupPage: 2
    busy: client.busy

    Settings {
        id: preference
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-layout.ini"
        category: "DailyNote"
        property bool autosave: true
    }
    Binding {
        target: pane
        property: "detail"
        value: !pane.account.connected ? pane.strings.t("Connect Nitorel in Settings")
            : !pane.canRead ? pane.strings.t("Authorize Nitorel Marks in Settings")
            : pane.conflict ? pane.strings.t("This note changed in Marks")
            : pane.message !== "" ? pane.message
            : pane.dirty ? pane.strings.t("Unsaved changes")
            : pane.savedAt !== "" ? pane.strings.t("Saved to the Marks inbox · %1").arg(pane.savedAt)
            : pane.loadedDay === pane.day ? pane.strings.t("Kept in the Marks inbox")
            : pane.strings.t("Loading %1").arg(pane.formatDate(new Date(pane.day + "T12:00:00"), "d MMMM"))
    }
    property string message: ""

    function openToday() {
        showDay(Qt.formatDate(new Date(), "yyyy-MM-dd"));
    }
    function showDay(value) {
        if (dirty || client.busy)
            return;
        if (value !== day) {
            day = value;
            loadedDay = "";
            savedAt = "";
            conflict = null;
        }
        load();
    }
    function shiftDay(delta) {
        const next = new Date(day + "T12:00:00");
        next.setDate(next.getDate() + delta);
        showDay(Qt.formatDate(next, "yyyy-MM-dd"));
    }
    function load() {
        if (active && canRead && !dirty)
            client.request("daily-get", {
                date: day
            });
    }
    function save(force) {
        if (!canWrite || client.busy || loadedDay !== day || (!dirty && !force))
            return;
        const body = editor.text;
        const fingerprint = JSON.stringify([day, body, updatedAt]);
        if (!operationKey || fingerprint !== operationFingerprint) {
            operationKey = Qt.md5(Date.now() + ":" + Math.random());
            operationFingerprint = fingerprint;
        }
        sentBody = body;
        sentDay = day;
        message = "";
        client.request("daily-put", {
            date: day,
            body: body,
            expectedUpdatedAt: updatedAt,
            operationId: operationKey
        });
    }
    // Conflict choices: take the Marks copy, or write the draft over it.
    function useMarksCopy() {
        if (!conflict)
            return;
        savedText = conflict.body;
        editor.text = conflict.body;
        updatedAt = conflict.updatedAt;
        conflict = null;
    }
    function keepMine() {
        if (!conflict)
            return;
        updatedAt = conflict.updatedAt;
        conflict = null;
        save(true);
    }
    onActiveChanged: if (active)
        openToday()
    Connections {
        target: pane.account
        function onAccountChanged() {
            if (!pane.dirty)
                pane.load();
        }
    }
    Timer {
        // Roll over to the new day at midnight unless a draft is open.
        interval: 60000
        repeat: true
        running: pane.active
        onTriggered: {
            const today = Qt.formatDate(new Date(), "yyyy-MM-dd");
            if (pane.loadedDay !== today && !pane.dirty && pane.loadedDay === Qt.formatDate(new Date(Date.now() - 86400000), "yyyy-MM-dd"))
                pane.showDay(today);
        }
    }
    Timer {
        id: autosaveTimer
        interval: 2000
        onTriggered: if (pane.active && preference.autosave && pane.dirty && !pane.conflict)
            pane.save(false)
    }
    ProviderProcess {
        id: client
        adapter: "nitorel_mcp.py"
        onFinished: (operation, result) => {
            if (!result.ok) {
                pane.message = pane.strings.t(result.error);
                return;
            }
            const data = result.data;
            if (operation === "daily-get") {
                if (data.date !== pane.day || pane.dirty)
                    return;
                pane.savedText = data.body;
                editor.text = data.body;
                pane.updatedAt = data.updatedAt;
                pane.loadedDay = data.date;
                pane.message = "";
            } else if (operation === "daily-put") {
                if (data.status === "conflict") {
                    pane.conflict = {
                        body: data.body,
                        updatedAt: data.updatedAt
                    };
                    return;
                }
                pane.operationKey = "";
                if (data.date === pane.day) {
                    pane.savedText = pane.sentBody;
                    pane.updatedAt = data.updatedAt;
                }
                pane.savedAt = pane.formatDate(new Date(), "HH:mm");
                if (pane.dirty && preference.autosave)
                    autosaveTimer.restart();
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            WorkspaceButton {
                subtle: true
                text: Commons.I18n.rightToLeft ? "›" : "‹"
                font.pixelSize: 15
                Accessible.name: pane.strings.t("Previous day")
                enabled: !pane.dirty && !pane.busy
                onClicked: pane.shiftDay(-1)
            }
            Text {
                text: pane.formatDate(new Date(pane.day + "T12:00:00"), "dddd, d MMMM")
                textFormat: Text.PlainText
                color: pane.isToday ? pane.foreground : pane.accent
                font.pixelSize: 13
                font.bold: true
            }
            WorkspaceButton {
                subtle: true
                text: Commons.I18n.rightToLeft ? "‹" : "›"
                font.pixelSize: 15
                Accessible.name: pane.strings.t("Next day")
                enabled: !pane.dirty && !pane.busy && !pane.isToday
                onClicked: pane.shiftDay(1)
            }
            WorkspaceButton {
                visible: !pane.isToday
                subtle: true
                font.pixelSize: 11
                text: pane.strings.t("Today")
                enabled: !pane.dirty && !pane.busy
                onClicked: pane.openToday()
            }
            Rectangle {
                visible: pane.dirty
                Layout.leftMargin: 4
                implicitWidth: 7
                implicitHeight: 7
                radius: 3.5
                color: pane.warning
            }
            Item {
                Layout.fillWidth: true
            }
            WorkspaceButton {
                subtle: true
                checkable: true
                checked: preference.autosave
                text: pane.strings.t("Autosave")
                font.pixelSize: 11
                onToggled: preference.autosave = checked
            }
            WorkspaceButton {
                subtle: true
                text: pane.previewing ? pane.strings.t("Edit") : pane.strings.t("Preview")
                enabled: pane.loadedDay === pane.day
                onClicked: pane.previewing = !pane.previewing
            }
            WorkspaceButton {
                subtle: true
                text: "Marks"
                Accessible.name: pane.strings.t("Open Nitorel Marks")
                onClicked: Qt.openUrlExternally("https://marks.nitorel.com/app")
            }
            WorkspaceButton {
                primary: true
                text: pane.strings.t("Save")
                visible: !preference.autosave || pane.dirty
                enabled: pane.canWrite && pane.dirty && !pane.busy && !pane.conflict
                onClicked: pane.save(false)
            }
        }
        Rectangle {
            visible: !!pane.conflict
            Layout.fillWidth: true
            implicitHeight: conflictRow.implicitHeight + 12
            radius: 6
            color: Qt.alpha(pane.warning, 0.14)
            RowLayout {
                id: conflictRow
                anchors.fill: parent
                anchors.margins: 6
                anchors.leftMargin: 10
                spacing: 4
                Text {
                    Layout.fillWidth: true
                    text: pane.strings.t("This note changed in Marks since you opened it. Your draft is kept.")
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    color: pane.foreground
                    font.pixelSize: 12
                }
                WorkspaceButton {
                    subtle: true
                    font.pixelSize: 11
                    text: pane.strings.t("Use the Marks copy")
                    onClicked: pane.useMarksCopy()
                }
                WorkspaceButton {
                    font.pixelSize: 11
                    text: pane.strings.t("Keep mine")
                    enabled: pane.canWrite && !pane.busy
                    onClicked: pane.keepMine()
                }
            }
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
                onTextChanged: if (pane.dirty && preference.autosave)
                    autosaveTimer.restart()
                readOnly: pane.loadedDay !== pane.day || !pane.canWrite
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: "monospace"
                font.pixelSize: 12
                placeholderText: pane.canWrite ? pane.strings.t("Write today's note. It is saved to your Marks inbox.") : pane.strings.t("Authorize Marks changes in Settings to edit")
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
                        pane.save(false);
                        event.accepted = true;
                    }
                }
            }
        }
    }
}
