import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

// Nitorel Marks: inbox, read later, favorites and collections, with quick save to the inbox.
PanelFrame {
    id: pane
    required property var account
    property bool active: false
    property string view: memory.view
    property string collection: ""
    property var items: []
    property var collections: []
    property int count: 0
    property bool loaded: false
    // In-memory only: view key -> {items, count}. Bookmarks are never written to disk here.
    property var cache: ({})
    property string accountSignature: ""
    property bool readQueued: false
    property string message: ""
    property string pendingUrl: ""
    property alias linkDraft: urlInput.text
    property string saveKey: ""
    property string saveFingerprint: ""
    readonly property bool canRead: account.connected && account.capabilities.marksRead === true
    readonly property bool canWrite: account.connected && account.capabilities.marksWrite === true
    readonly property string query: search.text.trim()
    readonly property string viewKey: JSON.stringify([view, collection, query.toLocaleLowerCase()])
    readonly property var views: [["inbox", strings.t("Inbox")], ["read_later", strings.t("Read later")], ["favorites", strings.t("Favorites")], ["all", strings.t("All")]]
    needsSetup: !account.busy && !reader.busy && !canRead
    setupPage: 2
    busy: reader.busy || writer.busy

    Settings {
        id: memory
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-marks.ini"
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

    function focusSearch() {
        search.forceActiveFocus();
    }
    function focusAdd() {
        urlInput.forceActiveFocus();
    }
    function show() {
        const entry = cache[viewKey];
        items = entry ? entry.items : [];
        count = entry ? entry.count : 0;
        loaded = entry !== undefined;
    }
    function refresh() {
        if (!active || !canRead)
            return;
        readQueued = !reader.request("marks-list", {
            view: view,
            collection: collection,
            query: query
        });
    }
    function selectView(name) {
        view = name;
        memory.view = name;
        message = "";
        show();
        refresh();
    }
    function safeUrl(value) {
        return typeof value === "string" && /^https?:\/\/[^\s]+$/i.test(value) ? value : "";
    }
    function openMark(mark) {
        const url = safeUrl(mark.url);
        if (url)
            Qt.openUrlExternally(url);
    }
    function addUrl() {
        let url = urlInput.text.trim();
        if (url && !/^[a-z][a-z0-9+.-]*:/i.test(url))
            url = "https://" + url;
        if (!canWrite || writer.busy || !safeUrl(url))
            return;
        const fingerprint = url;
        if (!saveKey || fingerprint !== saveFingerprint) {
            saveKey = Qt.md5(Date.now() + ":" + Math.random());
            saveFingerprint = fingerprint;
        }
        pendingUrl = url;
        message = "";
        writer.request("marks-save", {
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
    // A mark leaves the current list as soon as its change is acknowledged.
    function stillListed(mark) {
        if (view === "inbox")
            return mark.inbox === true;
        if (view === "read_later")
            return mark.readLater === true && mark.read !== true;
        if (view === "favorites")
            return mark.favorite === true;
        return true;
    }
    function age(value) {
        const time = typeof value === "number" ? value : Date.parse(value);
        if (!isFinite(time))
            return "";
        const minutes = Math.max(0, Math.floor((Date.now() - time) / 60000));
        if (minutes < 60)
            return minutes < 1 ? strings.t("now") : strings.t("%1m").arg(minutes);
        if (minutes < 1440)
            return strings.t("%1h").arg(Math.floor(minutes / 60));
        if (minutes < 10080)
            return strings.t("%1d").arg(Math.floor(minutes / 1440));
        return formatDate(new Date(time), "d MMM");
    }

    onActiveChanged: if (active) {
        show();
        refresh();
    }
    onViewKeyChanged: {
        show();
        searchDebounce.restart();
    }
    Timer {
        id: searchDebounce
        interval: 250
        onTriggered: pane.refresh()
    }
    Connections {
        target: pane.account
        function onAccountChanged() {
            const signature = pane.account.connected ? [pane.account.accountName, pane.canRead, pane.canWrite].join("\n") : "";
            if (signature !== pane.accountSignature) {
                pane.accountSignature = signature;
                pane.cache = ({});
                pane.collections = [];
                pane.show();
            }
            pane.refresh();
        }
    }
    ProviderProcess {
        id: reader
        adapter: "nitorel_mcp.py"
        onFinished: (operation, result) => {
            if (result.ok) {
                const data = result.data;
                const key = JSON.stringify([data.view, data.collection, data.query.toLocaleLowerCase()]);
                const next = Object.assign({}, pane.cache);
                next[key] = {
                    items: data.items,
                    count: data.count
                };
                pane.cache = next;
                pane.collections = data.collections;
                pane.message = "";
                if (key === pane.viewKey)
                    pane.show();
                else
                    pane.readQueued = true;
            } else
                pane.message = pane.strings.t(result.error);
            if (pane.readQueued)
                Qt.callLater(pane.refresh);
        }
    }
    ProviderProcess {
        id: writer
        adapter: "nitorel_mcp.py"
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
                notice.restart();
            } else {
                const request = JSON.parse(writer.lastInput);
                const updated = pane.items.map(item => item.id === request.id ? Object.assign({}, item, {
                            inbox: request.inbox !== undefined ? request.inbox : item.inbox,
                            read: request.read !== undefined ? request.read : item.read,
                            readLater: request.read_later !== undefined ? request.read_later : item.readLater,
                            favorite: request.favorite !== undefined ? request.favorite : item.favorite
                        }) : item);
                const kept = updated.filter(item => item.id !== request.id || (pane.stillListed(item) && request.archived !== true));
                const next = Object.assign({}, pane.cache);
                next[pane.viewKey] = {
                    items: kept,
                    count: Math.max(0, pane.count - (updated.length - kept.length))
                };
                pane.cache = next;
                pane.show();
            }
            pane.refresh();
        }
        property string lastInput: ""
        function send(op, data) {
            lastInput = JSON.stringify(data);
            return request(op, data);
        }
    }
    Timer {
        id: notice
        interval: 3000
        onTriggered: pane.message = ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Rectangle {
                implicitWidth: viewRow.implicitWidth + 4
                implicitHeight: 30
                radius: 7
                color: Qt.alpha(pane.outline, 0.35)
                Row {
                    id: viewRow
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: pane.views
                        WorkspaceButton {
                            required property var modelData
                            implicitHeight: 26
                            leftPadding: 8
                            rightPadding: 8
                            font.pixelSize: 11
                            primary: pane.view === modelData[0]
                            subtle: pane.view !== modelData[0]
                            text: modelData[1]
                            onClicked: pane.selectView(modelData[0])
                        }
                    }
                }
            }
            WorkspaceSelect {
                Layout.fillWidth: true
                visible: pane.collections.length > 0
                model: [{
                        id: "",
                        name: pane.strings.t("All collections")
                    }].concat(pane.collections)
                textRole: "name"
                valueRole: "id"
                onActivated: pane.collection = currentValue
            }
            Item {
                visible: pane.collections.length === 0
                Layout.fillWidth: true
            }
            WorkspaceButton {
                subtle: true
                text: "↻"
                font.pixelSize: 14
                Accessible.name: pane.strings.t("Refresh")
                ToolTip.visible: hovered
                ToolTip.text: pane.strings.t("Refresh")
                enabled: !pane.reading
                onClicked: pane.refresh()
            }
        }
        WorkspaceField {
            id: search
            Layout.fillWidth: true
            placeholderText: pane.strings.t("Search bookmarks")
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
            delegate: Rectangle {
                id: markRow
                required property var modelData
                required property int index
                readonly property bool showActions: rowHover.hovered || openAction.activeFocus || laterAction.activeFocus || doneAction.activeFocus
                width: ListView.view.width
                implicitHeight: markColumn.implicitHeight + 12
                radius: 6
                color: rowHover.hovered ? pane.elevated : "transparent"
                HoverHandler {
                    id: rowHover
                }
                TapHandler {
                    onDoubleTapped: pane.openMark(markRow.modelData)
                }
                Rectangle {
                    visible: markRow.index > 0
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    height: 1
                    color: Qt.alpha(pane.outline, 0.5)
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: 6
                    ColumnLayout {
                        id: markColumn
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: markRow.modelData.title || markRow.modelData.url
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                            color: markRow.modelData.read ? pane.muted : pane.foreground
                            font.pixelSize: 12
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [markRow.modelData.favorite ? "★" : "", markRow.modelData.domain || "", pane.age(markRow.modelData.createdAt)].filter(part => part).join("  ·  ")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: pane.muted
                            font.pixelSize: 10
                        }
                        Text {
                            visible: !!markRow.modelData.note
                            Layout.fillWidth: true
                            text: (markRow.modelData.note || "").replace(/\s+/g, " ")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: pane.muted
                            font.pixelSize: 11
                        }
                    }
                    Row {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        opacity: markRow.showActions ? 1 : 0
                        WorkspaceButton {
                            id: openAction
                            subtle: true
                            implicitHeight: 24
                            leftPadding: 7
                            rightPadding: 7
                            font.pixelSize: 11
                            text: pane.strings.t("Open")
                            enabled: pane.safeUrl(markRow.modelData.url) !== ""
                            onClicked: pane.openMark(markRow.modelData)
                        }
                        WorkspaceButton {
                            id: laterAction
                            subtle: true
                            implicitHeight: 24
                            leftPadding: 7
                            rightPadding: 7
                            font.pixelSize: 11
                            visible: pane.view !== "read_later"
                            text: pane.strings.t("Read later")
                            enabled: pane.canWrite && !pane.saving
                            onClicked: pane.change(markRow.modelData, {
                                read_later: true,
                                inbox: false
                            })
                        }
                        WorkspaceButton {
                            id: doneAction
                            subtle: true
                            implicitHeight: 24
                            leftPadding: 7
                            rightPadding: 7
                            font.pixelSize: 11
                            text: pane.view === "inbox" ? pane.strings.t("Done") : pane.strings.t("Mark read")
                            enabled: pane.canWrite && !pane.saving
                            onClicked: pane.change(markRow.modelData, pane.view === "inbox" ? {
                                inbox: false
                            } : {
                                read: true
                            })
                        }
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
                text: pane.query ? pane.strings.t("No bookmarks match “%1”").arg(pane.query) : pane.view === "inbox" ? pane.strings.t("✓  Inbox is clear") : pane.strings.t("No bookmarks here")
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
                text: pane.saving ? pane.strings.t("Saving…") : pane.strings.t("Add")
                enabled: urlInput.text.trim().length > 0 && !pane.saving
                onClicked: pane.addUrl()
            }
        }
    }
    readonly property bool reading: reader.busy
    readonly property bool saving: writer.busy
}
