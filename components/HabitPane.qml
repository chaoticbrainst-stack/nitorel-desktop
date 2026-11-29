import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PanelFrame {
    id: pane
    required property var account
    property bool active: false
    property var habits: []
    property string day: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property string loadedDay: ""
    property string changeKey: ""
    property string changeFingerprint: ""
    property var selectedHabit: null
    property bool needsRefresh: false
    readonly property int doneCount: habits.filter(habit => habit.complete === true).length

    busy: account.busy
    function refresh() {
        if (!active || !account.capabilities.habitRead)
            return;
        needsRefresh = !account.request("habits", {
            date: day
        });
    }
    onActiveChanged: if (active)
        refresh()
    Timer {
        interval: 60000
        running: pane.active && pane.account.connected
        repeat: true
        onTriggered: {
            const today = Qt.formatDate(new Date(), "yyyy-MM-dd");
            if (today !== pane.day) {
                pane.day = today;
                pane.refresh();
            }
        }
    }
    Connections {
        target: pane.account
        function onAccountChanged() {
            pane.habits = [];
            pane.loadedDay = "";
            pane.detail = !pane.account.connected ? qsTr("Connect Nitorel in Settings") : pane.account.capabilities.habitRead ? qsTr("Loading habits") : qsTr("Habit is unavailable on the connected Nitorel service");
            pane.refresh();
        }
        function onFinished(operation, result) {
            if (operation === "habits") {
                if (result.ok && result.data.date === pane.day) {
                    pane.habits = result.data.habits;
                    pane.loadedDay = result.data.date;
                    pane.detail = "";
                } else if (!result.ok)
                    pane.detail = result.error;
            } else if (operation === "habit-check-in") {
                if (result.ok) {
                    pane.changeKey = "";
                    progressEditor.close();
                    pane.needsRefresh = true;
                } else
                    pane.detail = result.error;
            }
            if (pane.needsRefresh && pane.active)
                Qt.callLater(pane.refresh);
        }
    }
    function change(habit, value) {
        const input = {
            date: day,
            habitId: habit.id,
            value: value
        };
        const fingerprint = JSON.stringify(input);
        if (!changeKey || fingerprint !== changeFingerprint) {
            changeKey = Qt.md5(Date.now() + ":" + Math.random());
            changeFingerprint = fingerprint;
        }
        input.operationId = changeKey;
        account.request("habit-check-in", input);
    }
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                text: pane.loadedDay === pane.day ? qsTr("%1 of %2 complete").arg(pane.doneCount).arg(pane.habits.length) : qsTr("Today")
                color: pane.foreground
            }
            WorkspaceButton {
                text: qsTr("Refresh")
                enabled: !pane.busy && pane.account.capabilities.habitRead === true
                onClicked: pane.refresh()
            }
        }
        Rectangle {
            visible: pane.habits.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 4
            radius: 2
            color: pane.outline
            Rectangle {
                width: parent.width * pane.doneCount / Math.max(1, pane.habits.length)
                height: parent.height
                radius: 2
                color: pane.accent
            }
        }
        Label {
            visible: pane.loadedDay === pane.day && pane.habits.length === 0
            text: qsTr("No habits scheduled today")
            color: pane.muted
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: pane.loadedDay === pane.day ? pane.habits : []
            delegate: RowLayout {
                width: ListView.view.width
                required property var modelData
                Label {
                    Layout.fillWidth: true
                    text: modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: pane.foreground
                }
                Label {
                    text: modelData.progress + " / " + modelData.target
                    color: pane.muted
                }
                WorkspaceButton {
                    text: modelData.complete ? qsTr("Undo") : qsTr("Check in")
                    visible: pane.account.capabilities.habitWrite === true
                    enabled: !pane.busy
                    onClicked: pane.change(modelData, modelData.complete ? Math.max(0, modelData.progress - 1) : modelData.target)
                }
                WorkspaceButton {
                    text: qsTr("Progress")
                    visible: pane.account.capabilities.habitWrite === true && modelData.target > 1
                    enabled: !pane.busy
                    onClicked: {
                        pane.selectedHabit = modelData;
                        valueInput.text = String(modelData.progress);
                        progressEditor.open();
                    }
                }
            }
        }
    }
    Dialog {
        id: progressEditor
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: qsTr("Set progress")
        standardButtons: Dialog.Close
        RowLayout {
            WorkspaceField {
                id: valueInput
                validator: DoubleValidator {
                    bottom: 0
                }
                placeholderText: qsTr("Progress")
            }
            WorkspaceButton {
                text: qsTr("Save")
                enabled: valueInput.acceptableInput && !pane.busy
                onClicked: pane.change(pane.selectedHabit, Number.fromLocaleString(Qt.locale(), valueInput.text))
            }
        }
    }
}
