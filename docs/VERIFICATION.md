# Development build verification

Baseline `e476386`. Work in `feat/desktop-product`. Related backend repositories were inspected. Desktop is the only repository changed. No release or deployment was performed.

## Observed

- 30 Python tests passed. Coverage includes Todoist pagination and command replay, calendar time boundaries and conditional writes, CalDAV endpoint confinement, Nitorel scope handling, Hermes streaming, workspace preferences, and vault path and revision validation.
- Quickshell 0.3.2 offscreen loaded the actual QML. The smoke test exercised first-run visibility, dashboard restoration, module focus and ordering, a fixture event, and Markdown file and daily note reads against an isolated vault. The dashboard capture renders at 1920 × 1040 using synthetic provider records.
- The Omarchy manifest validated. An isolated installer test with simulated shell IPC verified the happy path, failed activation recovery and explicit rollback. A staged failure preserved the previous installation.
- The installed TickTick CLI reported version 0.1.16. Its local help exposes description, parent task, recurrence, status and move operations.
- The installed Hermes source was checked for session APIs, streamed events, cancellation and one-time approvals. The local gateway HTTP listener could not be probed from this sandbox. The gateway API flags checked in the local `.env` were absent.

## 0.4.0 Nitorel module set

- Modules: TickTick, Google and iCloud calendars, Nitorel Planner, Habit, Dump, Marks and the Marks daily note. Obsidian, Todoist and Hermes were removed; saved layouts are adapted to the new modules.
- Provider tests cover Marks listing, saving, updates, the daily note round trip and conflict, and the bounded Planner range, each checking scope and input before any request.
- The offscreen run covers Marks inbox loading with markup-shaped titles kept as data, Done removing an item from the inbox, adding a link, saving the daily note to Marks, keeping a draft on a Marks conflict and taking the Marks copy, and the Planner week. The fixture refuses any Nitorel operation it does not simulate, so the run never reaches the live service.
- Live Planner reads were confirmed through the deployed `list_planner_entries` tool. Marks and daily note tools exist only on local branches of the `nitorel` and `nitorelmarks` repositories until they are deployed; see [MCP integration](MCP-INTEGRATION.md).

## 0.3.0 plugin readiness

- `omarchy plugin validate` accepts the repository root with the `panel` and `bar-widget` entry points.
- 45 Python tests pass. `tests/test_qml_safety.py` checks that every text element declares its format, that combo boxes, menus, the command palette and settings toggles render provider text as plain text, that Markdown previews escape HTML and images, and that the English and Turkish catalogs cover every string with matching placeholders.
- The offscreen Quickshell run passes in English and with the Omarchy language set to Turkish. It covers Dump list browsing and capture and a Habit check-in against fixtures. Light, dark and Turkish captures were reviewed.
- The isolated installer test covers the bar widget and catalogs, failed activation recovery and rollback.
- On the development machine, the installed build opened as one tiled window on workspace 9.
- Not yet verified: the bar button and `--focus` keybinding on a live session, the `omarchy plugin add` flow from the public repository, language switching while the window is open, and right-to-left layout with a real right-to-left catalog.

## Measurements

Three offscreen runs with fixture providers reached data-ready in 740–742 ms after the QML open call. The full process plus smoke sequence took 1.93–1.95 s. Peak RSS reported by the test launcher for the largest child was 164.4 MiB. Filename search across 10,000 generated Markdown files took 13.4 ms median over five searches. These measurements cover the fixture runtime. Live startup, warm reopen, steady-state CPU/RAM, rendering and service latency still need measurement on Hyprland.

## Open production gates

| Area | Required verification or implementation |
| --- | --- |
| Omarchy | The session denied access to Hyprland and Wayland sockets. Run the staged build on a real compositor, confirm one tiled instance on workspace 9 or the chosen workspace, inspect the bar, and test startup and window restoration. |
| Tasks | Run CRUD and provider switching against authorized TickTick and Todoist accounts. Provider choice is local. The implementation never transfers tasks across providers. |
| Calendar | Use a Google OAuth desktop client and an iCloud app-specific password for real discovery and CRUD. Verify event creation, recurrence expansion, permissions and server revisions. Existing shared or recurring CalDAV event editing is deferred to iCloud; recurring instances are read-only in this desktop build. |
| Habit | The server source advertises `list_habits`. The write tool and scoped OAuth permission were not verified as deployed. Live check-in, undo and web parity require the server contract in [MCP integration](MCP-INTEGRATION.md). |
| Dump | The deployed `get_dump_inbox` and `capture_dump_note` tools were read from the Dump Worker source: `list` selects a list, the Inbox holds notes without a list link, and captures are idempotent per `operation_id`. A live read returned HTTP 403 in one session and later worked on the user's machine. Verify capture into a list with a test account. |
| Marks | Deploy the auth, Marks API and MCP Worker changes, grant `marks:read` and `marks:write`, then verify listing, adding a link, inbox changes and the daily note against the Marks web app. |

## Provider references

- [Todoist API v1](https://developer.todoist.com/api/v1/)
- [Google OAuth for desktop apps](https://developers.google.com/identity/protocols/oauth2/native-app)
- [Google Calendar API](https://developers.google.com/workspace/calendar/api/guides/create-events)
- [Apple app-specific passwords](https://support.apple.com/en-us/102654)
- [Hermes API server](https://hermes-agent.nousresearch.com/docs/user-guide/features/api-server)
