import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.ComboBox {
    id: select
    implicitHeight: 32
    padding: 7
    rightPadding: 24
    font.pixelSize: 12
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
        color: select.palette.text
        font.pixelSize: 15
        x: select.width - width - 8
        y: (select.height - height) / 2
    }
    background: Rectangle {
        implicitHeight: 32
        radius: 4
        color: select.palette.base
        border.color: select.activeFocus ? select.palette.highlight : Qt.alpha(select.palette.text, 0.22)
        border.width: select.activeFocus ? 2 : 1
    }
}
