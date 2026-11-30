import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons as Commons

Rectangle {
    id: frame
    property string caption: ""
    property string detail: ""
    property string panelKey: ""
    property bool expanded: false
    signal expandRequested()
    // A pane that has nothing to show until it is connected sets needsSetup and the
    // Settings page that configures it; the frame then offers a direct way there.
    property bool needsSetup: false
    property int setupPage: -1
    signal setupRequested(int page)
    property color accent: Commons.Color.accent
    property color baseBackground: Commons.Color.background
    readonly property color success: Qt.tint(foreground, Qt.alpha("#348c59", 0.7))
    readonly property color warning: Qt.tint(foreground, Qt.alpha("#a16e26", 0.7))
    readonly property color errorColor: Commons.Color.urgent
    readonly property color elevated: Qt.tint(surface, Qt.alpha(foreground, 0.09))
    property int inset: 12
    property int rowSpacing: 7
    property int headerSize: 15
    property color surface: Qt.tint(baseBackground, Qt.alpha(foreground, 0.05))
    property color foreground: Commons.Color.foreground
    property color muted: Qt.tint(baseBackground, Qt.alpha(foreground, 0.7))
    property color outline: Qt.tint(surface, Qt.alpha(foreground, 0.2))
    property bool busy: false
    // Plugin strings follow the Omarchy language live (i18n/<code>.json, English fallback).
    property Commons.Translations strings: Commons.Translations {
        directory: Qt.resolvedUrl("../i18n")
    }
    readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
    function formatDate(value, format) {
        return value.toLocaleString(locale, format);
    }
    default property alias content: contentItem.data
    implicitWidth: 160
    implicitHeight: 80
    color: surface
    border.color: Qt.tint(surface, Qt.alpha(foreground, 0.13))
    radius: Math.max(8, Commons.Style.cornerRadius)
    palette.window: frame.surface
    palette.base: elevated
    palette.alternateBase: frame.surface
    palette.text: frame.foreground
    palette.windowText: frame.foreground
    palette.button: outline
    palette.buttonText: frame.foreground
    palette.placeholderText: frame.muted
    palette.highlight: accent
    palette.highlightedText: baseBackground
    data: [
        // Shared activity line: panels keep their status text while work is in flight.
        Item {
            id: activity
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: frame.radius
            anchors.rightMargin: frame.radius
            height: 2
            clip: true
            visible: frame.busy
            Rectangle {
                id: sweep
                readonly property int period: Commons.Style.duration(900)
                // With animations turned off the line stays still instead of sweeping.
                width: period > 0 ? activity.width / 3 : activity.width
                height: 2
                radius: 1
                color: frame.accent
                opacity: period > 0 ? 1 : 0.6
                NumberAnimation on x {
                    running: frame.busy && frame.visible && sweep.period > 0
                    loops: Animation.Infinite
                    from: -sweep.width
                    to: activity.width
                    duration: Math.max(1, sweep.period)
                }
            }
        },
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: frame.inset
            spacing: frame.rowSpacing
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: frame.caption
                    color: frame.foreground
                    font.pixelSize: frame.headerSize
                    font.bold: true
                    textFormat: Text.PlainText
                }
                Text {
                    id: status
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: frame.detail
                    color: frame.muted
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    HoverHandler {
                        id: statusHover
                    }
                    ToolTip.visible: statusHover.hovered && status.truncated
                    ToolTip.text: frame.detail
                    ToolTip.delay: 400
                }
                WorkspaceButton {
                    Layout.alignment: Qt.AlignVCenter
                    visible: frame.panelKey !== ""
                    subtle: true
                    implicitHeight: 24
                    leftPadding: 8
                    rightPadding: 8
                    font.pixelSize: 11
                    text: frame.expanded ? strings.t("Home") : strings.t("Open") + (Commons.I18n.rightToLeft ? " ←" : " →")
                    onClicked: frame.expandRequested()
                }
            }
            Item {
                id: contentItem
                visible: !frame.needsSetup
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
            }
            Item {
                visible: frame.needsSetup
                Layout.fillWidth: true
                Layout.fillHeight: true
                Column {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 16, 320)
                    spacing: 10
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: frame.strings.t("%1 is not set up yet").arg(frame.caption)
                        textFormat: Text.PlainText
                        color: frame.foreground
                        font.pixelSize: 13
                        font.bold: true
                        wrapMode: Text.Wrap
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: frame.detail
                        textFormat: Text.PlainText
                        color: frame.muted
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                    WorkspaceButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: frame.setupPage >= 0
                        primary: true
                        text: frame.strings.t("Set up")
                        onClicked: frame.setupRequested(frame.setupPage)
                    }
                }
            }
        }
    ]
}
