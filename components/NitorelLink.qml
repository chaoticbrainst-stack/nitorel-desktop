import QtQuick
import qs.Commons as Commons

Item {
    id: link
    property Commons.Translations strings: Commons.Translations {
        directory: Qt.resolvedUrl("../i18n")
    }
    visible: false
    property bool active: false
    property bool connected: false
    property bool busy: provider.busy
    property string message: strings.t("Connect Nitorel in Settings")
    property var capabilities: ({})
    property string accountName: ""
    // name, email and Nitorel Pro status from get_account; never written to disk.
    property var profile: ({})
    signal accountChanged
    signal finished(string operation, var result)

    function refresh() {
        if (active)
            request("account", {});
    }
    function request(operation, data) {
        return provider.request(operation, data);
    }
    onActiveChanged: if (active)
        refresh()
    ProviderProcess {
        id: provider
        adapter: "nitorel_mcp.py"
        timeout: 210000
        onFinished: (operation, result) => {
            if (["account", "connect", "authorize", "disconnect"].includes(operation)) {
                if (result.ok && operation !== "disconnect") {
                    link.capabilities = result.data.capabilities;
                    link.accountName = result.data.name || "Nitorel";
                    link.profile = {
                        name: result.data.name || "",
                        email: result.data.email || "",
                        pro: result.data.pro === true
                    };
                    link.message = strings.t("Connected as %1").arg(link.accountName);
                    link.connected = true;
                    link.accountChanged();
                } else if (result.ok || operation === "account") {
                    link.capabilities = ({});
                    link.profile = ({});
                    link.accountName = "";
                    link.connected = false;
                    link.message = result.ok ? strings.t("Nitorel disconnected") : strings.t(result.error);
                    link.accountChanged();
                } else
                    link.message = link.strings.t(result.error);
            }
            link.finished(operation, result);
        }
    }
}
