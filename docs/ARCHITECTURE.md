# Desktop architecture

Keep the existing Quickshell entry point. Omarchy injects its shell lifecycle into one FloatingWindow, and the plugin uses the same theme tokens and compositor as the existing desktop. Panel layout, keyboard commands and settings live in QML. User-selected modules can operate independently.

Each provider runs in a Python subprocess. Private payloads travel over stdin. The task and calendar adapters expose normalized records, and the interface enables actions using provider capabilities. TickTick provides tasks. Google Calendar and iCloud can coexist. Dated tasks are rendered as tasks without creating calendar records.

Personal records remain in the provider. The app stores only preferences and keeps bookmarks and notes in memory. Credentials are held by Linux Secret Service. Write calls require acknowledgement from the provider. Calendar writes use an event ID or an ETag. Nitorel writes carry an operation ID, and the daily note saves only over the revision it loaded.

Nitorel uses the existing OAuth and MCP services. The default connection is read-only. The client gates Habit, Dump, Marks and daily note access on server-advertised tools and returned scopes. Planner is read-only. See [the account contract](MCP-INTEGRATION.md). No direct R2 credentials or browser session replay are involved.

Installation stages the new plugin, preserves the previous directory as a backup and restores it on failed activation. The runtime workspace rule is scoped to the Nitorel window. Optional startup is managed through a Nitorel-owned XDG autostart entry.

See [verification and remaining release gates](VERIFICATION.md).
