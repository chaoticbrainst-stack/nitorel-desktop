import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: settings
    property string taskProvider: ""
    property string accountStatus: ""
    property var moduleList: []
    property var panelVisible
    property bool firstRun: false
    property int page: 0
    property string feedback: ""
    property string vaultPath: ""
    property string dailyFolder: ""
    property string dailyFormat: "yyyy-MM-dd"
    property var nitorelCapabilities: ({})
    property var panelWeights: ({})
    property var preferences: ({})
    signal appearanceChanged(string theme, bool compact, int fontSize)
    signal importedPreferences(var values)
    signal nitorelAuthorize(string service)
    signal movePanel(string key, int delta)
    signal changeWeight(string key, int weight)
    property string commandShortcut: "Ctrl+K"
    signal taskProviderSelected(string name)
    signal nitorelConnect
    signal nitorelDisconnect
    signal vaultConfigure(string path, string folder, string format)
    signal calendarUpdated
    signal hermesUpdated
    signal togglePanel(string key, bool visible)
    signal shortcutChangedByUser(string sequence)
    signal onboardingFinished

    function begin() {
        firstRun = true;
        page = 0;
        open();
    }

    modal: true
    standardButtons: Dialog.NoButton
    width: Math.min(parent.width - 28, 710)
    height: Math.min(parent.height - 28, 620)
    title: firstRun ? qsTr("Set up Nitorel Desktop") : qsTr("Settings")
    onOpened: {
        feedback = "";
        vaultInput.text = vaultPath;
        dailyFolderInput.text = dailyFolder;
        dailyFormatInput.text = dailyFormat;
        platform.request("get", {});
    }
    onClosed: if (firstRun) {
        firstRun = false;
        onboardingFinished();
    }

    ProviderProcess {
        id: platform
        adapter: "workspace.py"
        onFinished: (op, result) => {
            if (!result.ok) {
                settings.feedback = result.error;
                return;
            }
            if (op === "get" || op === "set") {
                workspaceNumber.value = result.workspace;
                autoStart.checked = result.autostart;
                if (op === "set")
                    settings.feedback = qsTr("Workspace preferences saved");
            } else if (op === "import") {
                settings.importedPreferences(result.preferences);
                settings.feedback = qsTr("Layout imported");
            } else if (op === "export") {
                settings.feedback = qsTr("Layout exported");
            } else if (op === "diagnose") {
                const missing = Object.keys(result.tools).filter(name => !result.tools[name]);
                diagnosis.text = (result.compositor ? qsTr("Hyprland reachable") : qsTr("Hyprland unavailable")) + (missing.length ? "\n" + qsTr("Missing: %1").arg(missing.join(", ")) : "");
            }
        }
    }
    ProviderProcess {
        id: credentials
        property string selectedProvider: ""
        onFinished: (operation, result) => {
            settings.feedback = result.ok ? (operation === "disconnect" ? qsTr("Disconnected") : qsTr("Connection verified")) : result.error;
            if (!result.ok)
                return;
            if (adapter === "tasks.py" && operation === "connect")
                settings.taskProviderSelected("todoist");
            if (adapter === "tasks.py" && operation === "disconnect" && settings.taskProvider === "todoist")
                settings.taskProviderSelected("");
            if (adapter === "calendar_provider.py")
                settings.calendarUpdated();
            if (adapter === "hermes.py")
                settings.hermesUpdated();
        }
    }
    function credentialAction(adapter, op, data, args) {
        if (credentials.busy)
            return;
        credentials.adapter = adapter;
        credentials.timeout = op === "connect" && data.provider === "google" ? 210000 : 60000;
        feedback = qsTr("Working…");
        credentials.request(op, data, args);
    }

    ColumnLayout {
        anchors.fill: parent
        TabBar {
            id: tabs
            Layout.fillWidth: true
            currentIndex: settings.page
            onCurrentIndexChanged: settings.page = currentIndex
            Repeater {
                model: [qsTr("Tasks"), qsTr("Calendar"), qsTr("Nitorel"), qsTr("Obsidian"), qsTr("Hermes"), qsTr("Workspace"), qsTr("Appearance"), qsTr("Data")]
                TabButton {
                    required property string modelData
                    text: modelData
                }
            }
        }
        StackLayout {
            currentIndex: settings.page
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                Label {
                    text: qsTr("Active task provider")
                    font.bold: true
                }
                WorkspaceSelect {
                    model: [
                        {
                            name: qsTr("None"),
                            id: ""
                        },
                        {
                            name: "TickTick",
                            id: "ticktick"
                        },
                        {
                            name: "Todoist",
                            id: "todoist"
                        }
                    ]
                    textRole: "name"
                    valueRole: "id"
                    currentIndex: Math.max(0, model.findIndex(item => item.id === settings.taskProvider))
                    onActivated: settings.taskProviderSelected(currentValue)
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("TickTick uses the configured TickTick CLI on this computer. Todoist uses an API token from Settings → Integrations → Developer.")
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    WorkspaceField {
                        id: todoistToken
                        Layout.fillWidth: true
                        placeholderText: qsTr("Todoist API token")
                        echoMode: TextInput.Password
                    }
                    WorkspaceButton {
                        text: qsTr("Connect Todoist")
                        enabled: !credentials.busy && todoistToken.text.length > 0
                        onClicked: {
                            settings.credentialAction("tasks.py", "connect", {
                                token: todoistToken.text
                            }, ["todoist", "connect"]);
                            todoistToken.clear();
                        }
                    }
                    WorkspaceButton {
                        text: qsTr("Disconnect Todoist")
                        enabled: !credentials.busy
                        onClicked: settings.credentialAction("tasks.py", "disconnect", {}, ["todoist", "disconnect"])
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                Label {
                    text: qsTr("Google Calendar")
                    font.bold: true
                }
                WorkspaceEditor {
                    id: googleClient
                    Layout.fillWidth: true
                    Layout.preferredHeight: 72
                    placeholderText: qsTr("Paste Google OAuth Desktop client JSON")
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                }
                RowLayout {
                    WorkspaceButton {
                        text: qsTr("Connect Google")
                        enabled: !credentials.busy && googleClient.text.length > 0
                        onClicked: {
                            try {
                                const configuration = JSON.parse(googleClient.text);
                                settings.credentialAction("calendar_provider.py", "connect", {
                                    provider: "google",
                                    configuration: configuration
                                });
                                googleClient.clear();
                            } catch (error) {
                                settings.feedback = qsTr("The OAuth client JSON is invalid");
                            }
                        }
                    }
                    WorkspaceButton {
                        text: qsTr("Disconnect Google")
                        enabled: !credentials.busy
                        onClicked: settings.credentialAction("calendar_provider.py", "disconnect", {
                            provider: "google"
                        })
                    }
                }
                Label {
                    text: qsTr("Apple iCloud Calendar")
                    font.bold: true
                }
                RowLayout {
                    WorkspaceField {
                        id: appleUser
                        Layout.fillWidth: true
                        placeholderText: qsTr("Apple Account email")
                    }
                    WorkspaceField {
                        id: applePassword
                        Layout.fillWidth: true
                        placeholderText: qsTr("App-specific password")
                        echoMode: TextInput.Password
                    }
                }
                RowLayout {
                    WorkspaceButton {
                        text: qsTr("Connect iCloud")
                        enabled: !credentials.busy && appleUser.text.length > 0 && applePassword.text.length > 0
                        onClicked: {
                            settings.credentialAction("calendar_provider.py", "connect", {
                                provider: "icloud",
                                username: appleUser.text,
                                password: applePassword.text
                            });
                            applePassword.clear();
                        }
                    }
                    WorkspaceButton {
                        text: qsTr("Disconnect iCloud")
                        enabled: !credentials.busy
                        onClicked: settings.credentialAction("calendar_provider.py", "disconnect", {
                            provider: "icloud"
                        })
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                Label {
                    text: qsTr("Nitorel account")
                    font.bold: true
                }
                Label {
                    text: settings.accountStatus
                    textFormat: Text.PlainText
                }
                WorkspaceButton {
                    visible: settings.nitorelCapabilities.habitWriteOffered === true && !settings.nitorelCapabilities.habitWrite
                    text: qsTr("Authorize Habit changes")
                    onClicked: settings.nitorelAuthorize("habit")
                }
                WorkspaceButton {
                    visible: settings.nitorelCapabilities.dumpWriteOffered === true && !settings.nitorelCapabilities.dumpWrite
                    text: qsTr("Authorize Dump capture")
                    onClicked: settings.nitorelAuthorize("dump")
                }
                RowLayout {
                    WorkspaceButton {
                        text: qsTr("Connect Nitorel")
                        onClicked: settings.nitorelConnect()
                    }
                    WorkspaceButton {
                        text: qsTr("Disconnect")
                        onClicked: settings.nitorelDisconnect()
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                Label {
                    text: qsTr("Obsidian vault")
                    font.bold: true
                }
                WorkspaceField {
                    id: vaultInput
                    Layout.fillWidth: true
                    placeholderText: qsTr("Absolute vault folder")
                }
                WorkspaceField {
                    id: dailyFolderInput
                    Layout.fillWidth: true
                    placeholderText: qsTr("Daily note folder, relative to the vault")
                }
                WorkspaceField {
                    id: dailyFormatInput
                    Layout.fillWidth: true
                    placeholderText: "yyyy-MM-dd"
                }
                Label {
                    text: qsTr("Date tokens: yyyy, MM, dd. Use filename characters and spaces.")
                }
                WorkspaceButton {
                    text: qsTr("Save vault settings")
                    enabled: vaultInput.text.trim().length > 0
                    onClicked: settings.vaultConfigure(vaultInput.text, dailyFolderInput.text, dailyFormatInput.text)
                }
                Item {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                Label {
                    text: qsTr("Local Hermes gateway")
                    font.bold: true
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Use the API port and key from your existing Hermes gateway. The key is stored in the Linux keyring.")
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    WorkspaceField {
                        id: hermesPort
                        text: "8642"
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: IntValidator {
                            bottom: 1
                            top: 65535
                        }
                    }
                    WorkspaceField {
                        id: hermesKey
                        Layout.fillWidth: true
                        placeholderText: qsTr("Hermes gateway API key")
                        echoMode: TextInput.Password
                    }
                }
                RowLayout {
                    WorkspaceButton {
                        text: qsTr("Connect Hermes")
                        enabled: !credentials.busy && hermesPort.acceptableInput && hermesKey.text.length > 0
                        onClicked: {
                            settings.credentialAction("hermes.py", "connect", {
                                port: Number(hermesPort.text),
                                key: hermesKey.text
                            });
                            hermesKey.clear();
                        }
                    }
                    WorkspaceButton {
                        text: qsTr("Disconnect")
                        enabled: !credentials.busy
                        onClicked: settings.credentialAction("hermes.py", "disconnect", {})
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                RowLayout {
                    Label {
                        text: qsTr("Workspace")
                    }
                    SpinBox {
                        id: workspaceNumber
                        from: 1
                        to: 99
                        value: 9
                        editable: true
                    }
                    CheckBox {
                        id: autoStart
                        text: qsTr("Start at login")
                    }
                    WorkspaceButton {
                        text: qsTr("Save workspace")
                        enabled: !platform.busy
                        onClicked: platform.request("set", {
                            workspace: workspaceNumber.value,
                            autostart: autoStart.checked
                        })
                    }
                }
                Label {
                    text: qsTr("Layout")
                    font.bold: true
                }
                Repeater {
                    model: settings.moduleList
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        CheckBox {
                            Layout.fillWidth: true
                            text: modelData.caption
                            checked: settings.panelVisible ? settings.panelVisible(modelData.panelKey) : true
                            onToggled: settings.togglePanel(modelData.panelKey, checked)
                        }
                        WorkspaceButton {
                            text: "↑"
                            Accessible.name: qsTr("Move up")
                            onClicked: settings.movePanel(modelData.panelKey, -1)
                        }
                        WorkspaceButton {
                            text: "↓"
                            Accessible.name: qsTr("Move down")
                            onClicked: settings.movePanel(modelData.panelKey, 1)
                        }
                        SpinBox {
                            from: 1
                            to: 6
                            value: settings.panelWeights[modelData.panelKey] || (modelData.panelKey === "calendar" ? 3 : 1)
                            Accessible.name: qsTr("Panel height")
                            onValueModified: settings.changeWeight(modelData.panelKey, value)
                        }
                    }
                }
                Label {
                    text: qsTr("Command palette shortcut")
                    font.bold: true
                }
                RowLayout {
                    WorkspaceField {
                        id: shortcut
                        text: settings.commandShortcut
                        placeholderText: "Ctrl+K"
                    }
                    WorkspaceButton {
                        text: qsTr("Apply")
                        enabled: shortcut.text.trim().length > 0
                        onClicked: settings.shortcutChangedByUser(shortcut.text.trim())
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
            }
            ColumnLayout {
                Label {
                    text: qsTr("Theme")
                    font.bold: true
                }
                WorkspaceSelect {
                    id: themeSelection
                    model: [
                        {
                            id: "system",
                            name: qsTr("Follow Omarchy")
                        },
                        {
                            id: "light",
                            name: qsTr("Light")
                        },
                        {
                            id: "dark",
                            name: qsTr("Dark")
                        }
                    ]
                    textRole: "name"
                    valueRole: "id"
                    currentIndex: Math.max(0, model.findIndex(item => item.id === settings.preferences.theme))
                    onActivated: settings.appearanceChanged(currentValue, compactSwitch.checked, headerSize.value)
                }
                CheckBox {
                    id: compactSwitch
                    text: qsTr("Compact spacing")
                    checked: settings.preferences.compact === true
                    onToggled: settings.appearanceChanged(themeSelection.currentValue, checked, headerSize.value)
                }
                RowLayout {
                    Label {
                        text: qsTr("Panel heading size")
                    }
                    SpinBox {
                        id: headerSize
                        from: 12
                        to: 21
                        value: settings.preferences.fontSize || 15
                        onValueModified: settings.appearanceChanged(themeSelection.currentValue, compactSwitch.checked, value)
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
            }
            ColumnLayout {
                Label {
                    text: qsTr("Layout backup")
                    font.bold: true
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Back up layout and appearance preferences. Account credentials and data stay on this computer or with their providers.")
                    wrapMode: Text.WordWrap
                }
                WorkspaceField {
                    id: layoutPath
                    Layout.fillWidth: true
                    placeholderText: qsTr("Absolute path to a layout JSON file")
                }
                RowLayout {
                    WorkspaceButton {
                        text: qsTr("Export")
                        enabled: layoutPath.text.length > 0 && !platform.busy
                        onClicked: platform.request("export", {
                            path: layoutPath.text.trim(),
                            preferences: settings.preferences
                        })
                    }
                    WorkspaceButton {
                        text: qsTr("Import")
                        enabled: layoutPath.text.length > 0 && !platform.busy
                        onClicked: platform.request("import", {
                            path: layoutPath.text.trim()
                        })
                    }
                }
                Label {
                    text: qsTr("Diagnostics")
                    font.bold: true
                }
                WorkspaceButton {
                    text: qsTr("Check local environment")
                    enabled: !platform.busy
                    onClicked: platform.request("diagnose", {})
                }
                Label {
                    id: diagnosis
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
                Item {
                    Layout.fillHeight: true
                }
            }
        }
        Label {
            visible: settings.feedback !== ""
            Layout.fillWidth: true
            text: settings.feedback
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
        }
        RowLayout {
            Layout.fillWidth: true
            Item {
                Layout.fillWidth: true
            }
            WorkspaceButton {
                visible: settings.firstRun && settings.page < tabs.count - 1
                text: qsTr("Next")
                onClicked: settings.page++
            }
            WorkspaceButton {
                text: settings.firstRun ? qsTr("Finish setup") : qsTr("Done")
                onClicked: settings.close()
            }
        }
    }
}
