import QtQuick
import QtQuick.Layouts
import Quickshell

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
                Text { text: "Desktop / Native P0"; color: "#a0a9af"; font.pixelSize: 14 }
                Item { Layout.fillWidth: true }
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
                    WorkspaceTile { caption: "Tasks"; detail: "Provider not connected"; Layout.fillWidth: true; Layout.fillHeight: true }
                    WorkspaceTile { caption: "Habit"; detail: "Integration pending"; Layout.fillWidth: true; Layout.fillHeight: true }
                    WorkspaceTile { caption: "Dump"; detail: "Integration pending"; Layout.fillWidth: true; Layout.fillHeight: true }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 42
                    WorkspaceTile { caption: "Planner"; detail: "Day / Week / Month"; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 3 }
                    WorkspaceTile { caption: "Daily note"; detail: "Vault not connected"; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 1 }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 32
                    WorkspaceTile { caption: "Obsidian"; detail: "Vault not connected"; Layout.fillWidth: true; Layout.fillHeight: true }
                    WorkspaceTile { caption: "Hermes"; detail: "Agent gateway not connected"; Layout.fillWidth: true; Layout.fillHeight: true }
                }
            }
            Text { text: "P0 • Native window lifecycle test • No provider requests"; color: "#a0a9af"; font.pixelSize: 12 }
        }
    }
}
