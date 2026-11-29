import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: palette
    property var commands: []
    readonly property var matches: commands.filter(item => item.label.toLocaleLowerCase().includes(query.text.toLocaleLowerCase()))
    signal invoke(string id)
    modal: true
    padding: 14
    title: qsTr("Command palette")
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
            placeholderText: qsTr("Search commands")
            onTextChanged: results.currentIndex = 0
            onAccepted: palette.run(results.currentIndex)
            Keys.onDownPressed: results.incrementCurrentIndex()
            Keys.onUpPressed: results.decrementCurrentIndex()
        }
        ListView {
            id: results
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: palette.matches
            delegate: ItemDelegate {
                required property var modelData
                required property int index
                width: results.width
                text: modelData.label
                highlighted: index === results.currentIndex
                onClicked: palette.run(index)
            }
        }
    }
}
