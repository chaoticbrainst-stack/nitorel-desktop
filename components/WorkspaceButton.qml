import QtQuick
import qs.Commons as Commons
import QtQuick.Controls.Basic as Basic

Basic.Button {
    id: button
    // primary: filled accent. subtle: no fill until hovered, for secondary actions.
    property bool primary: false
    property bool subtle: false
    property bool danger: false
    implicitHeight: 28
    padding: 5
    leftPadding: 10
    rightPadding: 10
    font.pixelSize: 12
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    background: Rectangle {
        implicitWidth: 28
        implicitHeight: 28
        radius: 6
        color: !button.enabled ? (button.subtle ? "transparent" : Qt.alpha(button.palette.button, 0.16))
            : button.primary ? (button.down ? Qt.darker(button.palette.highlight, 1.12) : button.hovered ? Qt.lighter(button.palette.highlight, 1.08) : button.palette.highlight)
            : button.checked || button.highlighted ? Qt.alpha(button.palette.highlight, 0.22)
            : button.down ? Qt.alpha(button.palette.highlight, 0.26)
            : button.hovered ? Qt.alpha(button.palette.highlight, 0.13)
            : button.subtle ? "transparent" : Qt.alpha(button.palette.button, 0.42)
        border.color: button.palette.highlight
        border.width: button.visualFocus ? 2 : 0
        Behavior on color {
            ColorAnimation {
                duration: Commons.Style.duration(90)
            }
        }
    }
    contentItem: Text {
        text: button.text
        font: button.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: button.primary && button.enabled ? button.palette.highlightedText
            : !button.enabled ? Qt.alpha(button.palette.buttonText, 0.42)
            : button.danger && button.hovered ? "#c0392b"
            : button.checked || button.highlighted ? button.palette.highlight
            : Qt.alpha(button.palette.buttonText, button.subtle && !button.hovered ? 0.78 : 1)
    }
}
