# Nitorel Desktop

Nitorel Desktop is a single native Quickshell workspace within Omarchy. It retains the shell, the desktop bar and normal workspace switching. It stores only local preferences and working drafts. Provider data stays in the systems that own it.

## Workspace

| Module | Source of truth |
| --- | --- |
| Tasks | One active provider, TickTick CLI or Todoist API v1 |
| Calendar | Google Calendar and iCloud CalDAV, with dated tasks shown as a separate layer |
| Habit | Nitorel Habit through the Nitorel account and advertised MCP tools |
| Dump | Nitorel Brain Dump through the Nitorel account and advertised MCP tools |
| Daily Note | The configured Obsidian vault and daily filename format |
| Obsidian | The configured vault's Markdown files |
| Hermes | The existing local Hermes gateway and its sessions |

Connections are independent and optional. The workspace includes provider settings, a command palette, panel visibility and order, resizing and focus views.

Quickshell hosts the interface. Python subprocesses normalize read and mutation responses. Account secrets use Secret Service. Provider failures retain the active editor or capture draft. Vault writes use a byte revision and an atomic replacement. Todoist creates use a Sync command UUID. Calendar updates use provider revisions when available.

A production release requires verification on the live compositor, authenticated CRUD with test accounts, source-system confirmation for Habit and Dump, and the installer and rollback lifecycle on the target machine. See [Verification](VERIFICATION.md).
