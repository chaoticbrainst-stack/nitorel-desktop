# Desktop architecture

Keep the existing Quickshell entry point. Omarchy injects its shell lifecycle into one FloatingWindow, and the plugin uses the same theme tokens and compositor as the existing desktop. Panel layout, keyboard commands and settings live in QML. User-selected modules can operate independently.

Each provider runs in a Python subprocess. Private payloads travel over stdin. The task and calendar adapters expose normalized records, and the interface enables actions using provider capabilities. Todoist and TickTick are alternatives for tasks. Google Calendar and iCloud can coexist. Dated tasks are rendered as tasks without creating calendar records.

Personal records remain in the provider or the configured Obsidian vault. The app stores only preferences. Credentials are held by Linux Secret Service. Write calls require acknowledgement from the provider. Retryable Todoist creates use Sync command UUIDs. Calendar writes use an event ID or an ETag. Vault writes compare the expected content revision, serialize app-local writers and replace the file atomically. File watching flags outside edits while an editor holds a draft.

Nitorel uses the existing OAuth and MCP services. The default connection is read-only. The client gates Habit and Dump writes on server-advertised tools and returned scopes. No direct R2 credentials or browser session replay are involved.

Hermes owns its sessions, model selection, tools and approvals. Nitorel talks to the authenticated loopback gateway. Approval controls send only the displayed run's exact one-time allow or deny decision and leave policy enforcement to Hermes.

Installation stages the new plugin, preserves the previous directory as a backup and restores it on failed activation. The runtime workspace rule is scoped to the Nitorel window. Optional startup is managed through a Nitorel-owned XDG autostart entry.

See [verification and remaining release gates](VERIFICATION.md).
