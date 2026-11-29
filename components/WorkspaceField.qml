import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.TextField {
    id: field
    implicitHeight: 32
    padding: 7
    font.pixelSize: 12
    color: palette.text
    placeholderTextColor: palette.placeholderText
    selectByMouse: true
    background: Rectangle {
        implicitHeight: 32
        radius: 4
        color: field.palette.base
        border.color: field.activeFocus ? field.palette.highlight : Qt.alpha(field.palette.text, 0.18)
        border.width: field.activeFocus ? 2 : 1
    }
}
