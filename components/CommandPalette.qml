import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: commandPalette
    property Commons.Translations strings: Commons.Translations {
        directory: Qt.resolvedUrl("../i18n")
    }
    property var commands: []
    readonly property var matches: commands.filter(item => item.label.toLocaleLowerCase().includes(query.text.toLocaleLowerCase()))
    signal invoke(string id)
    modal: true
    padding: 14
    title: strings.t("Command palette")
    width: Math.min(520, parent.width - 24)
    height: Math.min(440, parent.height - 24)
    onOpened: {
        query.clear();
        results.currentIndex = 0;
        query.forceActiveFocus();
    }
    function run(index) {
        if (index < 0 || index >= matches.length)
            return;
        const selected = matches[index].id;
        close();
        invoke(selected);
    }
    ColumnLayout {
        anchors.fill: parent
        WorkspaceField {
            id: query
            Layout.fillWidth: true
            placeholderText: strings.t("Search commands")
            onTextChanged: results.currentIndex = 0
            onAccepted: commandPalette.run(results.currentIndex)
            Keys.onDownPressed: results.incrementCurrentIndex()
            Keys.onUpPressed: results.decrementCurrentIndex()
        }
        ListView {
            id: results
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: commandPalette.matches
            delegate: ItemDelegate {
                id: command
                required property var modelData
                required property int index
                width: results.width
                implicitHeight: 32
                text: modelData.label
                highlighted: index === results.currentIndex
                onClicked: commandPalette.run(index)
                background: Rectangle {
                    radius: 6
                    color: command.highlighted ? Qt.alpha(command.palette.highlight, 0.2) : command.hovered ? Qt.alpha(command.palette.highlight, 0.1) : "transparent"
                }
                contentItem: Text {
                    text: command.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    color: command.palette.text
                    font.pixelSize: 13
                }
            }
        }
    }
}
