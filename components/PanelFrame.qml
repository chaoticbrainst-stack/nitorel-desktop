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
    default property alias content: contentItem.data
    implicitWidth: 160
    implicitHeight: 80
    color: surface
    border.color: outline
    radius: Commons.Style.cornerRadius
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
    data: [ColumnLayout {
        anchors.fill: parent
        anchors.margins: frame.inset
        spacing: frame.rowSpacing
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: frame.caption; color: frame.foreground; font.pixelSize: frame.headerSize; font.bold: true; textFormat: Text.PlainText }
            WorkspaceButton {
                visible: frame.panelKey !== ""
                text: frame.expanded ? qsTr("Restore") : qsTr("Expand")
                onClicked: frame.expandRequested()
            }
        }
        Text { visible: text.length > 0; text: frame.busy ? "Loading…" : frame.detail; color: frame.muted; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
        Item { id: contentItem; Layout.fillWidth: true; Layout.fillHeight: true; clip: true }
    }]
}
