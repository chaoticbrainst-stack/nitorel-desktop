import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import Quickshell

// Nitorel Contour: local .contour and .excalidraw boards in one folder, read as context.
// The canvas stays in Contour; this page lists boards, shows their nodes and connections,
// and copies or saves the compiled Markdown and Mermaid.
PanelFrame {
    id: pane
    property bool active: false
    property var boards: []
    property string folder: memory.folder
    property string selected: ""
    property var board: null
    property string message: ""
    property bool loaded: false
    property string view: "markdown"
    property bool refreshPending: false
    property string requested: ""
    busy: lister.busy || reader.busy || exporter.busy

    Settings {
        id: memory
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-contour.ini"
        property string folder: StandardPaths.writableLocation(StandardPaths.DocumentsLocation).toString().replace(/^file:\/\//, "") + "/Contour"
    }
    Binding {
        target: pane
        property: "detail"
        value: pane.message !== "" ? pane.message
            : pane.loaded ? pane.strings.tn("%1 boards", pane.boards.length).arg(Commons.I18n.formatNumber(pane.boards.length))
            : pane.strings.t("Loading %1").arg("Contour")
    }

    function refresh() {
        if (!active)
            return;
        if (lister.busy) {
            refreshPending = true;
            return;
        }
        lister.request("list", {
            folder: folder
        });
    }
    function open(name) {
        selected = name;
        board = null;
        if (reader.busy)
            return;
        requested = name;
        reader.request("read", {
            folder: folder,
            name: name
        });
    }
    function useFolder(path) {
        const value = path.trim();
        if (value === "" || value === folder)
            return;
        memory.folder = value;
        folder = value;
        selected = "";
        board = null;
        loaded = false;
        refresh();
    }
    function copy(text, label) {
        Quickshell.clipboardText = text;
        message = strings.t("%1 copied").arg(label);
    }
    onActiveChanged: if (active)
        refresh()

    ProviderProcess {
        id: lister
        adapter: "contour.py"
        onFinished: (operation, result) => {
            if (pane.refreshPending) {
                pane.refreshPending = false;
                Qt.callLater(pane.refresh);
                return;
            }
            pane.loaded = true;
            if (!result.ok) {
                pane.boards = [];
                pane.message = pane.strings.t(result.error);
                return;
            }
            pane.message = "";
            pane.boards = result.boards;
            if (pane.selected === "" && result.boards.length && !result.boards[0].error)
                pane.open(result.boards[0].name);
        }
    }
    ProviderProcess {
        id: reader
        adapter: "contour.py"
        onFinished: (operation, result) => {
            // The user picked another board while this one was loading: read that one instead.
            if (pane.selected !== "" && pane.requested !== pane.selected) {
                Qt.callLater(pane.open, pane.selected);
                return;
            }
            if (result.ok) {
                pane.board = result;
                pane.message = "";
            } else if (!result.ok)
                pane.message = pane.strings.t(result.error);
        }
    }
    ProviderProcess {
        id: exporter
        adapter: "contour.py"
        onFinished: (operation, result) => pane.message = result.ok ? pane.strings.t("Saved as %1").arg(result.file) : pane.strings.t(result.error)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: pane.strings.t("Folder")
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 11
                font.bold: true
            }
            WorkspaceField {
                id: folderField
                Layout.fillWidth: true
                text: pane.folder
                placeholderText: pane.strings.t("Folder with .contour or .excalidraw files")
                onAccepted: pane.useFolder(text)
            }
            WorkspaceButton {
                text: pane.strings.t("Open")
                enabled: folderField.text.trim() !== "" && folderField.text.trim() !== pane.folder
                onClicked: pane.useFolder(folderField.text)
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
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            ListView {
                id: boardList
                Layout.preferredWidth: Math.min(300, pane.width * 0.34)
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                model: pane.boards
                delegate: Rectangle {
                    id: boardRow
                    required property var modelData
                    width: ListView.view.width
                    implicitHeight: 46
                    radius: 6
                    color: pane.selected === modelData.name ? Qt.alpha(pane.accent, 0.16) : rowHover.hovered ? pane.elevated : "transparent"
                    HoverHandler {
                        id: rowHover
                    }
                    TapHandler {
                        enabled: !boardRow.modelData.error
                        onTapped: pane.open(boardRow.modelData.name)
                    }
                    Column {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 2
                        Text {
                            width: parent.width
                            text: boardRow.modelData.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: boardRow.modelData.error ? pane.muted : pane.foreground
                            font.pixelSize: 12
                            font.bold: pane.selected === boardRow.modelData.name
                        }
                        Text {
                            width: parent.width
                            text: boardRow.modelData.error ? pane.strings.t(boardRow.modelData.error)
                                : pane.strings.t("%1 nodes · %2 connections").arg(Commons.I18n.formatNumber(boardRow.modelData.nodes)).arg(Commons.I18n.formatNumber(boardRow.modelData.edges)) + " · " + boardRow.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: boardRow.modelData.error ? pane.warning : pane.muted
                            font.pixelSize: 10
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    visible: pane.loaded && pane.boards.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: pane.message !== "" ? pane.message : pane.strings.t("No boards here yet. Save boards from Contour as .contour files into this folder.")
                    textFormat: Text.PlainText
                    color: pane.muted
                    font.pixelSize: 12
                }
            }
            Rectangle {
                Layout.fillHeight: true
                implicitWidth: 1
                color: pane.outline
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8
                visible: pane.board !== null
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: pane.board ? pane.board.title : ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.foreground
                        font.pixelSize: pane.headerSize + 2
                        font.bold: true
                    }
                    WorkspaceButton {
                        text: "Markdown"
                        checkable: true
                        checked: pane.view === "markdown"
                        onClicked: pane.view = "markdown"
                    }
                    WorkspaceButton {
                        text: "Mermaid"
                        checkable: true
                        checked: pane.view === "mermaid"
                        onClicked: pane.view = "mermaid"
                    }
                    WorkspaceButton {
                        text: pane.strings.t("Copy")
                        onClicked: pane.copy(pane.view === "markdown" ? pane.board.markdown : pane.board.mermaid, pane.view === "markdown" ? "Markdown" : "Mermaid")
                    }
                    WorkspaceButton {
                        primary: true
                        text: pane.strings.t("Save as Markdown")
                        enabled: !exporter.busy
                        onClicked: exporter.request("export", {
                            folder: pane.folder,
                            name: pane.selected
                        })
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: pane.board ? pane.strings.t("%1 nodes · %2 connections").arg(Commons.I18n.formatNumber(pane.board.nodes.length)).arg(Commons.I18n.formatNumber(pane.board.edges.length))
                        + (pane.board.frames.length ? " · " + pane.strings.tn("%1 frames", pane.board.frames.length).arg(Commons.I18n.formatNumber(pane.board.frames.length)) : "")
                        + (pane.board.notes.length ? " · " + pane.strings.tn("%1 notes", pane.board.notes.length).arg(Commons.I18n.formatNumber(pane.board.notes.length)) : "") : ""
                    textFormat: Text.PlainText
                    color: pane.muted
                    font.pixelSize: 11
                }
                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    TextArea {
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        text: pane.board ? (pane.view === "markdown" ? pane.board.markdown : pane.board.mermaid) : ""
                        font.family: "monospace"
                        font.pixelSize: 12
                        color: pane.foreground
                        background: Rectangle {
                            radius: 6
                            color: pane.elevated
                        }
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: pane.board === null
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: reader.busy ? pane.strings.t("Loading %1").arg("Contour") : pane.strings.t("Select a board to see its context")
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 12
            }
        }
    }
}
