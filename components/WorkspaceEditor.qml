import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.TextArea {
    id: field
    padding: 9
    font.pixelSize: 13
    color: palette.text
    placeholderTextColor: palette.placeholderText
    selectByMouse: true
    textFormat: TextEdit.PlainText
    background: Rectangle {
        radius: 6
        color: field.palette.base
        border.color: field.activeFocus ? field.palette.highlight : Qt.alpha(field.palette.text, 0.12)
        border.width: field.activeFocus ? 2 : 1
    }
}
