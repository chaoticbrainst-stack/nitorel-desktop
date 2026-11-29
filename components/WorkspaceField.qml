import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.TextField {
    id: field
    implicitHeight: 30
    padding: 7
    leftPadding: 9
    font.pixelSize: 12
    color: palette.text
    placeholderTextColor: palette.placeholderText
    selectByMouse: true
    background: Rectangle {
        implicitHeight: 30
        radius: 6
        color: field.palette.base
        border.color: field.activeFocus ? field.palette.highlight : Qt.alpha(field.palette.text, field.hovered ? 0.22 : 0.12)
        border.width: field.activeFocus ? 2 : 1
    }
}
