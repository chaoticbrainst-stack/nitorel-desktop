import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PanelFrame {
    id: pane
    property var tasks: []
    property var nitorelEntries: []
    property bool nitorelConnected: false
    property bool nitorelLoaded: false
    property bool nitorelStale: false
    property string nitorelFrom: ""
    property string nitorelTo: ""
    property string visibleFrom: rangeKeys()[0]
    property string visibleTo: rangeKeys()[1]
    signal rangeRequested(string from, string to)
    onVisibleFromChanged: rangeDebounce.restart()
    onVisibleToChanged: rangeDebounce.restart()
    Timer { id: rangeDebounce; interval: 150; onTriggered: pane.rangeRequested(pane.visibleFrom,pane.visibleTo) }
    function rangeKeys() {
        let d = new Date(cursor.getFullYear(),cursor.getMonth(),cursor.getDate(),12)
        if (mode === "Month") d.setDate(1)
        if (mode !== "Day") d.setDate(d.getDate()-(d.getDay()+6)%7)
        let end = new Date(d)
        end.setDate(end.getDate()+(mode === "Month" ? 41 : mode === "Week" ? 6 : 0))
        return [key(d),key(end)]
    }
    function itemsFor(dateKey) {
        let items = tasks.filter(t => dueKey(t) === dateKey).map(t => {
            let d = new Date(t.due)
            let time = !isNaN(d.getTime()) && t.due.length > 10 ? Qt.formatTime(d,"HH:mm") : ""
            return {title:t.title, source:"TickTick", time:time, completed:false}
        })
        if (nitorelConnected && nitorelLoaded && dateKey >= nitorelFrom && dateKey <= nitorelTo) {
            items = items.concat(nitorelEntries.filter(e => e.date === dateKey).map(e => ({title:e.title,source:"Nitorel",time:e.time || "",completed:!!e.completed})))
        }
        return items.sort((a,b)=>(a.time || "").localeCompare(b.time || ""))
    }
    property bool loaded: false
    property bool stale: false
    property string mode: "Day"
    property date cursor: new Date()
    detail: (loaded ? (stale ? "TickTick stale" : "TickTick") : "TickTick not loaded") + " · " + (!nitorelConnected ? "Nitorel disconnected" : nitorelStale ? "Nitorel stale" : nitorelLoaded && nitorelFrom <= visibleFrom && nitorelTo >= visibleTo ? "Nitorel loaded" : "Nitorel loading / not loaded")
    function key(d) {
        return d.getFullYear() + "-" + String(d.getMonth()+1).padStart(2,"0") + "-" + String(d.getDate()).padStart(2,"0")
    }
    function dueKey(t) {
        if (!t.due) return ""
        if (/^\d{4}-\d{2}-\d{2}$/.test(t.due)) return t.due
        let d = new Date(t.due)
        return isNaN(d.getTime()) ? "" : key(d)
    }
    function days() {
        let d = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate(),12)
        let count = 1
        if (mode === "Month") { d.setDate(1); count = 42 }
        if (mode !== "Day") {
            d.setDate(d.getDate() - (d.getDay()+6)%7)
            if (mode === "Week") count = 7
        }
        let result = []
        for (let i=0; i<count; i++) {
            let date = new Date(d)
            result.push({day: date, dateKey: key(date), items: itemsFor(key(date))})
            d.setDate(d.getDate()+1)
        }
        return result
    }
    function move(n) {
        let d = new Date(cursor)
        if (mode === "Month") { d.setDate(1); d.setMonth(d.getMonth()+n) }
        else d.setDate(d.getDate()+n*(mode === "Week" ? 7 : 1))
        cursor = d
    }
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Layout.fillWidth: true
            Button { text: "‹"; onClicked: pane.move(-1) }
            Button { text: "Today"; onClicked: pane.cursor = new Date() }
            Button { text: "›"; onClicked: pane.move(1) }
            Item { Layout.fillWidth: true }
            Repeater {
                model: ["Day","Week","Month"]
                Button {
                    required property string modelData
                    text: modelData
                    checkable: true
                    checked: pane.mode === modelData
                    onClicked: pane.mode = modelData
                }
            }
        }
        Text { text: Qt.formatDate(pane.cursor, pane.mode === "Month" ? "MMMM yyyy" : "dddd, d MMMM yyyy"); color: pane.foreground; font.pixelSize: 18; font.bold: true }
        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            GridLayout {
                width: scroll.availableWidth
                columns: pane.mode === "Day" ? 1 : 7
                columnSpacing: 4
                rowSpacing: 4
                Repeater {
                    model: pane.days()
                    Rectangle {
                        id: cell
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: pane.mode === "Day" ? Math.max(130, body.implicitHeight+20) : Math.max(90,body.implicitHeight+20)
                        color: pane.surface
                        border.color: modelData.dateKey === pane.key(new Date()) ? "#638a72" : pane.outline
                        radius: 4
                        Column {
                            id: body
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 8
                            spacing: 5
                            Text { width: parent.width; text: Qt.formatDate(cell.modelData.day, pane.mode === "Day" ? "dddd d MMM" : "ddd d"); color: pane.muted; elide: Text.ElideRight; font.pixelSize: 11 }
                            Repeater {
                                model: cell.modelData.items
                                Rectangle {
                                    required property var modelData
                                    width: parent.width
                                    height: label.implicitHeight+12
                                    radius: 3
                                    color: modelData.source === "Nitorel" ? "#303d55" : "#34443e"
                                    Text { id: label; anchors.left: parent.left; anchors.right: parent.right; anchors.margins: 6; anchors.verticalCenter: parent.verticalCenter; text: (modelData.time ? modelData.time + " · " : "") + modelData.title + " [" + modelData.source + "]"; font.strikeout: modelData.completed; textFormat: Text.PlainText; wrapMode: Text.Wrap; color: pane.foreground; font.pixelSize: 12 }
                                }
                            }
                            Text { visible: cell.modelData.items.length === 0; width: parent.width; text: "No loaded entries"; color: pane.muted; wrapMode: Text.Wrap; font.pixelSize: 11 }
                        }
                    }
                }
            }
        }
    }
}
