import QtQuick

Rectangle {
    property string caption: ""
    property string detail: ""
    implicitWidth: 160
    implicitHeight: 80
    color: "#1d2023"
    border.color: "#30363a"
    radius: 7
    Column {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8
        Text { text: parent.parent.caption; color: "#e3e6e7"; font.pixelSize: 16; font.bold: true; textFormat: Text.PlainText }
        Text { width: parent.width; text: parent.parent.detail; color: "#a0a9af"; font.pixelSize: 12; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
    }
}
