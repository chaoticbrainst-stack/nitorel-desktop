import QtQuick
import Quickshell.Io

Item {
    id: client
    visible: false
    property string adapter
    property string operation: ""
    property string input: ""
    property int timeout: 90000
    property bool busy: false
    signal finished(string operation, var result)

    function request(op, data, args) {
        if (busy)
            return false;
        operation = op;
        input = data === undefined ? "" : JSON.stringify(data);
        busy = true;
        process.stdinEnabled = input.length > 0;
        const path = decodeURIComponent(Qt.resolvedUrl("../providers/" + adapter).toString().replace(/^file:\/\//, ""));
        process.command = ["python3", path].concat(args || [op]);
        process.running = true;
        return true;
    }

    Process {
        id: process
        stdout: StdioCollector {
            id: stdout
        }
        onStarted: if (stdinEnabled) {
            write(client.input);
            stdinEnabled = false;
            client.input = "";
        }
        onExited: function (code) {
            if (!client.busy)
                return;
            let result;
            try {
                result = JSON.parse(stdout.text);
                result.ok = code === 0 && result.ok === true;
            } catch (error) {
                result = {
                    ok: false,
                    error: qsTr("Provider did not return a usable response")
                };
            }
            const op = client.operation;
            client.busy = false;
            client.finished(op, result);
        }
    }

    Timer {
        interval: client.timeout
        running: client.busy
        onTriggered: {
            client.busy = false;
            process.running = false;
            client.input = "";
            client.finished(client.operation, {
                ok: false,
                error: qsTr("Provider did not respond in time")
            });
        }
    }
}
