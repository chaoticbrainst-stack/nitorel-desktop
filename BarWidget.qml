import QtQuick
import qs.Commons
import qs.Ui

// Bar button: left click opens Nitorel Desktop on its workspace and switches there;
// right click shows or hides the window without changing workspace.
BarWidget {
    id: root
    moduleName: "com.nitorel.desktop"

    readonly property string workspaceScript: decodeURIComponent(Qt.resolvedUrl("scripts/workspace.sh").toString().replace(/^file:\/\//, ""))
    Translations {
        id: strings
        directory: Qt.resolvedUrl("i18n")
    }

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    BarIconButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: ""
        tooltipText: strings.t("Nitorel Desktop · click to open, right-click to show or hide")
        onPressed: function (mouseButton) {
            if (mouseButton === Qt.RightButton)
                Util.execArgv(["omarchy-shell", "shell", "toggle", "com.nitorel.desktop", "{}"]);
            else
                Util.execArgv(["bash", root.workspaceScript, "--focus"]);
        }
    }
}
