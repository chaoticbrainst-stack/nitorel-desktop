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
    // Options often come from providers (projects, lists, chats); render them as plain text.
    delegate: Basic.ItemDelegate {
        id: option
        required property var model
        required property int index
        width: ListView.view ? ListView.view.width : select.width
        implicitHeight: 28
        highlighted: select.highlightedIndex === index
        text: select.textRole ? (Array.isArray(select.model) ? model.modelData[select.textRole] : model[select.textRole]) : model.modelData
        background: Rectangle {
            radius: 4
            color: option.highlighted ? Qt.alpha(select.palette.highlight, 0.18) : "transparent"
        }
        contentItem: Text {
            text: option.text === undefined || option.text === null ? "" : String(option.text)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            color: select.currentIndex === option.index ? select.palette.highlight : select.palette.text
            font: select.font
        }
    }
    indicator: Text {
        text: "⌄"
        textFormat: Text.PlainText
        color: Qt.alpha(select.palette.text, 0.7)
        font.pixelSize: 14
        x: select.mirrored ? 9 : select.width - width - 9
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
