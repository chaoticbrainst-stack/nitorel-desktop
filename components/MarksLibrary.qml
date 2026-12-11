import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

// The Nitorelmarks page: the bookmark library with views, the collection tree and tags on the left,
// the list in the middle and the selected bookmark on the right. Library views and content edits
// turn on when the connected server advertises them (capabilities marksLibrary / marksEdit).
PanelFrame {
    id: pane
    required property var account
    property bool active: false
    property string view: memory.view
    property string collection: ""
    property string tag: ""
    property var items: []
    property int count: 0
    property var collections: []
    property var tags: []
    property bool loaded: false
    property string loadedKey: ""
    property bool readQueued: false
    property bool appending: false
    property string message: ""
    property string selectedId: ""
    property string saveKey: ""
    property string saveFingerprint: ""
    property string pendingUrl: ""
    property alias linkDraft: urlInput.text
    readonly property bool canRead: account.connected && account.capabilities.marksRead === true
    readonly property bool canWrite: account.connected && account.capabilities.marksWrite === true
    readonly property bool library: account.connected && account.capabilities.marksLibrary === true
    readonly property bool canEdit: canWrite && account.capabilities.marksEdit === true
    readonly property string query: search.text.trim()
    readonly property string listKey: JSON.stringify([view, collection, tag, query.toLocaleLowerCase()])
    readonly property var selected: items.find(item => item.id === selectedId) || null
    readonly property var views: [["inbox", strings.t("Inbox")], ["read_later", strings.t("Read later")], ["favorites", strings.t("Favorites")]]
        .concat(library ? [["read", strings.t("Read")], ["archive", strings.t("Archive")]] : []).concat([["all", strings.t("All")]])
    readonly property var collectionRows: {
        // Depth-first tree from parentId; a missing parent or a cycle puts a collection at the top level.
        const ids = new Set(collections.map(c => c.id));
        const children = {};
        for (const c of collections) {
            const parent = c.parentId && ids.has(c.parentId) && c.parentId !== c.id ? c.parentId : "";
            (children[parent] = children[parent] || []).push(c);
        }
        const rows = [], seen = new Set();
        const walk = (parent, depth) => {
            for (const c of (children[parent] || []).slice().sort((a, b) => a.name.localeCompare(b.name, Qt.locale().name))) {
                if (seen.has(c.id) || depth > 6)
                    continue;
                seen.add(c.id);
                rows.push({
                    id: c.id,
                    name: c.name,
                    depth: depth
                });
                walk(c.id, depth + 1);
            }
        };
        walk("", 0);
        for (const c of collections)
            if (!seen.has(c.id))
                rows.push({
                    id: c.id,
                    name: c.name,
                    depth: 0
                });
        return rows;
    }
    readonly property bool dirty: selected !== null && editor.loadedId === selected.id && (titleField.text.trim() !== (selected.title || "") || noteArea.text !== (selected.note || "") || JSON.stringify(parseTags(tagsField.text)) !== JSON.stringify(selected.tags || []) || collectionPicker.currentValue !== (selected.collectionId || ""))
    needsSetup: !account.busy && !reader.busy && !canRead
    setupPage: 2
    busy: reader.busy || writer.busy

    Settings {
        id: memory
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-marks.ini"
        category: "Library"
        property string view: "inbox"
    }
    Binding {
        target: pane
        property: "detail"
        value: pane.message !== "" ? pane.message
            : !pane.canRead ? (pane.account.connected ? pane.strings.t("Authorize Nitorel Marks in Settings") : pane.strings.t("Connect Nitorel in Settings"))
            : pane.loaded ? pane.strings.tn("%1 bookmarks", pane.count).arg(Commons.I18n.formatNumber(pane.count))
            : pane.strings.t("Loading %1").arg("Marks")
    }

    function parseTags(text) {
        const out = [];
        for (const part of text.split(",")) {
            const tag = part.trim().replace(/^#+/, "").trim();
            if (tag && !out.some(existing => existing.toLocaleLowerCase() === tag.toLocaleLowerCase()))
                out.push(tag);
        }
        return out;
    }
    function focusSearch() {
        search.forceActiveFocus();
    }
    function focusAdd() {
        urlInput.forceActiveFocus();
    }
    function refresh(more) {
        if (!active || !canRead)
            return;
        appending = more === true;
        readQueued = !reader.request("marks-list", {
            view: view,
            collection: collection,
            tag: tag,
            query: query,
            offset: appending ? items.length : 0
        });
    }
    function guard() {
        if (!dirty)
            return true;
        message = strings.t("Save or discard your changes first");
        return false;
    }
    function choose(nextView, nextCollection, nextTag) {
        if (!guard())
            return;
        view = nextView;
        memory.view = nextView;
        collection = nextCollection;
        tag = nextTag;
        message = "";
    }
    function select(mark) {
        if (mark.id === selectedId || !guard())
            return;
        selectedId = mark.id;
        editor.load();
    }
    function safeUrl(value) {
        return typeof value === "string" && /^https?:\/\/[^\s]+$/i.test(value) ? value : "";
    }
    function addUrl() {
        let url = urlInput.text.trim();
        if (url && !/^[a-z][a-z0-9+.-]*:/i.test(url))
            url = "https://" + url;
        if (!canWrite || writer.busy || !safeUrl(url))
            return;
        if (!saveKey || url !== saveFingerprint) {
            saveKey = Qt.md5(Date.now() + ":" + Math.random());
            saveFingerprint = url;
        }
        pendingUrl = url;
        message = "";
        writer.send("marks-save", {
            url: url,
            operationId: saveKey
        });
    }
    function change(mark, changes) {
        if (!canWrite || writer.busy)
            return;
        writer.send("marks-update", Object.assign({
            id: mark.id,
            operationId: Qt.md5(Date.now() + ":" + Math.random() + mark.id)
        }, changes));
    }
    function saveEdits() {
        if (!canEdit || !dirty || writer.busy)
            return;
        const s = selected, changes = {};
        if (titleField.text.trim() !== (s.title || ""))
            changes.title = titleField.text.trim();
        if (noteArea.text !== (s.note || ""))
            changes.note = noteArea.text;
        const tagList = parseTags(tagsField.text);
        if (JSON.stringify(tagList) !== JSON.stringify(s.tags || []))
            changes.tags = tagList;
        if (collectionPicker.currentValue !== (s.collectionId || ""))
            changes.collection = collectionPicker.currentValue;
        change(s, changes);
    }
    function stillListed(mark) {
        if (view === "archive")
            return mark.archived === true;
        if (mark.archived === true)
            return false;
        if (view === "inbox")
            return mark.inbox === true;
        if (view === "read_later")
            return mark.readLater === true && mark.read !== true;
        if (view === "favorites")
            return mark.favorite === true;
        if (view === "read")
            return mark.read === true;
        return true;
    }
    function collectionName(id) {
        const c = collections.find(item => item.id === id);
        return c ? c.name : "";
    }

    onActiveChanged: if (active)
        refresh()
    onListKeyChanged: {
        loaded = false;
        searchDebounce.restart();
    }
    Timer {
        id: searchDebounce
        interval: 250
        onTriggered: pane.refresh()
    }
    Timer {
        id: notice
        interval: 3000
        onTriggered: pane.message = ""
    }
    Connections {
        target: pane.account
        function onAccountChanged() {
            pane.refresh();
        }
    }
    ProviderProcess {
        id: reader
        adapter: "nitorel_mcp.py"
        onFinished: (operation, result) => {
            if (!result.ok) {
                pane.message = pane.strings.t(result.error);
            } else {
                const d = result.data;
                const key = JSON.stringify([d.view, d.collection, d.tag, d.query.toLocaleLowerCase()]);
                if (key === pane.listKey) {
                    pane.items = d.offset > 0 ? pane.items.concat(d.items.filter(item => !pane.items.some(old => old.id === item.id))) : d.items;
                    pane.count = d.count;
                    pane.loaded = true;
                    pane.loadedKey = key;
                    if (!pane.items.some(item => item.id === pane.selectedId) && !pane.dirty) {
                        pane.selectedId = "";
                        if (pane.items.length)
                            pane.select(pane.items[0]);
                        else
                            editor.load();
                    }
                } else
                    pane.readQueued = true;
                pane.collections = d.collections;
                pane.tags = d.tags;
                if (pane.message !== "" && !notice.running)
                    pane.message = "";
            }
            if (pane.readQueued)
                Qt.callLater(pane.refresh);
        }
    }
    ProviderProcess {
        id: writer
        adapter: "nitorel_mcp.py"
        property string lastInput: ""
        function send(op, data) {
            lastInput = JSON.stringify(data);
            return request(op, data);
        }
        onFinished: (operation, result) => {
            if (!result.ok) {
                pane.message = pane.strings.t(result.error);
                return;
            }
            if (operation === "marks-save") {
                if (urlInput.text.trim() !== "" && pane.pendingUrl.endsWith(urlInput.text.trim().replace(/^https?:\/\//i, "")))
                    urlInput.clear();
                pane.saveKey = "";
                pane.message = result.data.existing ? pane.strings.t("Already in Marks · moved to the inbox") : pane.strings.t("Added to the Marks inbox");
            } else {
                const r = JSON.parse(writer.lastInput);
                const apply = item => item.id !== r.id ? item : Object.assign({}, item, {
                        inbox: r.inbox !== undefined ? r.inbox : item.inbox,
                        read: r.read !== undefined ? r.read : item.read,
                        readLater: r.read_later !== undefined ? r.read_later : item.readLater,
                        favorite: r.favorite !== undefined ? r.favorite : item.favorite,
                        archived: r.archived !== undefined ? r.archived : item.archived,
                        title: r.title !== undefined ? r.title : item.title,
                        note: r.note !== undefined ? r.note : item.note,
                        tags: r.tags !== undefined ? r.tags : item.tags,
                        collectionId: r.collection !== undefined ? (r.collection || null) : item.collectionId
                    });
                const updated = pane.items.map(apply);
                const kept = updated.filter(item => item.id !== r.id || pane.stillListed(item));
                pane.count = Math.max(0, pane.count - (updated.length - kept.length));
                pane.items = kept;
                // A bookmark that leaves the current list hands the selection to its neighbour.
                const left = kept.length !== updated.length && pane.selectedId === r.id;
                if (left)
                    pane.selectedId = kept.length ? kept[Math.min(updated.findIndex(item => item.id === r.id), kept.length - 1)].id : "";
                // Reload the editor only after a content save or a new selection, so a flag change keeps unsaved edits.
                if (left || r.title !== undefined || r.note !== undefined || r.tags !== undefined || r.collection !== undefined)
                    editor.load();
                pane.message = pane.strings.t("Saved to Marks");
            }
            notice.restart();
            pane.refresh();
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 12

        // Views, collections and tags.
        ScrollView {
            Layout.preferredWidth: 210
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                width: parent.width
                spacing: 2
                Repeater {
                    model: pane.views
                    WorkspaceButton {
                        required property var modelData
                        Layout.fillWidth: true
                        subtle: true
                        checkable: true
                        checked: pane.view === modelData[0] && pane.collection === "" && pane.tag === ""
                        text: modelData[1]
                        contentItem: Text {
                            text: parent.text
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignLeft
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            color: parent.checked ? pane.accent : pane.foreground
                            font.pixelSize: 12
                            font.bold: parent.checked
                        }
                        onClicked: pane.choose(modelData[0], "", "")
                    }
                }
                Text {
                    visible: pane.collectionRows.length > 0
                    Layout.topMargin: 12
                    leftPadding: 10
                    text: pane.strings.t("Collections")
                    textFormat: Text.PlainText
                    color: pane.muted
                    font.pixelSize: 11
                    font.bold: true
                }
                Repeater {
                    model: pane.collectionRows
                    WorkspaceButton {
                        required property var modelData
                        Layout.fillWidth: true
                        subtle: true
                        checkable: true
                        checked: pane.collection === modelData.id
                        text: modelData.name
                        leftPadding: 10 + modelData.depth * 12
                        contentItem: Text {
                            text: parent.text
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignLeft
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            color: parent.checked ? pane.accent : pane.foreground
                            font.pixelSize: 12
                            font.bold: parent.checked
                        }
                        onClicked: pane.choose("all", modelData.id, "")
                    }
                }
                Text {
                    visible: pane.tags.length > 0
                    Layout.topMargin: 12
                    leftPadding: 10
                    text: pane.strings.t("Tags")
                    textFormat: Text.PlainText
                    color: pane.muted
                    font.pixelSize: 11
                    font.bold: true
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    spacing: 4
                    Repeater {
                        model: pane.tags
                        WorkspaceButton {
                            required property var modelData
                            implicitHeight: 24
                            leftPadding: 7
                            rightPadding: 7
                            font.pixelSize: 11
                            checkable: true
                            checked: pane.tag === modelData.tag
                            subtle: !checked
                            text: "#" + modelData.tag + "  " + Commons.I18n.formatNumber(modelData.count)
                            onClicked: pane.choose("all", "", checked ? modelData.tag : "")
                        }
                    }
                }
            }
        }
        Rectangle {
            Layout.fillHeight: true
            implicitWidth: 1
            color: pane.outline
        }

        // The list.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 3
            Layout.fillHeight: true
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                WorkspaceField {
                    id: search
                    Layout.fillWidth: true
                    placeholderText: pane.strings.t("Search bookmarks")
                }
                WorkspaceButton {
                    subtle: true
                    text: "↻"
                    font.pixelSize: 14
                    Accessible.name: pane.strings.t("Refresh")
                    ToolTip.visible: hovered
                    ToolTip.text: pane.strings.t("Refresh")
                    enabled: !reader.busy
                    onClicked: pane.refresh()
                }
            }
            Text {
                visible: pane.collection !== "" || pane.tag !== ""
                text: pane.collection !== "" ? pane.collectionName(pane.collection) : "#" + pane.tag
                textFormat: Text.PlainText
                color: pane.accent
                font.pixelSize: 12
                font.bold: true
            }
            ListView {
                id: markList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                model: pane.items
                footer: Item {
                    width: markList.width
                    height: more.visible ? 40 : 0
                    WorkspaceButton {
                        id: more
                        anchors.centerIn: parent
                        visible: pane.library && pane.loaded && pane.items.length < pane.count
                        subtle: true
                        enabled: !reader.busy
                        text: pane.strings.t("Load more (%1 left)").arg(Commons.I18n.formatNumber(pane.count - pane.items.length))
                        onClicked: pane.refresh(true)
                    }
                }
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool current: pane.selectedId === modelData.id
                    width: ListView.view.width
                    implicitHeight: rowColumn.implicitHeight + 14
                    radius: 6
                    color: current ? Qt.alpha(pane.accent, 0.14) : rowHover.hovered ? pane.elevated : "transparent"
                    HoverHandler {
                        id: rowHover
                    }
                    TapHandler {
                        onTapped: pane.select(row.modelData)
                    }
                    ColumnLayout {
                        id: rowColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.title || row.modelData.url
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: row.modelData.read ? pane.muted : pane.foreground
                            font.pixelSize: 13
                            font.bold: row.current
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [row.modelData.favorite ? "★" : "", row.modelData.domain || "", pane.collectionName(row.modelData.collectionId), (row.modelData.tags || []).slice(0, 4).map(t => "#" + t).join(" ")].filter(part => part).join("  ·  ")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: pane.muted
                            font.pixelSize: 11
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    visible: pane.loaded && markList.count === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: pane.query ? pane.strings.t("No bookmarks match “%1”").arg(pane.query) : pane.view === "inbox" && pane.collection === "" && pane.tag === "" ? pane.strings.t("✓  Inbox is clear") : pane.strings.t("No bookmarks here")
                    color: pane.muted
                    font.pixelSize: 12
                }
            }
            RowLayout {
                visible: pane.canWrite
                Layout.fillWidth: true
                spacing: 4
                WorkspaceField {
                    id: urlInput
                    Layout.fillWidth: true
                    placeholderText: pane.strings.t("Paste a link to add to the inbox")
                    inputMethodHints: Qt.ImhUrlCharactersOnly
                    onAccepted: pane.addUrl()
                }
                WorkspaceButton {
                    primary: true
                    text: pane.strings.t("Add")
                    enabled: urlInput.text.trim().length > 0 && !writer.busy
                    onClicked: pane.addUrl()
                }
            }
        }
        Rectangle {
            Layout.fillHeight: true
            implicitWidth: 1
            color: pane.outline
        }

        // The selected bookmark.
        ColumnLayout {
            id: editor
            property string loadedId: ""
            function load() {
                const s = pane.selected;
                loadedId = s ? s.id : "";
                titleField.text = s ? s.title || "" : "";
                noteArea.text = s ? s.note || "" : "";
                tagsField.text = s ? (s.tags || []).join(", ") : "";
                collectionPicker.currentIndex = s ? Math.max(0, collectionPicker.model.findIndex(item => item.id === (s.collectionId || ""))) : 0;
            }
            Layout.fillWidth: true
            Layout.preferredWidth: 4
            Layout.fillHeight: true
            spacing: 8
            visible: pane.selected !== null
            WorkspaceField {
                id: titleField
                Layout.fillWidth: true
                readOnly: !pane.canEdit
                font.pixelSize: 15
                font.bold: true
                placeholderText: pane.strings.t("Title")
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: pane.selected ? pane.selected.url : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: pane.muted
                    font.pixelSize: 11
                }
                WorkspaceButton {
                    text: pane.strings.t("Open link")
                    enabled: pane.selected !== null && pane.safeUrl(pane.selected.url) !== ""
                    onClicked: Qt.openUrlExternally(pane.safeUrl(pane.selected.url))
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: [["inbox", "inbox", pane.strings.t("Inbox")], ["read_later", "readLater", pane.strings.t("Read later")], ["read", "read", pane.strings.t("Read")], ["favorite", "favorite", pane.strings.t("Favorite")]]
                    WorkspaceButton {
                        required property var modelData
                        checkable: true
                        checked: pane.selected !== null && pane.selected[modelData[1]] === true
                        subtle: !checked
                        enabled: pane.canWrite && !writer.busy && pane.selected !== null && pane.selected.archived !== true
                        text: (checked ? "✓ " : "") + modelData[2]
                        onClicked: {
                            const changes = {};
                            changes[modelData[0]] = !(pane.selected[modelData[1]] === true);
                            pane.change(pane.selected, changes);
                        }
                    }
                }
                WorkspaceButton {
                    visible: pane.library
                    subtle: true
                    enabled: pane.canWrite && !writer.busy && pane.selected !== null
                    text: pane.selected && pane.selected.archived ? pane.strings.t("Restore from archive") : pane.strings.t("Archive")
                    onClicked: pane.change(pane.selected, {
                        archived: !(pane.selected.archived === true)
                    })
                }
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 6
                Text {
                    text: pane.strings.t("Collection")
                    textFormat: Text.PlainText
                    color: pane.muted
                    font.pixelSize: 11
                }
                WorkspaceSelect {
                    id: collectionPicker
                    Layout.fillWidth: true
                    enabled: pane.canEdit
                    model: [{
                            id: "",
                            name: pane.strings.t("No collection")
                        }].concat(pane.collectionRows.map(row => ({
                                id: row.id,
                                name: "  ".repeat(row.depth) + row.name
                            })))
                    textRole: "name"
                    valueRole: "id"
                }
                Text {
                    text: pane.strings.t("Tags")
                    textFormat: Text.PlainText
                    color: pane.muted
                    font.pixelSize: 11
                }
                WorkspaceField {
                    id: tagsField
                    Layout.fillWidth: true
                    readOnly: !pane.canEdit
                    placeholderText: pane.strings.t("tags, comma separated")
                }
            }
            Text {
                visible: pane.selected !== null && (pane.selected.description || "") !== ""
                Layout.fillWidth: true
                text: pane.selected ? pane.selected.description || "" : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                color: pane.muted
                font.pixelSize: 12
            }
            Text {
                text: pane.strings.t("Note")
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 11
                font.bold: true
            }
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                TextArea {
                    id: noteArea
                    readOnly: !pane.canEdit
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    placeholderText: pane.canEdit ? pane.strings.t("Write a note") : ""
                    font.pixelSize: 13
                    color: pane.foreground
                    background: Rectangle {
                        radius: 6
                        color: pane.elevated
                        border.color: noteArea.activeFocus ? pane.accent : "transparent"
                    }
                }
            }
            Text {
                visible: !pane.canEdit && pane.canRead
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: pane.canWrite ? pane.strings.t("Editing titles, notes, tags and collections needs a newer Nitorel server.") : pane.strings.t("Authorize Marks changes in Settings to edit")
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 11
            }
            RowLayout {
                visible: pane.canEdit
                Layout.fillWidth: true
                spacing: 6
                Item {
                    Layout.fillWidth: true
                }
                WorkspaceButton {
                    subtle: true
                    text: pane.strings.t("Discard")
                    enabled: pane.dirty && !writer.busy
                    onClicked: {
                        editor.load();
                        pane.message = "";
                    }
                }
                WorkspaceButton {
                    primary: true
                    text: writer.busy ? pane.strings.t("Saving…") : pane.strings.t("Save")
                    enabled: pane.dirty && !writer.busy
                    onClicked: pane.saveEdits()
                }
            }
            Shortcut {
                sequence: "Ctrl+S"
                enabled: pane.active && pane.dirty
                onActivated: pane.saveEdits()
            }
        }
        Text {
            Layout.fillWidth: true
            Layout.preferredWidth: 4
            Layout.fillHeight: true
            visible: pane.selected === null
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: pane.strings.t("Select a bookmark to see it here")
            textFormat: Text.PlainText
            color: pane.muted
            font.pixelSize: 12
        }
    }
}
