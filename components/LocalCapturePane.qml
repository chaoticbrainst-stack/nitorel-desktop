import QtQuick
import Quickshell.Io

CapturePane {
    id: pane
    property string vaultPath: ""
    property string sentDraft: ""
    signal saved()
    available: vaultPath.length > 0
    detail: available ? "Local Markdown inbox · Nitorel Desktop/" : "Configure Obsidian first"
    onSubmitted: function(body) {
        if (busy || !available) return
        sentDraft = body
        busy = true
        writer.command = ["python3", decodeURIComponent(Qt.resolvedUrl("../providers/vault.py").toString().replace(/^file:\/\//,"")), vaultPath, "capture", body]
        writer.running = true
    }
    Process {
        id: writer
        stdout: StdioCollector { id: output }
        onExited: function(code, status) {
            pane.busy = false
            try {
                const result = JSON.parse(output.text)
                if (code !== 0 || !result.ok) {
                    pane.detail = result.error || "Capture failed; draft retained"
                    return
                }
                pane.confirmSaved(pane.sentDraft)
                pane.detail = "Saved · " + result.path
                pane.saved()
            } catch(e) {
                pane.detail = "Capture failed; draft retained"
            }
        }
    }
}
