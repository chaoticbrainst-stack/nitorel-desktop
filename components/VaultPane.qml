import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import Quickshell
import Quickshell.Io

PanelFrame {
    id: pane
    property string vaultPath: ""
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
                    pane.detail = result.error || "Vault request failed";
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
                    if (pane.configured)
                        Qt.callLater(function () {
                            pane.request("list", filter.text);
                        });
                    else
                        pane.detail = "Choose your vault";
                } else if (pane.operation === "list") {
                    pane.notes = result.items;
                    pane.detail = result.items.length + " Markdown files";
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
                    pane.detail = "Saved · " + pane.activeNote;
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
                    pane.detail = "Created: " + result.path;
                    createDialog.close();
                    Qt.callLater(function () {
                        pane.refreshList();
                    });
                }
            } catch (e) {
                pane.detail = "Vault response failed: " + e;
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
    ColumnLayout {
        anchors.fill: parent
        spacing: 5
        RowLayout {
            Layout.fillWidth: true
            WorkspaceField {
                id: filter
                Layout.fillWidth: true
                placeholderText: qsTr("Search filenames")
                onTextChanged: searchDebounce.restart()
            }
            WorkspaceButton {
                text: qsTr("Recent")
                checkable: true
                checked: pane.recentOnly
                onToggled: {
                    pane.recentOnly = checked;
                    if (checked)
                        pane.pinnedOnly = false;
                }
            }
            WorkspaceButton {
                text: qsTr("Pinned")
                checkable: true
                checked: pane.pinnedOnly
                onToggled: {
                    pane.pinnedOnly = checked;
                    if (checked)
                        pane.recentOnly = false;
                }
            }
            WorkspaceButton {
                text: "Refresh"
                enabled: pane.configured && !pane.busy
                onClicked: pane.refreshList()
            }
        }
        WorkspaceSelect {
            visible: !pane.recentOnly && !pane.pinnedOnly && pane.notes.length > 0
            Layout.fillWidth: true
            model: ["", ...Array.from(new Set(pane.notes.filter(path => path.includes("/")).map(path => path.slice(0, path.lastIndexOf("/"))))).sort()]
            displayText: currentText || qsTr("All folders")
            onActivated: pane.navigationFolder = currentText
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            ScrollBar.vertical: ScrollBar {}
            model: pane.recentOnly || pane.pinnedOnly ? (pane.recentOnly ? pane.recent : pane.pins).filter(path => path.toLowerCase().includes(filter.text.trim().toLowerCase())) : pane.notes.filter(path => !pane.navigationFolder || path.startsWith(pane.navigationFolder + "/"))
            delegate: ItemDelegate {
                required property string modelData
                width: ListView.view.width
                contentItem: Text {
                    text: modelData
                    color: pane.foreground
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                enabled: !pane.busy && !pane.dirty
                onClicked: pane.openNote(modelData)
            }
        }
        ScrollView {
            Layout.fillWidth: true
            visible: pane.showingPreview
            Layout.preferredHeight: pane.expanded ? 280 : 100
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
            visible: !pane.showingPreview
            Layout.fillWidth: true
            Layout.preferredHeight: pane.expanded ? 280 : 100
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
                placeholderText: "Select a note"
            }
        }
        Label {
            visible: pane.changedExternally
            text: qsTr("The file changed on disk. Refresh after saving or discarding your draft.")
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: pane.accent
        }
        RowLayout {
            WorkspaceButton {
                text: pane.showingPreview ? qsTr("Edit") : qsTr("Preview")
                enabled: !!pane.noteRevision
                onClicked: pane.showingPreview = !pane.showingPreview
            }
            WorkspaceButton {
                text: qsTr("Open in Obsidian")
                enabled: !!pane.noteRevision
                onClicked: Qt.openUrlExternally("obsidian://open?path=" + encodeURIComponent(pane.vaultPath + "/" + pane.activeNote))
            }
            WorkspaceButton {
                text: pane.pins.includes(pane.activeNote) ? qsTr("Unpin") : qsTr("Pin")
                enabled: !!pane.noteRevision && !pane.busy
                onClicked: pane.togglePin()
            }
            WorkspaceButton {
                text: "Save note"
                enabled: pane.dirty && !!pane.noteRevision && !pane.busy
                onClicked: pane.saveNote()
            }
            WorkspaceButton {
                text: "Discard edits"
                visible: pane.dirty
                enabled: !pane.busy
                onClicked: discardDialog.open()
            }
        }
        Dialog {
            id: discardDialog
            title: "Discard unsaved note changes?"
            modal: true
            standardButtons: Dialog.Yes | Dialog.No
            onAccepted: preview.text = pane.savedText
        }
        WorkspaceButton {
            text: qsTr("New note")
            enabled: !pane.busy && pane.configured && !pane.dirty
            onClicked: createDialog.open()
        }
    }
    Dialog {
        id: createDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        width: 440
        title: qsTr("New Markdown note")
        ColumnLayout {
            width: parent.width
            WorkspaceField {
                id: newPath
                Layout.fillWidth: true
                placeholderText: qsTr("Path relative to vault (file.md)")
            }
            WorkspaceEditor {
                id: capture
                Layout.fillWidth: true
                Layout.preferredHeight: 155
                wrapMode: TextEdit.Wrap
                placeholderText: qsTr("Note content")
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
                    text: qsTr("Create note")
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
                    text: qsTr("Close")
                    enabled: !pane.busy
                    onClicked: createDialog.close()
                }
            }
        }
    }
}
