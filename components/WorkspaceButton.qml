import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Button {
    id: button
    property bool primary: false
    implicitHeight: 30
    padding: 6
    leftPadding: 10
    rightPadding: 10
    font.pixelSize: 12
    focusPolicy: Qt.StrongFocus
    background: Rectangle {
        implicitWidth: 34
        implicitHeight: 30
        radius: 4
        color: !button.enabled ? Qt.alpha(button.palette.button, 0.25)
            : button.primary ? button.palette.highlight
            : button.down ? Qt.alpha(button.palette.highlight, 0.25)
            : button.hovered || button.checked ? Qt.alpha(button.palette.highlight, 0.14)
            : Qt.alpha(button.palette.button, 0.45)
        border.color: button.activeFocus ? button.palette.highlight : Qt.alpha(button.palette.windowText, button.enabled ? 0.18 : 0.08)
        border.width: button.activeFocus ? 2 : 1
    }
    contentItem: Text {
        text: button.text
        font: button.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: button.primary && button.enabled ? button.palette.highlightedText
              : Qt.alpha(button.palette.buttonText, button.enabled ? 1 : 0.52)
    }
}
