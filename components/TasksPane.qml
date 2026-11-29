import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property var tasks: []
    property string updated: ""
    property bool stale: false
    function refresh() {
        if (busy) return
        busy = true
        worker.command = ["python3", decodeURIComponent(Qt.resolvedUrl("../providers/ticktick.py").toString().replace(/^file:\/\//, ""))]
        worker.running = true
    }
    Process {
        id: worker
        stdout: StdioCollector { id: output }
        onExited: function(code, exitStatus) {
            pane.busy = false
            try {
                let response = JSON.parse(output.text)
                if (code !== 0 || !response.ok) {
                    pane.stale = true
                    pane.detail = (pane.updated ? "Stale · " : "") + (response.error || "Request failed")
                    return
                }
                pane.stale = false
                pane.tasks = response.items
                pane.updated = new Date().toLocaleTimeString()
                pane.detail = pane.tasks.length + " open tasks · " + pane.updated
            } catch (e) {
                pane.stale = true
                pane.detail = "Invalid provider response"
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            TextField { id: filter; Layout.fillWidth: true; placeholderText: "Search tasks" }
            Button { text: "Refresh"; enabled: !pane.busy; onClicked: pane.refresh() }
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: pane.tasks.filter(t => t.title.toLowerCase().includes(filter.text.toLowerCase()))
            delegate: Column {
                required property var modelData
                width: ListView.view.width
                spacing: 3
                Text { width: parent.width; text: modelData.title; color: pane.foreground; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
                Text { width: parent.width; visible: modelData.due !== ""; text: modelData.due; color: pane.muted; font.pixelSize: 11; textFormat: Text.PlainText }
                Rectangle { width: parent.width; height: 1; color: pane.outline }
            }
        }
    }
}
