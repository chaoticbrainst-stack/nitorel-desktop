import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import qs.Commons as Commons
import Quickshell
import "components" as UI

// Nitorel One: one window, one top bar. The home shows summaries; each app button opens that
// app's page inside the window, and the profile menu opens Settings and Hesabım the same way.
Item {
    id: root
    property Commons.Translations strings: Commons.Translations {
        directory: Qt.resolvedUrl("i18n")
    }
    property var shell
    property var manifest
    property var pluginRegistry
    property var barWidgetRegistry
    property string omarchyPath: ""
    property bool opened: false
    readonly property bool onboardingVisible: workspaceSettings.opened && workspaceSettings.firstRun
    readonly property alias settingsPage: workspaceSettings

    // "home", an app page (dump, habit, day, marks, contour), "calendar", "settings" or "account".
    property string route: "home"
    readonly property var apps: [["dump", "Dump"], ["habit", "Habit"], ["day", "Day"], ["marks", "Marks"], ["contour", "Contour"]]
    readonly property var routePanes: ({
            dump: ["dump"],
            habit: ["habit"],
            day: ["planner", "daily"],
            marks: ["marksLibrary"],
            contour: ["contour"],
            calendar: ["calendar", "tasks"],
            account: ["account"]
        })
    readonly property var paneRoutes: ({
            habit: "habit",
            planner: "day",
            daily: "day",
            calendar: "calendar",
            tasks: "calendar",
            marks: "marks",
            dump: "dump",
            contour: "contour"
        })
    // The home summaries, in the order Settings › Workspace lists them.
    readonly property var panels: [habitPane, plannerPane, calendarPane, marksPane, dumpPane]
    readonly property var allPanes: panels.concat([taskPane, dailyPane, contourPane, marksLibrary])

    readonly property color appBackground: layoutState.theme === "light" ? "#f6f4ef" : layoutState.theme === "dark" ? "#1b1e22" : Commons.Color.background
    readonly property color appForeground: layoutState.theme === "light" ? "#292934" : layoutState.theme === "dark" ? "#e8e9ec" : Commons.Color.foreground
    readonly property color appAccent: layoutState.theme === "light" ? "#405e75" : layoutState.theme === "dark" ? "#a1c3df" : Commons.Color.accent
    readonly property color appSurface: Qt.tint(appBackground, Qt.alpha(appForeground, 0.05))
    readonly property color appMuted: Qt.tint(appBackground, Qt.alpha(appForeground, 0.65))
    readonly property color appOutline: Qt.tint(appBackground, Qt.alpha(appForeground, 0.16))
    readonly property var preferences: ({
            order: panelOrder,
            hidden: layoutState.hidden.split(",").filter(key => key),
            weights: panelWeights,
            commandShortcut: layoutState.commandShortcut,
            theme: layoutState.theme,
            compact: layoutState.compact,
            fontSize: layoutState.fontSize
        })
    function importPreferences(values) {
        layoutState.order = JSON.stringify(values.order);
        layoutState.hidden = values.hidden.join(",");
        layoutState.weights = JSON.stringify(values.weights);
        layoutState.commandShortcut = values.commandShortcut;
        layoutState.theme = values.theme;
        layoutState.compact = values.compact;
        layoutState.fontSize = values.fontSize;
    }
    readonly property var moduleGroups: [["habit", "planner"], ["calendar", "marks"], ["dump"]]
    readonly property var moduleKeys: [].concat(...moduleGroups)
    // Saved layouts from earlier versions may name removed modules or miss new ones.
    readonly property var panelOrder: {
        let saved = [];
        try {
            saved = JSON.parse(layoutState.order);
        } catch (error) {}
        const known = Array.isArray(saved) ? saved.filter(key => moduleKeys.includes(key)) : [];
        return known.concat(moduleKeys.filter(key => !known.includes(key)));
    }
    readonly property var panelWeights: {
        try {
            return JSON.parse(layoutState.weights);
        } catch (error) {
            return {};
        }
    }
    function rowFor(key) {
        const group = moduleGroups.find(group => group.includes(key));
        if (!group)
            return 0;
        const arranged = panelOrder.filter(item => group.includes(item));
        return arranged.indexOf(key);
    }
    function weightFor(key) {
        // The calendar strip needs less height than the Marks list below it, as in the One layout.
        return panelWeights[key] || ({
                calendar: 2,
                marks: 3
            })[key] || 1;
    }
    function movePanel(key, delta) {
        const group = moduleGroups.find(group => group.includes(key));
        const arranged = panelOrder.filter(item => group.includes(item));
        const at = arranged.indexOf(key);
        if (at + delta < 0 || at + delta >= arranged.length)
            return;
        const order = panelOrder.slice();
        const first = order.indexOf(key);
        const second = order.indexOf(arranged[at + delta]);
        order[first] = arranged[at + delta];
        order[second] = key;
        layoutState.order = JSON.stringify(order);
    }
    function panelVisible(key) {
        if (route === "home")
            return moduleKeys.includes(key) && !layoutState.hidden.split(",").includes(key);
        return (routePanes[route] || []).includes(key);
    }
    function setPanelVisible(key, visible) {
        const hidden = layoutState.hidden.split(",").filter(value => value && value !== key);
        if (!visible && hidden.length < panels.length - 1)
            hidden.push(key);
        layoutState.hidden = hidden.join(",");
    }
    function go(target) {
        if (target === "settings") {
            workspaceSettings.firstRun = false;
            route = "settings";
            workspaceSettings.open();
            return;
        }
        if (workspaceSettings.opened && !workspaceSettings.firstRun)
            workspaceSettings.close();
        route = target;
    }
    function openPane(key) {
        go(route === "home" ? paneRoutes[key] || "home" : "home");
    }

    function requestClose() {
        if (shell && typeof shell.hide === "function")
            shell.hide("com.nitorel.desktop");
        else
            close();
    }

    Settings {
        id: layoutState
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/nitorel-desktop-layout.ini"
        property string hidden: ""
        property string order: '["habit","planner","calendar","marks","dump"]'
        property string weights: "{}"
        property bool onboarded: false
        property string theme: "system"
        property bool compact: false
        property int fontSize: 15
        property string taskProvider: ""
        property string commandShortcut: "Ctrl+K"
        property int windowWidth: 1600
        property int windowHeight: 910
        property real leftRatio: 0.28
        property real centerRatio: 0.42
    }

    function open(payloadJson) {
        opened = true;
        taskPane.refresh();
        if (!layoutState.onboarded)
            Qt.callLater(workspaceSettings.begin);
    }
    function close() {
        opened = false;
    }
    function openSettings(page) {
        workspaceSettings.page = page;
        go("settings");
    }

    component NavButton: AbstractButton {
        id: nav
        property string word: ""
        property bool current: false
        implicitHeight: 34
        leftPadding: 12
        rightPadding: 12
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.name: "Nitorel" + word
        background: Rectangle {
            radius: 9
            color: nav.current ? Qt.alpha(root.appAccent, 0.16) : nav.hovered ? Qt.alpha(root.appAccent, 0.08) : "transparent"
            border.color: nav.current ? root.appAccent : nav.visualFocus ? root.appAccent : root.appOutline
            border.width: nav.current || nav.visualFocus ? 1.5 : 1
            Behavior on color {
                ColorAnimation {
                    duration: Commons.Style.duration(90)
                }
            }
        }
        contentItem: Row {
            spacing: 0
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Nitorel"
                textFormat: Text.PlainText
                color: nav.current ? root.appAccent : root.appMuted
                font.pixelSize: 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: nav.word
                textFormat: Text.PlainText
                color: nav.current ? root.appAccent : root.appForeground
                font.pixelSize: 13
                font.bold: true
            }
        }
    }

    FloatingWindow {
        id: desktop
        title: "Nitorel One"
        implicitWidth: layoutState.windowWidth
        implicitHeight: layoutState.windowHeight
        onWidthChanged: if (root.opened && width >= 700 && width <= 7680)
            layoutState.windowWidth = width
        onHeightChanged: if (root.opened && height >= 600 && height <= 4320)
            layoutState.windowHeight = height
        visible: root.opened
        color: root.appBackground
        onVisibleChanged: if (!visible && root.opened)
            root.requestClose()

        Shortcut {
            sequence: "Ctrl+Shift+F"
            enabled: root.opened
            onActivated: {
                root.go("marks");
                marksLibrary.focusSearch();
            }
        }
        Shortcut {
            sequence: "Ctrl+Shift+N"
            enabled: root.opened
            onActivated: {
                root.go("dump");
                dumpPane.focusDraft();
            }
        }
        Shortcut {
            sequence: "Escape"
            enabled: root.opened && root.route !== "home" && !workspaceSettings.firstRun
            onActivated: root.go("home")
        }
        Shortcut {
            sequence: "Alt+0"
            enabled: root.opened
            onActivated: root.go("home")
        }
        Shortcut {
            sequence: "Alt+1"
            enabled: root.opened
            onActivated: root.go(root.apps[0][0])
        }
        Shortcut {
            sequence: "Alt+2"
            enabled: root.opened
            onActivated: root.go(root.apps[1][0])
        }
        Shortcut {
            sequence: "Alt+3"
            enabled: root.opened
            onActivated: root.go(root.apps[2][0])
        }
        Shortcut {
            sequence: "Alt+4"
            enabled: root.opened
            onActivated: root.go(root.apps[3][0])
        }
        Shortcut {
            sequence: "Alt+5"
            enabled: root.opened
            onActivated: root.go(root.apps[4][0])
        }
        Shortcut {
            sequence: layoutState.commandShortcut
            enabled: root.opened && !workspaceSettings.firstRun
            onActivated: commandPalette.open()
        }
        UI.WorkspaceSettings {
            id: workspaceSettings
            // Opened from the profile menu it is a page below the top bar; on first launch it is the setup dialog.
            readonly property bool embedded: !firstRun && root.route === "settings"
            parent: Overlay.overlay
            palette: workspaceSurface.palette
            anchors.centerIn: embedded ? undefined : parent
            x: embedded ? content.x + 12 : 0
            y: embedded ? content.y + 12 : 0
            width: embedded ? content.width : Math.min(parent.width - 28, 710)
            height: embedded ? content.height : Math.min(parent.height - 28, 620)
            modal: !embedded
            dim: !embedded
            closePolicy: embedded ? Popup.NoAutoClose : Popup.CloseOnEscape | Popup.CloseOnPressOutside
            taskProvider: layoutState.taskProvider
            accountStatus: nitorelLink.message
            moduleList: root.panels
            panelVisible: key => root.moduleKeys.includes(key) && !layoutState.hidden.split(",").includes(key)
            commandShortcut: layoutState.commandShortcut
            nitorelCapabilities: nitorelLink.capabilities
            preferences: root.preferences
            onImportedPreferences: values => root.importPreferences(values)
            onAppearanceChanged: (theme, compact, fontSize) => {
                layoutState.theme = theme;
                layoutState.compact = compact;
                layoutState.fontSize = fontSize;
            }
            panelWeights: root.panelWeights
            onNitorelAuthorize: service => nitorelLink.request("authorize", {
                    service: service
                })
            onMovePanel: (key, delta) => root.movePanel(key, delta)
            onChangeWeight: (key, size) => {
                const weights = root.panelWeights;
                weights[key] = size;
                layoutState.weights = JSON.stringify(weights);
            }
            onOnboardingFinished: layoutState.onboarded = true
            onTaskProviderSelected: name => layoutState.taskProvider = name
            onNitorelConnect: nitorelLink.request("connect", {})
            onNitorelDisconnect: nitorelLink.request("disconnect", {})
            onCalendarUpdated: calendarPane.refresh()
            onTogglePanel: (key, visible) => root.setPanelVisible(key, visible)
            onShortcutChangedByUser: sequence => layoutState.commandShortcut = sequence
        }
        Connections {
            target: workspaceSettings
            function onClosed() {
                if (root.route === "settings")
                    root.route = "home";
            }
        }
        Dialog {
            id: signOutDialog
            parent: Overlay.overlay
            palette: workspaceSurface.palette
            anchors.centerIn: parent
            modal: true
            title: strings.t("Sign out of Nitorel?")
            standardButtons: Dialog.NoButton
            ColumnLayout {
                spacing: 14
                Label {
                    Layout.preferredWidth: 360
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    text: strings.t("Habit, Dump, Day and Marks stop loading until you connect again. Calendar and TickTick connections are kept.")
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 6
                    UI.WorkspaceButton {
                        text: strings.t("Cancel")
                        onClicked: signOutDialog.close()
                    }
                    UI.WorkspaceButton {
                        primary: true
                        text: strings.t("Sign out")
                        onClicked: {
                            signOutDialog.close();
                            nitorelLink.request("disconnect", {});
                        }
                    }
                }
            }
        }
        UI.CommandPalette {
            id: commandPalette
            parent: Overlay.overlay
            palette: workspaceSurface.palette
            anchors.centerIn: parent
            commands: [
                {
                    id: "home",
                    label: strings.t("Go home")
                },
                {
                    id: "create-task",
                    label: strings.t("Create task"),
                    available: !!taskPane.provider && !!taskPane.updated && !taskPane.stale && taskPane.projects.length > 0
                },
                {
                    id: "create-event",
                    label: strings.t("Create event"),
                    available: calendarPane.calendars.some(item => item.writable && !calendarPane.isHidden(item))
                },
                {
                    id: "capture",
                    label: strings.t("Add to Nitorel Dump")
                },
                {
                    id: "today",
                    label: strings.t("Go to today")
                },
                {
                    id: "marks-search",
                    label: strings.t("Search Marks")
                },
                {
                    id: "marks-add",
                    label: strings.t("Add a link to the Marks inbox")
                },
                {
                    id: "open-daily",
                    label: strings.t("Open daily note")
                },
                {
                    id: "settings",
                    label: strings.t("Open settings")
                },
                {
                    id: "account",
                    label: strings.t("Open account")
                },
                {
                    id: "providers",
                    label: strings.t("Change task provider")
                },
                {
                    id: "refresh",
                    label: strings.t("Refresh connected modules")
                }
            ].filter(item => item.available !== false).concat(root.apps.map(app => ({
                        id: "route:" + app[0],
                        label: strings.t("Open %1").arg("Nitorel" + app[0])
                    })))
            onInvoke: key => {
                if (key.startsWith("route:"))
                    root.go(key.slice(6));
                else if (key === "home")
                    root.go("home");
                else if (key === "create-task") {
                    root.go("calendar");
                    taskPane.newTask();
                } else if (key === "create-event") {
                    root.go("calendar");
                    calendarPane.openEvent(null);
                } else if (key === "capture") {
                    root.go("dump");
                    dumpPane.focusDraft();
                } else if (key === "today") {
                    root.go("calendar");
                    calendarPane.cursor = new Date();
                } else if (key === "marks-search") {
                    root.go("marks");
                    marksLibrary.focusSearch();
                } else if (key === "marks-add") {
                    root.go("marks");
                    marksLibrary.focusAdd();
                } else if (key === "open-daily") {
                    root.go("day");
                    dailyPane.openToday();
                } else if (key === "settings")
                    root.go("settings");
                else if (key === "providers") {
                    workspaceSettings.page = 0;
                    root.go("settings");
                } else if (key === "account")
                    root.go("account");
                else if (key === "refresh") {
                    taskPane.refresh();
                    calendarPane.refresh();
                    nitorelLink.refresh();
                    plannerPane.refresh();
                    marksPane.refresh();
                    marksLibrary.refresh();
                    dailyPane.load();
                    contourPane.refresh();
                }
            }
        }

        Item {
            id: workspaceSurface
            objectName: "nitorelWorkspace"
            anchors.fill: parent
            LayoutMirroring.enabled: Commons.I18n.rightToLeft
            LayoutMirroring.childrenInherit: true
            palette.window: root.appBackground
            palette.windowText: root.appForeground
            palette.button: Qt.tint(root.appBackground, Qt.alpha(root.appForeground, 0.10))
            palette.buttonText: root.appForeground
            palette.base: root.appBackground
            palette.text: root.appForeground
            palette.highlight: root.appAccent
            palette.highlightedText: root.appBackground
            palette.placeholderText: Qt.tint(root.appBackground, Qt.alpha(root.appForeground, 0.7))

            Rectangle {
                anchors.fill: parent
                color: root.appBackground
            }
            UI.NitorelLink {
                id: nitorelLink
                active: root.opened
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10
                Rectangle {
                    id: topBar
                    Layout.fillWidth: true
                    implicitHeight: 58
                    radius: Math.max(10, Commons.Style.cornerRadius)
                    color: root.appSurface
                    border.color: root.appOutline
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8
                        AbstractButton {
                            id: homeButton
                            implicitHeight: 42
                            hoverEnabled: true
                            focusPolicy: Qt.StrongFocus
                            Accessible.name: strings.t("Go home")
                            onClicked: root.go("home")
                            background: Rectangle {
                                radius: 9
                                color: homeButton.hovered || homeButton.visualFocus ? Qt.alpha(root.appAccent, 0.08) : "transparent"
                            }
                            contentItem: Row {
                                spacing: 10
                                leftPadding: 4
                                rightPadding: 8
                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: Qt.resolvedUrl("assets/nitorel-logo.svg")
                                    sourceSize: Qt.size(34, 34)
                                    width: 34
                                    height: 34
                                }
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text {
                                        text: "Nitorel One"
                                        textFormat: Text.PlainText
                                        color: root.appForeground
                                        font.pixelSize: 21
                                        font.bold: true
                                    }
                                    Text {
                                        text: "."
                                        textFormat: Text.PlainText
                                        color: root.appAccent
                                        font.pixelSize: 21
                                        font.bold: true
                                    }
                                }
                            }
                        }
                        Item {
                            implicitWidth: 18
                        }
                        Repeater {
                            model: root.apps
                            NavButton {
                                required property var modelData
                                required property int index
                                word: modelData[0]
                                current: root.route === modelData[0]
                                ToolTip.visible: hovered
                                ToolTip.delay: 600
                                ToolTip.text: "Alt+" + (index + 1)
                                onClicked: root.go(modelData[0])
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        Text {
                            id: todayLabel
                            Layout.alignment: Qt.AlignVCenter
                            text: new Date().toLocaleString(Qt.locale(Commons.I18n.formatLocale), "dddd, d MMMM")
                            textFormat: Text.PlainText
                            color: root.appMuted
                            font.pixelSize: 12
                            Timer {
                                interval: 60000
                                running: root.opened
                                repeat: true
                                onTriggered: todayLabel.text = new Date().toLocaleString(Qt.locale(Commons.I18n.formatLocale), "dddd, d MMMM")
                            }
                        }
                        AbstractButton {
                            id: profileButton
                            implicitWidth: 42
                            implicitHeight: 42
                            hoverEnabled: true
                            focusPolicy: Qt.StrongFocus
                            Accessible.name: strings.t("Profile")
                            onClicked: profileMenu.opened ? profileMenu.close() : profileMenu.popup(profileButton, profileButton.width - profileMenu.width, profileButton.height + 6)
                            background: Rectangle {
                                radius: width / 2
                                color: "transparent"
                                border.color: profileButton.hovered || profileButton.visualFocus || root.route === "account" || root.route === "settings" ? root.appAccent : "transparent"
                                border.width: 2
                            }
                            contentItem: Item {
                                UI.Avatar {
                                    anchors.centerIn: parent
                                    size: 34
                                    name: nitorelLink.profile.name || ""
                                    accent: root.appAccent
                                    background: root.appBackground
                                }
                            }
                            Menu {
                                id: profileMenu
                                width: 240
                                MenuItem {
                                    enabled: false
                                    height: nitorelLink.connected ? implicitHeight : 0
                                    visible: nitorelLink.connected
                                    contentItem: Column {
                                        spacing: 2
                                        Text {
                                            width: 210
                                            text: nitorelLink.profile.name || "Nitorel"
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            color: root.appForeground
                                            font.pixelSize: 13
                                            font.bold: true
                                        }
                                        Text {
                                            width: 210
                                            text: nitorelLink.profile.email || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            color: root.appMuted
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                                MenuSeparator {
                                    visible: nitorelLink.connected
                                    height: visible ? implicitHeight : 0
                                }
                                MenuItem {
                                    text: strings.t("Settings")
                                    onTriggered: root.go("settings")
                                }
                                MenuItem {
                                    text: strings.t("My account")
                                    onTriggered: root.go("account")
                                }
                                MenuSeparator {}
                                MenuItem {
                                    text: nitorelLink.connected ? strings.t("Sign out") : strings.t("Connect Nitorel")
                                    enabled: !nitorelLink.busy
                                    onTriggered: nitorelLink.connected ? signOutDialog.open() : nitorelLink.request("connect", {})
                                }
                                MenuItem {
                                    text: strings.t("Close window")
                                    onTriggered: root.requestClose()
                                }
                            }
                        }
                    }
                }
                Item {
                    id: content
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    SplitView {
                        id: columns
                        anchors.fill: parent
                        visible: root.route !== "settings"
                        function applyWidths() {
                            left.SplitView.preferredWidth = width * layoutState.leftRatio;
                            right.SplitView.preferredWidth = width * (1 - layoutState.leftRatio - layoutState.centerRatio);
                        }
                        Component.onCompleted: applyWidths()
                        onWidthChanged: if (!resizing)
                            applyWidths()
                        onResizingChanged: if (!resizing && width > 0 && root.route === "home" && left.visible && center.visible && right.visible) {
                            layoutState.leftRatio = left.width / width;
                            layoutState.centerRatio = center.width / width;
                        }
                        handle: Item {
                            implicitWidth: 10
                            Rectangle {
                                anchors.centerIn: parent
                                width: 2
                                height: Math.min(parent.height, 48)
                                radius: 1
                                color: parent.SplitHandle.pressed ? root.appAccent : parent.SplitHandle.hovered ? Qt.alpha(root.appAccent, 0.6) : "transparent"
                            }
                        }
                        GridLayout {
                            id: left
                            columns: 1
                            rowSpacing: 10
                            visible: ["habit", "planner", "tasks"].some(key => root.panelVisible(key))
                            SplitView.minimumWidth: Math.min(260, columns.width / 3)
                            SplitView.fillWidth: !center.visible && !right.visible
                            UI.HabitPane {
                                id: habitPane
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "habit"
                                visible: root.panelVisible(panelKey)
                                Layout.row: root.rowFor(panelKey)
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                Layout.preferredHeight: root.weightFor(panelKey)
                                expanded: root.route !== "home"
                                onExpandRequested: root.openPane(panelKey)
                                caption: "Habit"
                                detail: strings.t("Connect Nitorel in Settings")
                                account: nitorelLink
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                            UI.PlannerPane {
                                id: plannerPane
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "planner"
                                visible: root.panelVisible(panelKey)
                                Layout.row: root.rowFor(panelKey)
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                Layout.preferredHeight: root.weightFor(panelKey)
                                expanded: root.route !== "home"
                                onExpandRequested: root.openPane(panelKey)
                                caption: "Day"
                                account: nitorelLink
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                            UI.TasksPane {
                                id: taskPane
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "tasks"
                                visible: root.panelVisible(panelKey)
                                Layout.row: 2
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                expanded: root.route !== "home"
                                onExpandRequested: root.openPane(panelKey)
                                caption: "TickTick"
                                provider: layoutState.taskProvider === "ticktick" ? "ticktick" : ""
                                detail: strings.t("Refresh to load tasks")
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                        }
                        GridLayout {
                            id: center
                            columns: 1
                            rowSpacing: 10
                            visible: ["calendar", "marks", "marksLibrary", "contour", "account"].some(key => root.panelVisible(key))
                            SplitView.minimumWidth: Math.min(260, columns.width / 3)
                            SplitView.fillWidth: visible
                            UI.CalendarPane {
                                id: calendarPane
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "calendar"
                                visible: root.panelVisible(panelKey)
                                Layout.row: root.rowFor(panelKey)
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                Layout.preferredHeight: root.weightFor(panelKey)
                                expanded: root.route !== "home"
                                strip: root.route === "home"
                                onExpandRequested: root.openPane(panelKey)
                                caption: strings.t("Calendar")
                                tasks: taskPane.tasks
                                taskProvider: taskPane.provider
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                            UI.MarksPane {
                                id: marksPane
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "marks"
                                visible: root.panelVisible(panelKey)
                                Layout.row: root.rowFor(panelKey)
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                Layout.preferredHeight: root.weightFor(panelKey)
                                expanded: root.route !== "home"
                                onExpandRequested: root.openPane(panelKey)
                                caption: "Marks"
                                account: nitorelLink
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                            UI.MarksLibrary {
                                id: marksLibrary
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "marksLibrary"
                                visible: root.panelVisible(panelKey)
                                Layout.row: 4
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                expanded: true
                                onExpandRequested: root.go("home")
                                caption: "Marks"
                                account: nitorelLink
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                            UI.ContourPane {
                                id: contourPane
                                panelKey: "contour"
                                visible: root.panelVisible(panelKey)
                                Layout.row: 2
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                expanded: true
                                onExpandRequested: root.go("home")
                                caption: "Contour"
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                            UI.AccountPage {
                                id: accountPage
                                panelKey: "account"
                                visible: root.panelVisible(panelKey)
                                Layout.row: 3
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 12 : 18
                                headerSize: layoutState.fontSize
                                expanded: true
                                onExpandRequested: root.go("home")
                                caption: strings.t("My account")
                                account: nitorelLink
                                onAuthorize: service => nitorelLink.request("authorize", {
                                        service: service
                                    })
                                onConnectRequested: nitorelLink.request("connect", {})
                                onSignOutRequested: signOutDialog.open()
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                        }
                        GridLayout {
                            id: right
                            columns: 1
                            rowSpacing: 10
                            visible: ["dump", "daily"].some(key => root.panelVisible(key))
                            SplitView.minimumWidth: Math.min(260, columns.width / 3)
                            SplitView.fillWidth: !center.visible && visible
                            UI.DumpPane {
                                id: dumpPane
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "dump"
                                visible: root.panelVisible(panelKey)
                                Layout.row: 0
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                expanded: root.route !== "home"
                                onExpandRequested: root.openPane(panelKey)
                                caption: "Dump"
                                detail: strings.t("Connect Nitorel in Settings")
                                account: nitorelLink
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                            UI.DailyPane {
                                id: dailyPane
                                onSetupRequested: page => root.openSettings(page)
                                panelKey: "daily"
                                visible: root.panelVisible(panelKey)
                                Layout.row: 1
                                Layout.column: 0
                                baseBackground: root.appBackground
                                foreground: root.appForeground
                                accent: root.appAccent
                                inset: layoutState.compact ? 8 : 12
                                rowSpacing: layoutState.compact ? 4 : 7
                                headerSize: layoutState.fontSize
                                expanded: root.route !== "home"
                                onExpandRequested: root.openPane(panelKey)
                                caption: strings.t("Daily note")
                                account: nitorelLink
                                active: root.opened && root.panelVisible(panelKey)
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                            }
                        }
                    }
                }
            }
        }
    }
}
