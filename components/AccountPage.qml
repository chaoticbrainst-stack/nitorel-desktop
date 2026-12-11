import QtQuick
import qs.Commons as Commons
import QtQuick.Controls
import QtQuick.Layouts

// Hesabım: the connected Nitorel account, what each app may do, and sign-out.
PanelFrame {
    id: page
    required property var account
    signal authorize(string service)
    signal connectRequested
    signal signOutRequested
    busy: account.busy
    detail: account.message

    readonly property var services: [
        {
            key: "habit",
            name: "Habit",
            offered: account.capabilities.habitWriteOffered === true,
            read: account.capabilities.habitRead === true,
            write: account.capabilities.habitWrite === true
        },
        {
            key: "dump",
            name: "Dump",
            offered: account.capabilities.dumpOffered === true,
            read: account.capabilities.dumpRead === true,
            write: account.capabilities.dumpWrite === true
        },
        {
            key: "marks",
            name: "Marks",
            offered: account.capabilities.marksOffered === true,
            read: account.capabilities.marksRead === true,
            write: account.capabilities.marksWrite === true
        },
        {
            key: "",
            name: "Day",
            offered: account.capabilities.plannerRead === true,
            read: account.capabilities.plannerRead === true,
            write: false
        }
    ]
    function access(service) {
        if (!service.offered)
            return strings.t("Not available on the server yet");
        if (service.read && service.write)
            return strings.t("Read and change");
        if (service.read)
            return service.key === "" ? strings.t("Read only") : strings.t("Read only · changes not authorized");
        if (service.write)
            return strings.t("Change only · reading not authorized");
        return strings.t("Not authorized");
    }

    ScrollView {
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        ColumnLayout {
            width: Math.min(parent.width, 640)
            spacing: 14
            RowLayout {
                Layout.topMargin: 6
                spacing: 14
                Avatar {
                    size: 56
                    name: page.account.profile.name || ""
                    accent: page.accent
                    background: page.baseBackground
                }
                ColumnLayout {
                    spacing: 2
                    Text {
                        text: page.account.connected ? (page.account.profile.name || "Nitorel") : page.strings.t("Not connected")
                        textFormat: Text.PlainText
                        color: page.foreground
                        font.pixelSize: 18
                        font.bold: true
                    }
                    Text {
                        visible: page.account.connected && (page.account.profile.email || "") !== ""
                        text: page.account.profile.email || ""
                        textFormat: Text.PlainText
                        color: page.muted
                        font.pixelSize: 12
                    }
                    Rectangle {
                        visible: page.account.connected
                        Layout.topMargin: 4
                        implicitWidth: plan.implicitWidth + 14
                        implicitHeight: plan.implicitHeight + 6
                        radius: height / 2
                        color: page.account.profile.pro ? Qt.alpha(page.accent, 0.2) : page.elevated
                        Text {
                            id: plan
                            anchors.centerIn: parent
                            text: page.account.profile.pro ? "Nitorel Pro" : page.strings.t("Free plan")
                            textFormat: Text.PlainText
                            color: page.account.profile.pro ? page.accent : page.muted
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }
                }
            }
            Text {
                visible: !page.account.connected
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: page.strings.t("Sign in with your Nitorel account to use Habit, Dump, Day and Marks here.")
                textFormat: Text.PlainText
                color: page.muted
                font.pixelSize: 12
            }
            WorkspaceButton {
                visible: !page.account.connected
                primary: true
                enabled: !page.account.busy
                text: page.strings.t("Connect Nitorel")
                onClicked: page.connectRequested()
            }
            Text {
                visible: page.account.connected
                text: page.strings.t("App permissions")
                textFormat: Text.PlainText
                color: page.muted
                font.pixelSize: 11
                font.bold: true
            }
            Repeater {
                model: page.account.connected ? page.services : []
                Rectangle {
                    id: serviceRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 46
                    radius: 6
                    color: page.elevated
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 10
                        Text {
                            Layout.preferredWidth: 90
                            text: "Nitorel" + serviceRow.modelData.name.toLowerCase()
                            textFormat: Text.PlainText
                            color: page.foreground
                            font.pixelSize: 13
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: page.access(serviceRow.modelData)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: serviceRow.modelData.read || serviceRow.modelData.write ? page.foreground : page.muted
                            font.pixelSize: 12
                        }
                        WorkspaceButton {
                            visible: serviceRow.modelData.key !== "" && serviceRow.modelData.offered && !(serviceRow.modelData.read && serviceRow.modelData.write)
                            primary: true
                            enabled: !page.account.busy
                            text: page.strings.t("Authorize")
                            onClicked: page.authorize(serviceRow.modelData.key)
                        }
                    }
                }
            }
            Text {
                visible: page.account.connected
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: page.strings.t("Authorizing opens auth.nitorel.com once in your browser to grant the permission. Your sign-in stays in the desktop keyring.")
                textFormat: Text.PlainText
                color: page.muted
                font.pixelSize: 11
            }
            WorkspaceButton {
                visible: page.account.connected
                Layout.topMargin: 6
                danger: true
                enabled: !page.account.busy
                text: page.strings.t("Sign out")
                onClicked: page.signOutRequested()
            }
        }
    }
}
