import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

RowLayout {
    id: link
    property bool connected: false
    property bool busy: false
    property string accountName: ""
    property string message: "Nitorel disconnected"
    property string operation: ""
    property var entries: []
    property string rangeFrom: ""
    property string rangeTo: ""
    property string loadedFrom: ""
    property string loadedTo: ""
    property string sentFrom: ""
    property string sentTo: ""
    property bool plannerLoaded: false
    property bool plannerStale: false
    function request(op, args) {
        if (busy) return
        operation = op
        busy = true
        worker.command = ["python3",decodeURIComponent(Qt.resolvedUrl("../providers/nitorel_mcp.py").toString().replace(/^file:\/\//,"")),op].concat(args || [])
        worker.running = true
    }
    function loadRange(from, to) {
        rangeFrom = from
        rangeTo = to
        if (connected && !busy && from && to) {
            sentFrom = from
            sentTo = to
            request("planner",[from,to])
        }
    }
    function refresh() {
        if (connected) loadRange(rangeFrom,rangeTo)
        else request("account",[])
    }
    Process {
        id: worker
        stdout: StdioCollector { id: output }
        onExited: function(code, exitStatus) {
            link.busy = false
            try {
                let r = JSON.parse(output.text)
                if (code !== 0 || !r.ok) {
                    link.message = r.error || "MCP request failed"
                    if (link.operation === "planner") link.plannerStale = true
                    else if (link.operation !== "disconnect") {
                        link.connected = false
                        link.entries = []
                        link.plannerLoaded = false
                    }
                    return
                }
                if (link.operation === "disconnect") {
                    link.connected = false
                    link.accountName = ""
                    link.entries = []
                    link.plannerLoaded = false
                    link.message = "Nitorel disconnected locally"
                } else if (link.operation === "account" || link.operation === "connect") {
                    link.connected = true
                    link.accountName = r.data.name || "Nitorel account"
                    link.message = "Nitorel connected"
                    Qt.callLater(function() { link.loadRange(link.rangeFrom,link.rangeTo) })
                } else if (link.operation === "planner") {
                    link.entries = r.data.entries || []
                    link.loadedFrom = link.sentFrom
                    link.loadedTo = link.sentTo
                    link.plannerLoaded = true
                    link.plannerStale = false
                    link.message = "Nitorel connected"
                    if (link.rangeFrom !== link.sentFrom || link.rangeTo !== link.sentTo)
                        Qt.callLater(function() { link.loadRange(link.rangeFrom,link.rangeTo) })
                }
            } catch(e) {
                link.message = "Invalid MCP response"
                link.plannerStale = true
            }
        }
    }
    Text {
        text: link.busy ? "Nitorel · " + link.operation + "…" : link.connected ? link.accountName + " · " + link.message : link.message
        color: link.connected ? "#a9c4af" : "#a0a9af"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        Layout.maximumWidth: 300
    }
    Button { text: link.connected ? "Refresh Nitorel" : "Connect Nitorel"; enabled: !link.busy; onClicked: link.connected ? link.refresh() : link.request("connect",[]) }
    Button { text: "Disconnect"; visible: link.connected; enabled: !link.busy; onClicked: link.request("disconnect",[]) }
}
