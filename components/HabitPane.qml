import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PanelFrame {
    id: pane
    property var habits: []
    property bool connected: false
    property bool loaded: false
    property string habitDate: ""
    signal refreshRequested()
    property int doneCount: habits.filter(h => h.complete === true).length
    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: pane.loaded ? pane.doneCount + " / " + pane.habits.length + " complete" : "Daily habits"
                color: pane.foreground
                font.bold: true
            }
            Button { text: "Refresh"; enabled: pane.connected && !pane.busy; onClicked: pane.refreshRequested() }
        }
        Rectangle {
            visible: pane.loaded
            Layout.fillWidth: true
            Layout.preferredHeight: 5
            radius: 3
            color: pane.outline
            Rectangle { width: parent.width * (pane.habits.length ? pane.doneCount/pane.habits.length : 0); height: parent.height; radius: 3; color: "#638a72" }
        }
        Text {
            visible: pane.loaded && pane.habits.length === 0
            text: "No habits scheduled for " + pane.habitDate
            color: pane.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 3
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            model: pane.loaded ? pane.habits : []
            delegate: Column {
                required property var modelData
                width: ListView.view.width
                spacing: 3
                RowLayout {
                    width: parent.width
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: (modelData.complete ? "✓  " : "○  ") + modelData.name
                        color: modelData.complete ? "#a9c4af" : pane.foreground
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: 12
                    }
                    Text {
                        text: modelData.progress + " / " + modelData.target + (modelData.duration ? " min" : "")
                        color: pane.muted
                        font.pixelSize: 11
                    }
                }
                Rectangle {
                    width: parent.width
                    height: 3
                    color: pane.outline
                    radius: 2
                    Rectangle {
                        width: parent.width * (modelData.target > 0 ? Math.min(1,Math.max(0,modelData.progress/modelData.target)) : (modelData.complete ? 1 : 0))
                        height: parent.height
                        color: "#638a72"
                        radius: 2
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Read-only · Nitorel MCP"; color: pane.muted; font.pixelSize: 11; Layout.fillWidth: true }
            Button { text: "Manage habits ↗"; onClicked: Qt.openUrlExternally("https://habit.nitorel.com/habit/") }
        }
    }
}
