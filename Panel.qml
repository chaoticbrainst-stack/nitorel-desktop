import QtQuick
import QtQuick.Layouts
import Quickshell
import "components" as UI

Item {
    id: root
    property var shell
    property var manifest
    property var pluginRegistry
    property var barWidgetRegistry
    property string omarchyPath: ""
    property bool opened: false
    function open(payloadJson) {
        opened = true
        taskPane.refresh()
        vaultPane.restore()
        nitorelLink.loadRange(plannerPane.visibleFrom, plannerPane.visibleTo)
        nitorelLink.refresh()
        console.info("Nitorel P0: open")
    }
    function close() {
        opened = false
        console.info("Nitorel P0: close")
    }

    FloatingWindow {
        id: desktop
        title: "Nitorel Desktop"
        implicitWidth: 1200
        implicitHeight: 760
        visible: root.opened
        color: "#151719"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Text { text: "nitorel."; color: "#e3e6e7"; font.pixelSize: 26; font.bold: true }
                Text { text: "Desktop / MVP 0.1"; color: "#a0a9af"; font.pixelSize: 14 }
                Item { Layout.fillWidth: true }
                UI.NitorelLink { id: nitorelLink }
                Rectangle {
                    implicitWidth: 88; implicitHeight: 32; radius: 5; color: "#30363a"
                    Text { anchors.centerIn: parent; text: "Close"; color: "#e3e6e7" }
                    MouseArea { anchors.fill: parent; onClicked: root.close() }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 26
                    UI.TasksPane { id: taskPane; caption: "Tasks / TickTick"; detail: "Refresh to load tasks"; Layout.fillWidth: true; Layout.fillHeight: true }
                    UI.HabitPane { caption: "Habit"; detail: nitorelLink.connected ? nitorelLink.habitStatus : "Connect Nitorel"; habits: nitorelLink.habits; connected: nitorelLink.connected; loaded: nitorelLink.habitLoaded; habitDate: nitorelLink.habitDate; busy: nitorelLink.busy; onRefreshRequested: nitorelLink.refreshHabits(); Layout.fillWidth: true; Layout.fillHeight: true }
                    UI.LocalCapturePane { caption: "Quick Capture"; vaultPath: vaultPane.configured ? vaultPane.vaultPath : ""; onSaved: vaultPane.restore(); Layout.fillWidth: true; Layout.fillHeight: true }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 42
                    UI.PlannerPane { id: plannerPane; caption: "Planner"; nitorelEntries: nitorelLink.entries; nitorelConnected: nitorelLink.connected; nitorelLoaded: nitorelLink.plannerLoaded; nitorelStale: nitorelLink.plannerStale; nitorelFrom: nitorelLink.loadedFrom; nitorelTo: nitorelLink.loadedTo; onRangeRequested: (from, to) => nitorelLink.loadRange(from,to); tasks: taskPane.tasks; loaded: taskPane.updated !== ""; stale: taskPane.stale; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 3 }
                    UI.DailyPane { caption: "Daily note"; detail: "Load today from configured vault"; vaultPath: vaultPane.configured ? vaultPane.vaultPath : ""; dailyFolder: vaultPane.dailyFolder; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 1 }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 32
                    UI.VaultPane { id: vaultPane; caption: "Obsidian"; detail: "Choose your vault"; Layout.fillWidth: true; Layout.fillHeight: true }
                    UI.LocalCapturePane { caption: "Hermes draft"; vaultPath: vaultPane.configured ? vaultPane.vaultPath : ""; onSaved: vaultPane.restore(); Layout.fillWidth: true; Layout.fillHeight: true }
                }
            }
            Text { text: "MVP 0.1 • TickTick · Planner / Habit read-only · Obsidian local capture · Hermes draft only"; color: "#a0a9af"; font.pixelSize: 12 }
        }
    }
}
