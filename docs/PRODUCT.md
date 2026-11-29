# Nitorel Desktop

Nitorel Desktop is a single native Quickshell workspace within Omarchy. It retains the shell, the desktop bar and normal workspace switching. It stores only local preferences and working drafts. Provider data stays in the systems that own it.

## Workspace

| Module | Source of truth |
| --- | --- |
| Tasks | TickTick through its CLI |
| Calendar | Google Calendar and iCloud CalDAV, with dated tasks shown as a separate layer |
| Habit | Nitorel Habit through the Nitorel account and advertised MCP tools |
| Dump | Nitorel Brain Dump through the Nitorel account and advertised MCP tools |
| Planner | Nitorel Planner (day.nitorel.com), read-only |
| Daily Note | One note per day in Nitorel Marks, kept in the Marks inbox |
| Marks | Nitorel Marks bookmarks: inbox, read later, favorites and collections |

Connections are independent and optional. The workspace includes provider settings, a command palette, panel visibility and order, resizing and focus views.

Quickshell hosts the interface. Python subprocesses normalize read and mutation responses. Account secrets use Secret Service. Provider failures retain the active editor or capture draft. Nitorel writes carry an operation ID for safe retries, and daily note saves compare the last known revision. Calendar updates use provider revisions when available.

A production release requires verification on the live compositor, authenticated CRUD with test accounts, source-system confirmation for Habit, Dump, Marks and the daily note, and the installer and rollback lifecycle on the target machine. See [Verification](VERIFICATION.md).
