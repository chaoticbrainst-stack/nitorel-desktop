import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.ComboBox {
    id: select
    implicitHeight: 30
    padding: 7
    leftPadding: 9
    rightPadding: 24
    font.pixelSize: 12
    hoverEnabled: true
    contentItem: Text {
        text: select.displayText
        color: select.palette.text
        font: select.font
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    indicator: Text {
        text: "⌄"
        color: Qt.alpha(select.palette.text, 0.7)
        font.pixelSize: 14
        x: select.width - width - 9
        y: (select.height - height) / 2 - 2
    }
    background: Rectangle {
        implicitHeight: 30
        radius: 6
        color: select.hovered ? Qt.tint(select.palette.base, Qt.alpha(select.palette.highlight, 0.06)) : select.palette.base
        border.color: select.activeFocus ? select.palette.highlight : Qt.alpha(select.palette.text, 0.12)
        border.width: select.activeFocus ? 2 : 1
    }
}
