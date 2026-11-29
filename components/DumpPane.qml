import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

PanelFrame {
    id: pane
    required property var account
    property bool active: false
    // "" is the Inbox (notes without a [[list]] link); other values are server list names.
    property string selectedList: memory.selectedList
    property string loadedList: ""
    property bool loaded: false
    property var notes: []
    property var lists: []
    property var tags: []
    property int noteCount: 0
    // In-memory only: list key -> {items, count, at}. Note bodies are never written to disk.
    property var cache: ({})
    property bool accountResolved: false
    property string accountSignature: ""
    property bool readQueued: false
    property string submittedSignature: ""
    property string submittedBody: ""
    property string operationKey: ""
    property string message: ""
    property alias draft: editor.text
    readonly property bool reading: reader.busy
    readonly property bool saving: writer.busy
    // Until the first account answer arrives, reuse the last known Dump permission so the
    // list loads in parallel with the account check instead of after it.
    readonly property bool canRead: account.connected ? account.capabilities.dumpRead === true : !accountResolved && memory.readable
    readonly property bool canWrite: account.connected && account.capabilities.dumpWrite === true
    readonly property var scopes: [""].concat(lists)
    readonly property string scopeName: selectedList === "" ? qsTr("Inbox") : selectedList
    readonly property var tagSuggestions: {
        const parts = tagsInput.text.split(",");
        const typed = (parts[parts.length - 1] || "").trim().replace(/^#/, "").toLocaleLowerCase();
        const chosen = parts.slice(0, -1).map(part => part.trim().replace(/^#/, "").toLocaleLowerCase());
        return tags.filter(tag => !chosen.includes(tag.toLocaleLowerCase()) && tag.toLocaleLowerCase().startsWith(typed)).slice(0, 6);
    }

    Settings {
        id: memory
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-dump.ini"
        property string account: ""
        property string lists: "[]"
        property string selectedList: ""
        property bool readable: false
    }
    Component.onCompleted: {
        try {
            const names = JSON.parse(memory.lists);
            if (Array.isArray(names))
                lists = names.filter(name => typeof name === "string");
        } catch (error) {}
        if (selectedList !== "" && !lists.some(name => same(name, selectedList)))
            selectedList = "";
    }

    Binding {
        target: pane
        property: "detail"
        value: !pane.canRead && !pane.canWrite ? (!pane.account.connected ? qsTr("Connect Nitorel in Settings") : qsTr("Dump is unavailable on the connected Nitorel service"))
            : pane.message !== "" ? pane.message
            : !pane.canRead ? qsTr("Authorize Dump read access in Settings to browse notes")
            : pane.loaded ? (pane.noteCount === 1 ? qsTr("%1 · 1 note").arg(pane.scopeName) : qsTr("%1 · %2 notes").arg(pane.scopeName).arg(pane.noteCount))
            : qsTr("Loading %1").arg(pane.scopeName)
    }

    function same(a, b) {
        return a.toLocaleLowerCase() === b.toLocaleLowerCase();
    }
    function key(name) {
        return name.toLocaleLowerCase();
    }
    function show(name) {
        const entry = cache[key(name)];
        notes = entry ? entry.items : [];
        noteCount = entry ? entry.count : 0;
        loaded = entry !== undefined;
        loadedList = entry ? name : "";
    }
    function refresh() {
        if (!active || !canRead)
            return;
        readQueued = !reader.request("dump-list", {
            list: selectedList
        });
    }
    function selectList(name) {
        if (!same(name, selectedList)) {
            selectedList = name;
            memory.selectedList = name;
            message = "";
            show(name);
            targetInput.currentIndex = Math.max(0, scopes.findIndex(scope => same(scope, name)));
        }
        refresh();
    }
    function selectIndex(index) {
        if (index >= 0 && index < scopes.length)
            selectList(scopes[index]);
    }
    function focusDraft() {
        editor.forceActiveFocus();
    }
    function addTag(tag) {
        const parts = tagsInput.text.split(",").slice(0, -1).map(part => part.trim()).filter(part => part);
        tagsInput.text = parts.concat([tag]).join(", ") + ", ";
        tagsInput.forceActiveFocus();
    }
    function submit() {
        const body = editor.text;
        if (!canWrite || writer.busy || body.trim().length === 0)
            return;
        const input = {
            text: body,
            list: scopes[targetInput.currentIndex] || "",
            tags: tagsInput.text.split(",").map(value => value.trim().replace(/^#/, "")).filter(value => value)
        };
        const fingerprint = JSON.stringify(input);
        if (!operationKey || fingerprint !== submittedSignature) {
            operationKey = Qt.md5(Date.now() + ":" + Math.random());
            submittedSignature = fingerprint;
        }
        submittedBody = body;
        input.operationId = operationKey;
        message = "";
        writer.request("dump-capture", input);
    }
    function hashtags(text) {
        const found = [];
        const pattern = /(?:^|\s)#([^\s#\[\]]{1,60})/g;
        let match;
        while ((match = pattern.exec(text)) !== null)
            found.push("#" + match[1]);
        return found;
    }
    // Hides the [[link]] of the list being viewed and the hashtags shown on their own line.
    function displayText(text) {
        return text.replace(/\[\[([^[\]]+?)\]\]/g, (match, name) => same(name.trim(), selectedList) ? "" : name.trim()).replace(/(^|\s)#[^\s#\[\]]{1,60}/g, "$1").replace(/[ \t]+$/gm, "").trim();
    }
    function age(createdAt) {
        if (typeof createdAt !== "number")
            return "";
        const minutes = Math.max(0, Math.floor((Date.now() - createdAt) / 60000));
        if (minutes < 1)
            return qsTr("now");
        if (minutes < 60)
            return qsTr("%1m").arg(minutes);
        if (minutes < 1440)
            return qsTr("%1h").arg(Math.floor(minutes / 60));
        if (minutes < 10080)
            return qsTr("%1d").arg(Math.floor(minutes / 1440));
        return Qt.formatDate(new Date(createdAt), "d MMM");
    }
    function handleShortcut(event) {
        if ((event.modifiers & Qt.AltModifier) && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            selectIndex(event.key - Qt.Key_1);
            event.accepted = true;
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
            submit();
            event.accepted = true;
        }
    }

    onActiveChanged: if (active) {
        show(selectedList);
        refresh();
    }
    Connections {
        target: pane.account
        function onAccountChanged() {
            const caps = pane.account.capabilities;
            const signature = pane.account.connected ? [pane.account.accountName, caps.dumpRead === true, caps.dumpWrite === true].join("\n") : "";
            pane.accountResolved = true;
            memory.readable = pane.account.connected && caps.dumpRead === true;
            if (signature === pane.accountSignature)
                return;
            // Reopening the window re-checks the account; only a real change discards Dump data.
            const sameAccount = pane.account.connected && memory.account === pane.account.accountName;
            pane.accountSignature = signature;
            memory.account = pane.account.connected ? pane.account.accountName : "";
            pane.message = "";
            if (!sameAccount) {
                pane.cache = ({});
                pane.lists = [];
                pane.tags = [];
                memory.lists = "[]";
                pane.selectedList = "";
                memory.selectedList = "";
                pane.show("");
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
                const next = Object.assign({}, pane.cache);
                next[pane.key(data.list)] = {
                    items: data.items,
                    count: data.count,
                    at: Date.now()
                };
                pane.cache = next;
                const target = pane.scopes[targetInput.currentIndex] || "";
                pane.lists = data.lists;
                pane.tags = data.tags;
                memory.lists = JSON.stringify(data.lists);
                targetInput.currentIndex = Math.max(0, pane.scopes.findIndex(scope => pane.same(scope, target)));
                if (pane.selectedList !== "" && !data.lists.some(name => pane.same(name, pane.selectedList)))
                    pane.selectList("");
                else if (pane.same(data.list, pane.selectedList)) {
                    pane.show(pane.selectedList);
                    pane.message = "";
                } else
                    pane.readQueued = true; // A response for a list the user already left.
            } else
                pane.message = result.error;
            if (pane.readQueued)
                Qt.callLater(pane.refresh);
        }
    }
    ProviderProcess {
        id: writer
        adapter: "nitorel_mcp.py"
        onFinished: (operation, result) => {
            if (!result.ok) {
                pane.message = result.error;
                return;
            }
            const saved = result.data.list || "";
            const tagText = JSON.parse(pane.submittedSignature).tags.map(tag => "#" + tag).join(" ");
            // Show the acknowledged note at once; the refresh below replaces it with the stored copy.
            const entry = pane.cache[pane.key(saved)];
            if (entry) {
                const next = Object.assign({}, pane.cache);
                next[pane.key(saved)] = {
                    items: [{
                            id: result.data.id,
                            text: pane.submittedBody.trim() + (tagText ? " " + tagText : ""),
                            createdAt: Date.now()
                        }].concat(entry.items.filter(item => item.id !== result.data.id)),
                    count: entry.count + 1,
                    at: entry.at
                };
                pane.cache = next;
            }
            if (editor.text === pane.submittedBody)
                editor.clear();
            tagsInput.clear();
            pane.operationKey = "";
            if (pane.same(saved, pane.selectedList))
                pane.show(saved);
            else
                pane.selectList(saved);
            pane.message = qsTr("Saved to %1").arg(saved || qsTr("Inbox"));
            savedNotice.notice = pane.message;
            savedNotice.restart();
            pane.refresh();
        }
    }
    Timer {
        id: savedNotice
        interval: 3000
        property string notice: ""
        onTriggered: if (pane.message === notice)
            pane.message = ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: pane.rowSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: pane.canRead
            Flickable {
                id: scopeScroll
                Layout.fillWidth: true
                // Wraps onto at most two rows; more lists scroll inside the bar.
                Layout.preferredHeight: Math.min(scopeFlow.implicitHeight, 2 * 24 + 4)
                contentHeight: scopeFlow.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Flow {
                    id: scopeFlow
                    width: scopeScroll.width
                    spacing: 4
                    Repeater {
                        model: pane.scopes
                        delegate: WorkspaceButton {
                            required property string modelData
                            required property int index
                            readonly property bool current: pane.same(modelData, pane.selectedList)
                            readonly property var cached: pane.cache[pane.key(modelData)]
                            implicitHeight: 24
                            leftPadding: 8
                            rightPadding: 8
                            font.pixelSize: 11
                            font.bold: current
                            primary: current
                            text: (index === 0 ? qsTr("Inbox") : modelData) + (cached && cached.count > 0 ? "  " + cached.count : "")
                            Accessible.name: index === 0 ? qsTr("Show Inbox") : qsTr("Show list %1").arg(modelData)
                            ToolTip.visible: hovered && index < 9
                            ToolTip.delay: 600
                            ToolTip.text: "Alt+" + (index + 1)
                            onClicked: pane.selectList(modelData)
                        }
                    }
                }
            }
            WorkspaceButton {
                Layout.alignment: Qt.AlignTop
                implicitHeight: 24
                text: "↻"
                font.pixelSize: 13
                enabled: !pane.reading
                Accessible.name: qsTr("Refresh %1").arg(pane.scopeName)
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Refresh")
                onClicked: pane.refresh()
            }
        }

        // Thin activity line instead of replacing the status text while a list loads.
        Item {
            id: activity
            visible: pane.canRead
            Layout.fillWidth: true
            implicitHeight: 2
            clip: true
            Rectangle {
                id: sweep
                visible: pane.reading
                width: activity.width / 3
                height: 2
                radius: 1
                color: pane.accent
                NumberAnimation on x {
                    running: pane.reading
                    loops: Animation.Infinite
                    from: -sweep.width
                    to: activity.width
                    duration: 900
                }
            }
        }

        ListView {
            id: noteList
            visible: pane.canRead
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 40
            clip: true
            spacing: 1
            boundsBehavior: Flickable.StopAtBounds
            model: pane.notes
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }
            delegate: Rectangle {
                id: noteRow
                required property var modelData
                required property int index
                readonly property var noteTags: pane.hashtags(modelData.text)
                width: ListView.view.width
                implicitHeight: noteColumn.implicitHeight + 10
                radius: 4
                color: hover.hovered ? pane.elevated : "transparent"
                HoverHandler {
                    id: hover
                }
                Rectangle {
                    visible: noteRow.index > 0
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    height: 1
                    color: Qt.alpha(pane.outline, 0.5)
                }
                ColumnLayout {
                    id: noteColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 1
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: pane.displayText(noteRow.modelData.text) || noteRow.modelData.text
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            color: pane.foreground
                            font.pixelSize: 12
                        }
                        Text {
                            Layout.alignment: Qt.AlignTop
                            text: pane.age(noteRow.modelData.createdAt)
                            textFormat: Text.PlainText
                            color: pane.muted
                            font.pixelSize: 10
                        }
                    }
                    Text {
                        visible: noteRow.noteTags.length > 0
                        Layout.fillWidth: true
                        text: noteRow.noteTags.join("  ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.accent
                        font.pixelSize: 10
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 16
                visible: pane.loaded && pane.notes.length === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: pane.selectedList === "" ? qsTr("✓  Inbox is clear") : qsTr("No open notes in %1").arg(pane.selectedList)
                color: pane.muted
                font.pixelSize: 11
            }
            Text {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                visible: pane.loaded && pane.noteCount > pane.notes.length && noteList.atYEnd
                text: qsTr("Showing %1 of %2").arg(pane.notes.length).arg(pane.noteCount)
                textFormat: Text.PlainText
                color: pane.muted
                font.pixelSize: 10
            }
        }

        Item {
            visible: !pane.canRead
            Layout.fillHeight: true
        }

        ScrollView {
            id: composer
            readonly property bool open: editor.activeFocus || tagsInput.activeFocus || editor.text.length > 0
            visible: pane.canWrite || editor.text.length > 0
            Layout.fillWidth: true
            // One line while idle so the notes keep the space; grows while writing.
            Layout.preferredHeight: !open ? 34 : pane.expanded ? 140 : 72
            Behavior on Layout.preferredHeight {
                NumberAnimation {
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }
            WorkspaceEditor {
                id: editor
                placeholderText: qsTr("Capture to %1…  Ctrl+Enter saves").arg(targetInput.displayText)
                wrapMode: TextEdit.Wrap
                font.pixelSize: 12
                Keys.onPressed: event => pane.handleShortcut(event)
            }
        }

        Flow {
            visible: tagsInput.activeFocus && pane.tagSuggestions.length > 0
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: pane.tagSuggestions
                delegate: WorkspaceButton {
                    required property string modelData
                    implicitHeight: 22
                    leftPadding: 7
                    rightPadding: 7
                    font.pixelSize: 10
                    focusPolicy: Qt.NoFocus
                    text: "#" + modelData
                    onClicked: pane.addTag(modelData)
                }
            }
        }

        RowLayout {
            visible: pane.canWrite
            Layout.fillWidth: true
            spacing: 4
            WorkspaceSelect {
                id: targetInput
                Layout.fillWidth: true
                Layout.preferredWidth: 3
                implicitHeight: 28
                model: pane.scopes.map((name, index) => index === 0 ? qsTr("Inbox") : name)
                Accessible.name: qsTr("Save to list")
                ToolTip.visible: hovered && !popup.visible
                ToolTip.delay: 600
                ToolTip.text: qsTr("Save to list · Alt+1…9")
                Keys.onPressed: event => pane.handleShortcut(event)
            }
            WorkspaceField {
                id: tagsInput
                Layout.fillWidth: true
                Layout.preferredWidth: 3
                implicitHeight: 28
                placeholderText: qsTr("#tags, comma separated")
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab && pane.tagSuggestions.length > 0 && text.split(",").pop().trim().length > 0) {
                        pane.addTag(pane.tagSuggestions[0]);
                        event.accepted = true;
                    } else
                        pane.handleShortcut(event);
                }
                onAccepted: pane.submit()
            }
            WorkspaceButton {
                implicitHeight: 28
                primary: true
                text: pane.saving ? qsTr("Saving…") : qsTr("Save")
                enabled: pane.canWrite && !pane.saving && editor.text.trim().length > 0
                onClicked: pane.submit()
            }
        }
    }
}
