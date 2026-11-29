import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

PanelFrame {
    id: pane
    property alias draft: editor.text
    property bool available: false
    property alias headerContent: header.data
    signal submitted(string text)
    function focusDraft() { editor.forceActiveFocus() }
    function submit() {
        if (available && !busy && editor.text.trim().length > 0)
            submitted(editor.text)
    }
    function confirmSaved(original) {
        if (editor.text === original) editor.clear()
    }
    ColumnLayout {
        anchors.fill: parent
        ColumnLayout { id: header; Layout.fillWidth: true }
        Label {
            visible: !pane.available && editor.text.length === 0
            text: qsTr("Connect an account with capture permission to add notes here.")
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            color: pane.muted
            Layout.fillWidth: true
        }
        ScrollView {
            visible: pane.available || editor.text.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            WorkspaceEditor {
                id: editor
                placeholderText: "Write here…"
                wrapMode: TextEdit.Wrap
                color: pane.foreground
                placeholderTextColor: pane.muted
                background: Rectangle { color: pane.surface; border.color: pane.outline; radius: 4 }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return && (event.modifiers & Qt.ControlModifier)) {
                        pane.submit()
                        event.accepted = true
                    }
                }
            }
        }
        WorkspaceButton {
            visible: pane.available
            primary: true
            text: qsTr("Save")
            enabled: pane.available && !pane.busy && editor.text.trim().length > 0
            onClicked: pane.submit()
        }
    }
}
