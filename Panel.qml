import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import qs.Commons as Commons
import Quickshell
import "components" as UI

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
    property string focusedPanel: ""
    readonly property var panels: [taskPane, habitPane, dumpPane, calendarPane, plannerPane, dailyPane, marksPane]

    readonly property color appBackground: layoutState.theme === "light" ? "#f6f4ef" : layoutState.theme === "dark" ? "#1b1e22" : Commons.Color.background
    readonly property color appForeground: layoutState.theme === "light" ? "#292934" : layoutState.theme === "dark" ? "#e8e9ec" : Commons.Color.foreground
    readonly property color appAccent: layoutState.theme === "light" ? "#405e75" : layoutState.theme === "dark" ? "#a1c3df" : Commons.Color.accent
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
    readonly property var moduleGroups: [["tasks", "habit", "dump"], ["calendar", "planner"], ["daily", "marks"]]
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
    readonly property var panelWeights: JSON.parse(layoutState.weights)
    function rowFor(key) {
        const group = moduleGroups.find(group => group.includes(key));
        const arranged = panelOrder.filter(item => group.includes(item));
        return arranged.indexOf(key);
    }
    function weightFor(key) {
        return panelWeights[key] || (key === "calendar" ? 3 : 1);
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
        return focusedPanel ? focusedPanel === key : !layoutState.hidden.split(",").includes(key);
    }

    function setPanelVisible(key, visible) {
        const hidden = layoutState.hidden.split(",").filter(value => value && value !== key);
        if (!visible && hidden.length < panels.length - 1)
            hidden.push(key);
        layoutState.hidden = hidden.join(",");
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
        property string order: '["tasks","habit","dump","calendar","planner","daily","marks"]'
        property string weights: "{}"
        property bool onboarded: false
        property string theme: "system"
        property bool compact: false
        property int fontSize: 15
        property string taskProvider: ""
        property string commandShortcut: "Ctrl+K"
        property int windowWidth: 1600
        property int windowHeight: 910
        property real leftRatio: 0.25
        property real centerRatio: 0.45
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
        workspaceSettings.open();
    }

    FloatingWindow {
        id: desktop
        title: "Nitorel Desktop"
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
                root.focusedPanel = "marks";
                marksPane.focusSearch();
            }
        }
        Shortcut {
            sequence: "Ctrl+Shift+N"
            enabled: root.opened
            onActivated: {
                root.focusedPanel = "dump";
                dumpPane.focusDraft();
            }
        }
        Shortcut {
            sequence: "Escape"
            enabled: root.opened && root.focusedPanel !== ""
            onActivated: root.focusedPanel = ""
        }

        Shortcut {
            sequence: layoutState.commandShortcut
            enabled: root.opened && !workspaceSettings.opened
            onActivated: commandPalette.open()
        }
        UI.WorkspaceSettings {
            id: workspaceSettings
            parent: Overlay.overlay
            palette: workspaceSurface.palette
            anchors.centerIn: parent
            taskProvider: layoutState.taskProvider
            accountStatus: nitorelLink.message
            moduleList: root.panels
            panelVisible: root.panelVisible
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
        UI.CommandPalette {
            id: commandPalette
            parent: Overlay.overlay
            palette: workspaceSurface.palette
            anchors.centerIn: parent
            commands: [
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
                    id: "open-planner",
                    label: strings.t("Open Planner")
                },
                {
                    id: "settings",
                    label: strings.t("Open settings")
                },
                {
                    id: "providers",
                    label: strings.t("Change task provider")
                },
                {
                    id: "refresh",
                    label: strings.t("Refresh connected modules")
                },
                {
                    id: "overview",
                    label: strings.t("Show overview")
                }
            ].filter(item => item.available !== false).concat(root.panels.map(panel => ({
                        id: "panel:" + panel.panelKey,
                        label: strings.t("Focus %1").arg(panel.caption)
                    })))
            onInvoke: key => {
                const panelsForAction = {
                    "create-task": "tasks",
                    "create-event": "calendar",
                    "capture": "dump",
                    "today": "calendar",
                    "marks-search": "marks",
                    "marks-add": "marks",
                    "open-daily": "daily"
                };
                if (key.startsWith("panel:"))
                    root.focusedPanel = key.slice(6);
                else if (panelsForAction[key])
                    root.focusedPanel = panelsForAction[key];
                if (key === "create-task")
                    taskPane.newTask();
                else if (key === "create-event")
                    calendarPane.openEvent(null);
                else if (key === "capture")
                    dumpPane.focusDraft();
                else if (key === "today")
                    calendarPane.cursor = new Date();
                else if (key === "marks-search")
                    marksPane.focusSearch();
                else if (key === "marks-add")
                    marksPane.focusAdd();
                else if (key === "open-planner")
                    Qt.openUrlExternally("https://day.nitorel.com");
                else if (key === "open-daily")
                    dailyPane.openToday();
                else if (key === "settings" || key === "providers") {
                    if (key === "providers")
                        workspaceSettings.page = 0;
                    workspaceSettings.open();
                } else if (key === "refresh") {
                    taskPane.refresh();
                    calendarPane.refresh();
                    nitorelLink.refresh();
                    plannerPane.refresh();
                    marksPane.refresh();
                    dailyPane.load();
                } else if (key === "overview")
                    root.focusedPanel = "";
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
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: 4
                        color: root.appAccent
                    }
                    Text {
                        textFormat: Text.PlainText
                        Layout.alignment: Qt.AlignVCenter
                        text: "Nitorel"
                        color: root.appForeground
                        font.pixelSize: 18
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        id: todayLabel
                        Layout.alignment: Qt.AlignVCenter
                        Layout.leftMargin: 6
                        text: new Date().toLocaleString(Qt.locale(Commons.I18n.formatLocale), "dddd, d MMMM")
                        color: Qt.tint(root.appBackground, Qt.alpha(root.appForeground, 0.65))
                        font.pixelSize: 13
                        Timer {
                            interval: 60000
                            running: root.opened
                            repeat: true
                            onTriggered: todayLabel.text = new Date().toLocaleString(Qt.locale(Commons.I18n.formatLocale), "dddd, d MMMM")
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    UI.WorkspaceButton {
                        subtle: true
                        text: strings.t("Commands") + "  " + layoutState.commandShortcut
                        onClicked: commandPalette.open()
                    }
                    UI.WorkspaceButton {
                        subtle: true
                        text: strings.t("Settings")
                        onClicked: workspaceSettings.open()
                    }
                    UI.NitorelLink {
                        id: nitorelLink
                        active: root.opened && (root.panelVisible("habit") || root.panelVisible("dump"))
                    }
                    UI.WorkspaceButton {
                        id: layoutButton
                        subtle: true
                        text: root.focusedPanel ? strings.t("Overview") : strings.t("Layout")
                        onClicked: root.focusedPanel ? (root.focusedPanel = "") : layoutMenu.popup()
                        Menu {
                            id: layoutMenu
                            Instantiator {
                                model: root.panels
                                delegate: MenuItem {
                                    id: layoutItem
                                    required property var modelData
                                    contentItem: Text {
                                        leftPadding: !layoutItem.mirrored && layoutItem.indicator ? layoutItem.indicator.width + layoutItem.spacing : 0
                                        rightPadding: layoutItem.mirrored && layoutItem.indicator ? layoutItem.indicator.width + layoutItem.spacing : 0
                                        text: layoutItem.text
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        verticalAlignment: Text.AlignVCenter
                                        color: layoutItem.palette.text
                                        font: layoutItem.font
                                    }
                                    text: modelData.caption
                                    checkable: true
                                    checked: root.panelVisible(modelData.panelKey)
                                    enabled: !checked || root.panels.filter(panel => root.panelVisible(panel.panelKey)).length > 1
                                    onTriggered: root.setPanelVisible(modelData.panelKey, checked)
                                }
                                onObjectAdded: (index, item) => layoutMenu.insertItem(index, item)
                                onObjectRemoved: (index, item) => layoutMenu.removeItem(item)
                            }
                            MenuSeparator {}
                            MenuItem {
                                text: strings.t("Restore default layout")
                                onTriggered: {
                                    layoutState.hidden = "";
                                    layoutState.leftRatio = 0.25;
                                    layoutState.centerRatio = 0.45;
                                    columns.applyWidths();
                                }
                            }
                        }
                    }
                    UI.WorkspaceButton {
                        subtle: true
                        text: strings.t("Close")
                        onClicked: root.requestClose()
                    }
                }
                SplitView {
                    id: columns
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    function applyWidths() {
                        left.SplitView.preferredWidth = width * layoutState.leftRatio;
                        center.SplitView.preferredWidth = width * layoutState.centerRatio;
                        right.SplitView.preferredWidth = width * (1 - layoutState.leftRatio - layoutState.centerRatio);
                    }
                    Component.onCompleted: applyWidths()
                    onWidthChanged: if (!resizing)
                        applyWidths()
                    onResizingChanged: if (!resizing && width > 0 && left.visible && center.visible && right.visible) {
                        layoutState.leftRatio = left.width / width;
                        layoutState.centerRatio = center.width / width;
                    }
                    handle: Item {
                        implicitWidth: 8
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
                        visible: root.panelVisible("tasks") || root.panelVisible("habit") || root.panelVisible("dump")
                        SplitView.minimumWidth: Math.min(230, columns.width / 3)
                        SplitView.preferredWidth: columns.width * 0.25
                        UI.TasksPane {
                            id: taskPane
                            onSetupRequested: page => root.openSettings(page)
                            panelKey: "tasks"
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
                            expanded: root.focusedPanel === panelKey
                            onExpandRequested: root.focusedPanel = expanded ? "" : panelKey
                            caption: strings.t("Tasks")
                            provider: layoutState.taskProvider === "ticktick" ? "ticktick" : ""
                            detail: strings.t("Refresh to load tasks")
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                        }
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
                            expanded: root.focusedPanel === panelKey
                            onExpandRequested: root.focusedPanel = expanded ? "" : panelKey
                            caption: strings.t("Habit")
                            detail: strings.t("Connect Nitorel in Settings")
                            account: nitorelLink
                            active: root.opened && root.panelVisible(panelKey)
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                        }
                        UI.DumpPane {
                            id: dumpPane
                            onSetupRequested: page => root.openSettings(page)
                            panelKey: "dump"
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
                            expanded: root.focusedPanel === panelKey
                            onExpandRequested: root.focusedPanel = expanded ? "" : panelKey
                            caption: strings.t("Dump")
                            detail: strings.t("Connect Nitorel in Settings")
                            account: nitorelLink
                            active: root.opened && root.panelVisible(panelKey)
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                        }
                    }
                    GridLayout {
                        id: center
                        columns: 1
                        visible: root.panelVisible("calendar") || root.panelVisible("planner")
                        SplitView.minimumWidth: Math.min(230, columns.width / 3)
                        SplitView.fillWidth: true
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
                            expanded: root.focusedPanel === panelKey
                            onExpandRequested: root.focusedPanel = expanded ? "" : panelKey
                            caption: strings.t("Calendar")
                            tasks: taskPane.tasks
                            taskProvider: taskPane.provider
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
                            expanded: root.focusedPanel === panelKey
                            onExpandRequested: root.focusedPanel = expanded ? "" : panelKey
                            caption: "Planner"
                            account: nitorelLink
                            active: root.opened && root.panelVisible(panelKey)
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                        }
                    }
                    GridLayout {
                        id: right
                        columns: 1
                        visible: root.panelVisible("daily") || root.panelVisible("marks")
                        SplitView.minimumWidth: Math.min(230, columns.width / 3)
                        SplitView.preferredWidth: columns.width * 0.30
                        UI.DailyPane {
                            id: dailyPane
                            onSetupRequested: page => root.openSettings(page)
                            panelKey: "daily"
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
                            expanded: root.focusedPanel === panelKey
                            onExpandRequested: root.focusedPanel = expanded ? "" : panelKey
                            caption: strings.t("Daily note")
                            account: nitorelLink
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
                            expanded: root.focusedPanel === panelKey
                            onExpandRequested: root.focusedPanel = expanded ? "" : panelKey
                            caption: "Marks"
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
