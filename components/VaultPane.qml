import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string vaultPath: ""
    property bool settingsLoaded: false
    needsSetup: settingsLoaded && !configured
    setupPage: 3
    property bool pinnedOnly: false
    property var pins: pinsForVault()
    property string sentCreatePath: ""
    function focusSearch() {
        filter.forceActiveFocus();
    }
    function pinsForVault() {
        try {
            return JSON.parse(vaultSettings.pins)[vaultPath] || [];
        } catch (error) {
            return [];
        }
    }
    function togglePin() {
        const allPins = JSON.parse(vaultSettings.pins);
        allPins[vaultPath] = pins.includes(activeNote) ? pins.filter(path => path !== activeNote) : pins.concat(activeNote);
        vaultSettings.pins = JSON.stringify(allPins);
    }
    Settings {
        id: vaultSettings
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-layout.ini"
        category: "Vault"
        property string pins: "{}"
        property string recent: "{}"
    }
    Timer {
        id: searchDebounce
        interval: 200
        onTriggered: pane.refreshList()
    }
    property string dailyFolder: ""
    property string dailyFormat: "yyyy-MM-dd"
    property bool showingPreview: false
    property bool changedExternally: false
    property string pendingConfiguration: ""
    property string requestValue: ""
    readonly property var recent: JSON.parse(vaultSettings.recent)[vaultPath] || []
    property bool recentOnly: false
    property string navigationFolder: ""

    function markdown(value) {
        return value.replace(/</g, "&lt;").replace(/!\[/g, "[").replace(/\[\[([^\]]+)\]\]/g, (_, link) => {
            const segments = link.split("|");
            return "[" + (segments[1] || segments[0]).replace(/[\[\]]/g, "") + "](nitorel-note:" + encodeURIComponent(segments[0]) + ")";
        });
    }
    function openNote(path) {
        if (busy || dirty || !path)
            return;
        noteRevision = "";
        savedText = "";
        activeNote = path;
        preview.clear();
        changedExternally = false;
        request("read", path);
    }
    function configure(path, folder, format) {
        if (busy || dirty)
            return;
        pendingConfiguration = path.trim();
        request("configure", JSON.stringify({
            folder: folder,
            format: format
        }));
    }
    property bool configured: false
    property bool initialized: false
    function restore() {
        if (!initialized && !busy) {
            initialized = true;
            request("settings", "");
        } else if (initialized)
            refreshList();
    }
    property bool refreshPending: false
    function refreshList() {
        if (!configured)
            return;
        if (busy) {
            refreshPending = true;
            return;
        }
        refreshPending = false;
        request("list", filter.text);
    }
    onBusyChanged: if (!busy && refreshPending)
        Qt.callLater(function () {
            pane.refreshList();
        })
    property var notes: []
    property string activeNote: ""
    property string noteRevision: ""
    property string savedText: ""
    property bool dirty: preview.text !== savedText
    property string sentNoteText: ""
    function saveNote() {
        if (!configured || busy || !noteRevision || !dirty)
            return;
        sentNoteText = preview.text;
        request("edit", JSON.stringify({
            path: activeNote,
            revision: noteRevision,
            content: sentNoteText
        }));
    }
    property string operation: ""
    property string submittedText: ""
    property string adapterPath: Qt.resolvedUrl("../providers/vault.py").toString().replace(/^file:\/\//, "")
    function request(op, value) {
        if (busy || (op !== "settings" && op !== "configure" && !vaultPath.trim()))
            return;
        operation = op;
        busy = true;
        detail = "";
        requestValue = value || "";
        worker.stdinEnabled = requestValue !== "";
        worker.command = ["python3", decodeURIComponent(adapterPath), op === "configure" ? pendingConfiguration : vaultPath, op].concat(requestValue !== "" ? ["--stdin"] : []);
        worker.running = true;
    }
    Process {
        id: worker
        stdout: StdioCollector {
            id: output
        }
        onStarted: if (stdinEnabled) {
            write(pane.requestValue);
            stdinEnabled = false;
            pane.requestValue = "";
        }
        onExited: function (code, exitStatus) {
            pane.busy = false;
            try {
                let result = JSON.parse(output.text);
                if (!result.ok || code !== 0) {
                    if (pane.operation === "settings")
                        pane.settingsLoaded = true;
                    pane.detail = pane.strings.t(result.error || "Vault request failed");
                    return;
                }
                if (pane.operation === "settings" || pane.operation === "configure") {
                    pane.vaultPath = result.vault;
                    pane.dailyFolder = result.dailyFolder;
                    pane.dailyFormat = result.dailyFormat;
                    pane.navigationFolder = "";
                    pane.activeNote = "";
                    pane.noteRevision = "";
                    pane.savedText = "";
                    preview.clear();
                    pane.notes = [];
                    pane.configured = !!result.vault;
                    pane.settingsLoaded = true;
                    if (pane.configured)
                        Qt.callLater(function () {
                            pane.request("list", filter.text);
                        });
                    else
                        pane.detail = pane.strings.t("Choose your vault");
                } else if (pane.operation === "list") {
                    pane.notes = result.items;
                    pane.detail = pane.strings.tn("%1 Markdown files", result.items.length).arg(result.items.length);
                } else if (pane.operation === "read") {
                    pane.noteRevision = result.revision;
                    pane.savedText = result.content;
                    preview.text = result.content;
                    pane.detail = pane.activeNote;
                    pane.changedExternally = false;
                    const allRecent = JSON.parse(vaultSettings.recent);
                    allRecent[pane.vaultPath] = [pane.activeNote].concat(pane.recent.filter(path => path !== pane.activeNote)).slice(0, 24);
                    vaultSettings.recent = JSON.stringify(allRecent);
                } else if (pane.operation === "edit") {
                    pane.noteRevision = result.revision;
                    pane.savedText = pane.sentNoteText;
                    pane.detail = pane.strings.t("Saved · %1").arg(pane.activeNote);
                } else if (pane.operation === "resolve") {
                    Qt.callLater(() => pane.openNote(result.path));
                } else if (pane.operation === "create") {
                    pane.activeNote = result.path;
                    pane.noteRevision = result.revision;
                    pane.savedText = pane.submittedText;
                    preview.text = pane.submittedText;
                    if (capture.text === pane.submittedText)
                        capture.clear();
                    if (newPath.text === pane.sentCreatePath)
                        newPath.clear();
                    pane.detail = pane.strings.t("Created · %1").arg(result.path);
                    createDialog.close();
                    Qt.callLater(function () {
                        pane.refreshList();
                    });
                }
            } catch (e) {
                pane.detail = pane.strings.t("Invalid vault response");
            }
        }
    }
    FileView {
        path: pane.configured && pane.activeNote ? pane.vaultPath + "/" + pane.activeNote : ""
        watchChanges: pane.visible && !!pane.activeNote
        printErrors: false
        onFileChanged: {
            reload();
            if (pane.busy)
                return;
            if (pane.dirty)
                pane.changedExternally = true;
            else
                pane.request("read", pane.activeNote);
        }
    }
    function noteName(path) {
        return path.slice(path.lastIndexOf("/") + 1).replace(/\.md$/i, "");
    }
    function noteFolder(path) {
        return path.includes("/") ? path.slice(0, path.lastIndexOf("/")) : "";
    }
    readonly property bool noteOpen: noteRevision !== ""
    ColumnLayout {
        id: vaultColumn
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            WorkspaceField {
                id: filter
                Layout.fillWidth: true
                placeholderText: strings.t("Search notes  ·  Ctrl+Shift+F")
                onTextChanged: searchDebounce.restart()
            }
            Rectangle {
                implicitWidth: sourceRow.implicitWidth + 4
                implicitHeight: 30
                radius: 7
                color: Qt.alpha(pane.outline, 0.35)
                Row {
                    id: sourceRow
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: [["all", strings.t("All")], ["recent", strings.t("Recent")], ["pinned", strings.t("Pinned")]]
                        WorkspaceButton {
                            required property var modelData
                            readonly property bool current: modelData[0] === "recent" ? pane.recentOnly : modelData[0] === "pinned" ? pane.pinnedOnly : !pane.recentOnly && !pane.pinnedOnly
                            implicitHeight: 26
                            leftPadding: 9
                            rightPadding: 9
                            font.pixelSize: 11
                            primary: current
                            subtle: !current
                            text: modelData[1]
                            onClicked: {
                                pane.recentOnly = modelData[0] === "recent";
                                pane.pinnedOnly = modelData[0] === "pinned";
                            }
                        }
                    }
                }
            }
            WorkspaceButton {
                primary: true
                text: "+"
                font.pixelSize: 15
                Accessible.name: strings.t("New note")
                ToolTip.visible: hovered
                ToolTip.text: strings.t("New note")
                enabled: !pane.busy && pane.configured && !pane.dirty
                onClicked: createDialog.open()
            }
            WorkspaceButton {
                subtle: true
                text: "↻"
                font.pixelSize: 14
                Accessible.name: strings.t("Refresh notes")
                ToolTip.visible: hovered
                ToolTip.text: strings.t("Refresh")
                enabled: pane.configured && !pane.busy
                onClicked: pane.refreshList()
            }
        }
        WorkspaceSelect {
            visible: !pane.recentOnly && !pane.pinnedOnly && pane.notes.length > 0
            Layout.fillWidth: true
            model: ["", ...Array.from(new Set(pane.notes.filter(path => path.includes("/")).map(path => path.slice(0, path.lastIndexOf("/"))))).sort()]
            displayText: currentText || strings.t("All folders")
            onActivated: pane.navigationFolder = currentText
        }
        ListView {
            id: noteList
            Layout.fillWidth: true
            Layout.fillHeight: !pane.noteOpen
            Layout.preferredHeight: pane.noteOpen ? Math.max(96, vaultColumn.height * (pane.expanded ? 0.3 : 0.34)) : -1
            clip: true
            spacing: 1
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            model: pane.recentOnly || pane.pinnedOnly ? (pane.recentOnly ? pane.recent : pane.pins).filter(path => path.toLowerCase().includes(filter.text.trim().toLowerCase())) : pane.notes.filter(path => !pane.navigationFolder || path.startsWith(pane.navigationFolder + "/"))
            delegate: ItemDelegate {
                id: noteRow
                required property string modelData
                readonly property bool current: modelData === pane.activeNote
                width: ListView.view.width
                implicitHeight: 28
                leftPadding: 8
                rightPadding: 8
                hoverEnabled: true
                enabled: !pane.busy && !pane.dirty
                background: Rectangle {
                    radius: 6
                    color: noteRow.current ? Qt.alpha(pane.accent, 0.16) : noteRow.hovered ? pane.elevated : "transparent"
                }
                contentItem: RowLayout {
                    spacing: 8
                    Text {
                        text: pane.noteName(noteRow.modelData)
                        color: noteRow.current ? pane.accent : pane.foreground
                        font.pixelSize: 12
                        font.bold: noteRow.current
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.preferredWidth: implicitWidth
                    }
                    Text {
                        textFormat: Text.PlainText
                        visible: pane.pins.includes(noteRow.modelData)
                        text: "•"
                        color: pane.accent
                        font.pixelSize: 12
                    }
                    Text {
                        text: pane.noteFolder(noteRow.modelData)
                        color: pane.muted
                        font.pixelSize: 10
                        textFormat: Text.PlainText
                        elide: Text.ElideLeft
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: implicitWidth
                        Layout.maximumWidth: noteRow.availableWidth * 0.4
                    }
                }
                onClicked: pane.openNote(modelData)
            }
            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                width: parent.width - 16
                visible: noteList.count === 0 && pane.configured
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: pane.pinnedOnly ? strings.t("Pin notes to keep them here") : pane.recentOnly ? strings.t("Notes you open appear here") : strings.t("No notes found")
                color: pane.muted
                font.pixelSize: 12
            }
        }
        RowLayout {
            visible: pane.noteOpen
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: pane.noteName(pane.activeNote)
                color: pane.foreground
                font.pixelSize: 13
                font.bold: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            Rectangle {
                visible: pane.dirty
                implicitWidth: 7
                implicitHeight: 7
                radius: 3.5
                color: pane.warning
            }
            WorkspaceButton {
                subtle: true
                font.pixelSize: 11
                text: pane.showingPreview ? strings.t("Edit") : strings.t("Preview")
                onClicked: pane.showingPreview = !pane.showingPreview
            }
            WorkspaceButton {
                subtle: true
                font.pixelSize: 11
                text: pane.pins.includes(pane.activeNote) ? strings.t("Unpin") : strings.t("Pin")
                enabled: !pane.busy
                onClicked: pane.togglePin()
            }
            WorkspaceButton {
                subtle: true
                font.pixelSize: 11
                text: strings.t("Obsidian")
                Accessible.name: strings.t("Open in Obsidian")
                onClicked: Qt.openUrlExternally("obsidian://open?path=" + encodeURIComponent(pane.vaultPath + "/" + pane.activeNote))
            }
            WorkspaceButton {
                subtle: true
                danger: true
                font.pixelSize: 11
                text: strings.t("Discard")
                visible: pane.dirty
                enabled: !pane.busy
                onClicked: discardDialog.open()
            }
            WorkspaceButton {
                primary: true
                font.pixelSize: 11
                text: strings.t("Save")
                enabled: pane.dirty && !pane.busy
                onClicked: pane.saveNote()
            }
        }
        Label {
            textFormat: Text.PlainText
            visible: pane.changedExternally
            text: strings.t("The file changed on disk. Refresh after saving or discarding your draft.")
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: pane.warning
            font.pixelSize: 11
        }
        ScrollView {
            Layout.fillWidth: true
            visible: pane.noteOpen && pane.showingPreview
            Layout.fillHeight: true
            WorkspaceEditor {
                text: pane.markdown(preview.text)
                textFormat: TextEdit.MarkdownText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: pane.foreground
                onLinkActivated: link => {
                    if (link.startsWith("nitorel-note:") && !pane.dirty)
                        pane.request("resolve", JSON.stringify({
                            source: pane.activeNote,
                            target: decodeURIComponent(link.slice(13))
                        }));
                }
            }
        }
        ScrollView {
            visible: pane.noteOpen && !pane.showingPreview
            Layout.fillWidth: true
            Layout.fillHeight: true
            WorkspaceEditor {
                id: preview
                readOnly: !pane.noteRevision || pane.busy
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
                        pane.saveNote();
                        event.accepted = true;
                    }
                }
                wrapMode: TextEdit.Wrap
                color: pane.foreground
                textFormat: TextEdit.PlainText
                placeholderText: strings.t("Empty note")
            }
        }
        Dialog {
            id: discardDialog
            parent: Overlay.overlay
            anchors.centerIn: parent
            title: strings.t("Discard unsaved note changes?")
            modal: true
            standardButtons: Dialog.Yes | Dialog.No
            onAccepted: preview.text = pane.savedText
        }
    }
    Dialog {
        id: createDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        width: 440
        title: strings.t("New Markdown note")
        ColumnLayout {
            width: parent.width
            WorkspaceField {
                id: newPath
                Layout.fillWidth: true
                placeholderText: strings.t("Path relative to vault (file.md)")
            }
            WorkspaceEditor {
                id: capture
                Layout.fillWidth: true
                Layout.preferredHeight: 155
                wrapMode: TextEdit.Wrap
                placeholderText: strings.t("Note content")
            }
            Label {
                visible: pane.detail !== ""
                text: pane.detail
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            RowLayout {
                WorkspaceButton {
                    primary: true
                    text: strings.t("Create note")
                    enabled: !pane.busy && pane.configured && !pane.dirty && newPath.text.trim().length > 0
                    onClicked: {
                        pane.submittedText = capture.text;
                        pane.sentCreatePath = newPath.text;
                        pane.request("create", JSON.stringify({
                            path: newPath.text.trim(),
                            content: pane.submittedText
                        }));
                    }
                }
                WorkspaceButton {
                    text: strings.t("Close")
                    enabled: !pane.busy
                    onClicked: createDialog.close()
                }
            }
        }
    }
}
