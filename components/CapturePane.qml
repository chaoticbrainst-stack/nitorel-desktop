import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

PanelFrame {
    id: pane
    property alias draft: editor.text
    property bool available: false
    signal submitted(string text)
    function submit() {
        if (available && !busy && editor.text.trim().length > 0)
            submitted(editor.text)
    }
    function confirmSaved(original) {
        if (editor.text === original) editor.clear()
    }
    ColumnLayout {
        anchors.fill: parent
        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            TextArea {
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
        Button {
            text: pane.available ? "Save" : "Provider not connected"
            enabled: pane.available && !pane.busy && editor.text.trim().length > 0
            onClicked: pane.submit()
        }
    }
}
