# Development build verification

Baseline `e476386`. Work in `feat/desktop-product`. Related backend repositories were inspected. Desktop is the only repository changed. No release or deployment was performed.

## Observed

- 30 Python tests passed. Coverage includes Todoist pagination and command replay, calendar time boundaries and conditional writes, CalDAV endpoint confinement, Nitorel scope handling, Hermes streaming, workspace preferences, and vault path and revision validation.
- Quickshell 0.3.2 offscreen loaded the actual QML. The smoke test exercised first-run visibility, dashboard restoration, module focus and ordering, a fixture event, and Markdown file and daily note reads against an isolated vault. The dashboard capture renders at 1920 × 1040 using synthetic provider records.
- The Omarchy manifest validated. An isolated installer test with simulated shell IPC verified the happy path, failed activation recovery and explicit rollback. A staged failure preserved the previous installation.
- The installed TickTick CLI reported version 0.1.16. Its local help exposes description, parent task, recurrence, status and move operations.
- The installed Hermes source was checked for session APIs, streamed events, cancellation and one-time approvals. The local gateway HTTP listener could not be probed from this sandbox. The gateway API flags checked in the local `.env` were absent.

## Measurements

Three offscreen runs with fixture providers reached data-ready in 740–742 ms after the QML open call. The full process plus smoke sequence took 1.93–1.95 s. Peak RSS reported by the test launcher for the largest child was 164.4 MiB. Filename search across 10,000 generated Markdown files took 13.4 ms median over five searches. These measurements cover the fixture runtime. Live startup, warm reopen, steady-state CPU/RAM, rendering and service latency still need measurement on Hyprland.

## Open production gates

| Area | Required verification or implementation |
| --- | --- |
| Omarchy | The session denied access to Hyprland and Wayland sockets. Run the staged build on a real compositor, confirm one tiled instance on workspace 9 or the chosen workspace, inspect the bar, and test startup and window restoration. |
| Tasks | Run CRUD and provider switching against authorized TickTick and Todoist accounts. Provider choice is local. The implementation never transfers tasks across providers. |
| Calendar | Use a Google OAuth desktop client and an iCloud app-specific password for real discovery and CRUD. Verify event creation, recurrence expansion, permissions and server revisions. Existing shared or recurring CalDAV event editing is deferred to iCloud; recurring instances are read-only in this desktop build. |
| Habit | The server source advertises `list_habits`. The write tool and scoped OAuth permission were not verified as deployed. Live check-in, undo and web parity require the server contract in [MCP integration](MCP-INTEGRATION.md). |
| Dump | The existing routes use browser session and Origin checks. Native authenticated inbox and capture endpoints have not been integrated into the deployed Worker. Desktop keeps capture disabled until the proper tools and permission are advertised. |
| Obsidian | The fixture suite exercised real file I/O. Validate filesystem watcher behavior with Obsidian and Obsidian Sync on the target session. |
| Hermes | Connect to an enabled local authenticated gateway and exercise a real turn, session history, cancellation and a controlled approval. |

## Provider references

- [Todoist API v1](https://developer.todoist.com/api/v1/)
- [Google OAuth for desktop apps](https://developers.google.com/identity/protocols/oauth2/native-app)
- [Google Calendar API](https://developers.google.com/workspace/calendar/api/guides/create-events)
- [Apple app-specific passwords](https://support.apple.com/en-us/102654)
- [Hermes API server](https://hermes-agent.nousresearch.com/docs/user-guide/features/api-server)
