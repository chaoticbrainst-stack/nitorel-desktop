import QtQuick

Item {
    id: link
    visible: false
    property bool active: false
    property bool connected: false
    property bool busy: provider.busy
    property string message: qsTr("Connect Nitorel in Settings")
    property var capabilities: ({})
    property string accountName: ""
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
                    link.message = qsTr("Connected as %1").arg(link.accountName);
                    link.connected = true;
                    link.accountChanged();
                } else if (result.ok || operation === "account") {
                    link.capabilities = ({});
                    link.connected = false;
                    link.message = result.ok ? qsTr("Nitorel disconnected") : result.error;
                    link.accountChanged();
                } else
                    link.message = result.error;
            }
            link.finished(operation, result);
        }
    }
}
