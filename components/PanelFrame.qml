import QtQuick
import QtQuick.Layouts

Rectangle {
    id: frame
    property string caption: ""
    property string detail: ""
    property color surface: "#1d2023"
    property color foreground: "#e3e6e7"
    property color muted: "#a0a9af"
    property color outline: "#30363a"
    property bool busy: false
    default property alias content: contentItem.data
    implicitWidth: 160
    implicitHeight: 80
    color: surface
    border.color: outline
    radius: 7
    palette.window: frame.surface
    palette.base: "#252a2e"
    palette.alternateBase: frame.surface
    palette.text: frame.foreground
    palette.windowText: frame.foreground
    palette.button: "#30363a"
    palette.buttonText: frame.foreground
    palette.placeholderText: frame.muted
    palette.highlight: "#638a72"
    palette.highlightedText: "#ffffff"
    data: [ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8
        Text { text: frame.caption; color: frame.foreground; font.pixelSize: 15; font.bold: true; textFormat: Text.PlainText }
        Text { visible: text.length > 0; text: frame.busy ? "Loading…" : frame.detail; color: frame.muted; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
        Item { id: contentItem; Layout.fillWidth: true; Layout.fillHeight: true; clip: true }
    }]
}
