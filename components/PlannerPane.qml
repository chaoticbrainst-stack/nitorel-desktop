import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts

// Nitorel Planner (day.nitorel.com): the next seven days, read-only.
PanelFrame {
    id: pane
    required property var account
    property bool active: false
    property var entries: []
    property string loadedFrom: ""
    property string from: Qt.formatDate(new Date(), "yyyy-MM-dd")
    readonly property int days: 7
    readonly property bool canRead: account.connected && account.capabilities.plannerRead === true
    readonly property var groups: {
        const result = [];
        for (let offset = 0; offset < days; offset++) {
            const day = new Date(from + "T12:00:00");
            day.setDate(day.getDate() + offset);
            const key = Qt.formatDate(day, "yyyy-MM-dd");
            const items = entries.filter(entry => entry.date === key).sort((a, b) => Number(a.completed) - Number(b.completed) || (a.time || "99:99").localeCompare(b.time || "99:99"));
            if (items.length || offset === 0)
                result.push({
                    key: key,
                    date: day,
                    offset: offset,
                    items: items
                });
        }
        return result;
    }
    readonly property int openCount: entries.filter(entry => !entry.completed).length
    needsSetup: !account.busy && !client.busy && !canRead
    setupPage: 2
    busy: client.busy

    Binding {
        target: pane
        property: "detail"
        value: !pane.account.connected ? pane.strings.t("Connect Nitorel in Settings")
            : !pane.canRead ? pane.strings.t("Planner is unavailable on the connected Nitorel service")
            : pane.message !== "" ? pane.message
            : pane.loadedFrom !== "" ? pane.strings.tn("%1 open this week", pane.openCount).arg(Commons.I18n.formatNumber(pane.openCount))
            : pane.strings.t("Loading %1").arg("Planner")
    }
    property string message: ""

    function refresh() {
        if (!active || !canRead)
            return;
        from = Qt.formatDate(new Date(), "yyyy-MM-dd");
        const last = new Date(from + "T12:00:00");
        last.setDate(last.getDate() + days - 1);
        client.request("planner-list", {
            from: from,
            to: Qt.formatDate(last, "yyyy-MM-dd")
        });
    }
    function dayLabel(group) {
        if (group.offset === 0)
            return strings.t("Today");
        if (group.offset === 1)
            return strings.t("Tomorrow");
        return formatDate(group.date, "dddd, d MMMM");
    }
    onActiveChanged: if (active)
        refresh()
    Connections {
        target: pane.account
        function onAccountChanged() {
            pane.refresh();
        }
    }
    Timer {
        interval: 300000
        repeat: true
        running: pane.active && pane.canRead
        onTriggered: pane.refresh()
    }
    ProviderProcess {
        id: client
        adapter: "nitorel_mcp.py"
        onFinished: (operation, result) => {
            if (result.ok) {
                pane.entries = result.data.entries;
                pane.loadedFrom = result.data.from;
                pane.message = "";
            } else
                pane.message = pane.strings.t(result.error);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: pane.strings.t("Next 7 days")
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 11
                font.bold: true
            }
            WorkspaceButton {
                subtle: true
                font.pixelSize: 11
                text: pane.strings.t("Open Planner")
                onClicked: Qt.openUrlExternally("https://day.nitorel.com")
            }
            WorkspaceButton {
                subtle: true
                text: "↻"
                font.pixelSize: 14
                Accessible.name: pane.strings.t("Refresh")
                ToolTip.visible: hovered
                ToolTip.text: pane.strings.t("Refresh")
                enabled: !pane.busy
                onClicked: pane.refresh()
            }
        }
        ListView {
            id: plannerList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            model: pane.loadedFrom !== "" ? pane.groups : []
            delegate: Column {
                id: group
                required property var modelData
                width: ListView.view.width
                spacing: 1
                Text {
                    text: pane.dayLabel(group.modelData)
                    textFormat: Text.PlainText
                    color: group.modelData.offset === 0 ? pane.accent : pane.muted
                    font.pixelSize: 11
                    font.bold: true
                    leftPadding: 2
                    bottomPadding: 2
                }
                Text {
                    visible: group.modelData.items.length === 0
                    text: pane.strings.t("Nothing planned")
                    textFormat: Text.PlainText
                    color: pane.muted
                    font.pixelSize: 11
                    leftPadding: 8
                }
                Repeater {
                    model: group.modelData.items
                    Rectangle {
                        id: entryRow
                        required property var modelData
                        width: group.width
                        implicitHeight: 26
                        radius: 5
                        color: entryHover.hovered ? pane.elevated : "transparent"
                        HoverHandler {
                            id: entryHover
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            spacing: 8
                            Rectangle {
                                implicitWidth: 6
                                implicitHeight: 6
                                radius: 3
                                color: entryRow.modelData.completed ? pane.muted : pane.accent
                            }
                            Text {
                                visible: !!entryRow.modelData.time
                                text: entryRow.modelData.time || ""
                                textFormat: Text.PlainText
                                color: pane.muted
                                font.pixelSize: 11
                            }
                            Text {
                                Layout.fillWidth: true
                                text: entryRow.modelData.title
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: entryRow.modelData.completed ? pane.muted : pane.foreground
                                font.pixelSize: 12
                                font.strikeout: entryRow.modelData.completed
                            }
                        }
                    }
                }
            }
        }
    }
}
