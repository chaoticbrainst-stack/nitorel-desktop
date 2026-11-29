import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

RowLayout {
    id: link
    palette.button: "#30363a"
    palette.buttonText: "#e3e6e7"
    palette.windowText: "#e3e6e7"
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
    property var habits: []
    property string habitDate: ""
    property string habitStatus: "Not loaded"
    property bool habitLoaded: false
    property bool habitPending: false
    property bool plannerPending: false
    function refreshHabits() {
        if (!connected) return
        habitPending = true
        drain()
    }
    function drain() {
        if (busy || !connected) return
        if (plannerPending && rangeFrom && rangeTo) {
            plannerPending = false
            sentFrom = rangeFrom
            sentTo = rangeTo
            request("planner",[sentFrom,sentTo])
        } else if (habitPending) {
            habitPending = false
            habitDate = Qt.formatDate(new Date(),"yyyy-MM-dd")
            habitStatus = "Loading…"
            habitLoaded = false
            habits = []
            request("habits",[habitDate])
        }
    }
    onConnectedChanged: if (!connected) {
        habits = []
        habitLoaded = false
        habitPending = false
        plannerPending = false
        habitStatus = "Connect Nitorel"
    }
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
        if (connected && from && to) { plannerPending = true; drain() }
    }
    function refresh() {
        if (connected) { habitPending = true; loadRange(rangeFrom,rangeTo); drain() }
        else request("account",[])
    }
    Timer {
        interval: 60000
        repeat: true
        running: link.connected
        onTriggered: if (link.habitDate !== Qt.formatDate(new Date(),"yyyy-MM-dd")) link.refreshHabits()
    }
    Process {
        id: worker
        stdout: StdioCollector { id: output }
        onExited: function(code, exitStatus) {
            link.busy = false
            try {
                let r = JSON.parse(output.text)
                if (code !== 0 || !r.ok) {
                    if (link.operation === "habits") {
                        link.habitStatus = r.error || "Habit request failed"
                        Qt.callLater(link.drain)
                        return
                    }
                    link.message = r.error || "MCP request failed"
                    if (link.operation === "planner") link.plannerStale = true
                    else if (link.operation !== "disconnect") {
                        link.connected = false
                        link.entries = []
                        link.plannerLoaded = false
                    }
                    Qt.callLater(link.drain)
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
                    link.habitPending = true
                    link.plannerPending = true
                } else if (link.operation === "planner") {
                    link.entries = r.data.entries || []
                    link.loadedFrom = link.sentFrom
                    link.loadedTo = link.sentTo
                    link.plannerLoaded = true
                    link.plannerStale = false
                    link.message = "Nitorel connected"
                    if (link.rangeFrom !== link.sentFrom || link.rangeTo !== link.sentTo) link.plannerPending = true
                } else if (link.operation === "habits") {
                    link.habits = r.data.habits
                    link.habitLoaded = true
                    link.habitStatus = "Loaded · " + link.habitDate
                }
            } catch(e) {
                if (link.operation === "habits") link.habitStatus = "Invalid Habit response"
                else { link.message = "Invalid MCP response"; link.plannerStale = true }
            }
            Qt.callLater(link.drain)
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
