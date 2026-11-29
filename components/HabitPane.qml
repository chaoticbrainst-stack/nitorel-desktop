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

    property string accountSignature: ""
    busy: client.busy
    function refresh() {
        if (!active || !account.capabilities.habitRead)
            return;
        needsRefresh = !client.request("habits", {
            date: day
        });
    }
    // Habit has its own provider process so it never queues behind the account check or Dump.
    ProviderProcess {
        id: client
        adapter: "nitorel_mcp.py"
        onFinished: (operation, result) => pane.handle(operation, result)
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
            const signature = pane.account.connected ? [pane.account.accountName, pane.account.capabilities.habitRead === true, pane.account.capabilities.habitWrite === true].join("\n") : "";
            if (signature === pane.accountSignature && pane.loadedDay !== "")
                return pane.refresh();
            // Only a different account or permission set discards what is on screen.
            pane.accountSignature = signature;
            pane.habits = [];
            pane.loadedDay = "";
            pane.detail = !pane.account.connected ? qsTr("Connect Nitorel in Settings") : pane.account.capabilities.habitRead ? qsTr("Loading habits") : qsTr("Habit is unavailable on the connected Nitorel service");
            pane.refresh();
        }
    }
    function handle(operation, result) {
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
        if (!client.request("habit-check-in", input))
            detail = qsTr("Habit is busy; try again");
    }
    readonly property bool canWrite: account.capabilities.habitWrite === true
    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 6
                radius: 3
                color: Qt.alpha(pane.outline, 0.6)
                Rectangle {
                    width: parent.width * pane.doneCount / Math.max(1, pane.habits.length)
                    height: parent.height
                    radius: 3
                    color: pane.doneCount === pane.habits.length && pane.habits.length > 0 ? pane.success : pane.accent
                    Behavior on width {
                        NumberAnimation {
                            duration: 220
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
            Text {
                Layout.alignment: Qt.AlignVCenter
                text: pane.loadedDay === pane.day ? qsTr("%1 / %2").arg(pane.doneCount).arg(pane.habits.length) : qsTr("Today")
                color: pane.foreground
                font.pixelSize: 12
                font.bold: true
            }
            WorkspaceButton {
                subtle: true
                text: "↻"
                font.pixelSize: 14
                Accessible.name: qsTr("Refresh habits")
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Refresh")
                enabled: !pane.busy && pane.account.capabilities.habitRead === true
                onClicked: pane.refresh()
            }
        }
        ListView {
            id: habitList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 1
            boundsBehavior: Flickable.StopAtBounds
            model: pane.loadedDay === pane.day ? pane.habits : []
            delegate: Rectangle {
                id: habitRow
                required property var modelData
                readonly property bool done: modelData.complete === true
                width: ListView.view.width
                implicitHeight: 32
                radius: 6
                color: rowHover.hovered ? pane.elevated : "transparent"
                HoverHandler {
                    id: rowHover
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 4
                    spacing: 9
                    AbstractButton {
                        id: toggle
                        implicitWidth: 18
                        implicitHeight: 18
                        hoverEnabled: true
                        enabled: pane.canWrite && !pane.busy
                        Accessible.name: (habitRow.done ? qsTr("Undo %1") : qsTr("Check in %1")).arg(habitRow.modelData.name)
                        onClicked: pane.change(habitRow.modelData, habitRow.done ? Math.max(0, habitRow.modelData.progress - 1) : habitRow.modelData.target)
                        background: Rectangle {
                            radius: 9
                            color: habitRow.done ? pane.accent : toggle.hovered ? Qt.alpha(pane.accent, 0.16) : "transparent"
                            border.width: toggle.visualFocus ? 2 : 1.5
                            border.color: habitRow.done || toggle.visualFocus ? pane.accent : pane.muted
                            opacity: toggle.enabled || habitRow.done ? 1 : 0.5
                            Text {
                                anchors.centerIn: parent
                                visible: habitRow.done || toggle.hovered
                                text: "✓"
                                font.pixelSize: 11
                                font.bold: true
                                color: habitRow.done ? pane.baseBackground : pane.accent
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: habitRow.modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: 13
                        color: habitRow.done ? pane.muted : pane.foreground
                    }
                    Text {
                        visible: habitRow.modelData.target > 1
                        text: habitRow.modelData.progress + " / " + habitRow.modelData.target
                        color: pane.muted
                        font.pixelSize: 11
                    }
                    WorkspaceButton {
                        subtle: true
                        implicitHeight: 24
                        leftPadding: 7
                        rightPadding: 7
                        font.pixelSize: 11
                        text: qsTr("Progress")
                        visible: pane.canWrite && habitRow.modelData.target > 1 && (rowHover.hovered || activeFocus)
                        enabled: !pane.busy
                        onClicked: {
                            pane.selectedHabit = habitRow.modelData;
                            valueInput.text = String(habitRow.modelData.progress);
                            progressEditor.open();
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: pane.loadedDay === pane.day && pane.habits.length === 0
                text: qsTr("No habits scheduled today")
                color: pane.muted
                font.pixelSize: 12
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
