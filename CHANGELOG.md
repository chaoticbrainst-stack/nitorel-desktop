# Changelog

## 0.5.0 · Unreleased · Nitorel One

- New Nitorel One shell: a top bar with the Nitorel logo, Nitoreldump, Nitorelhabit, Nitorelday, Nitorelmarks and Nitorelcontour, and a profile button. Each app button opens that app's page inside the window; nothing opens a browser. `Alt+1`…`Alt+5` open the apps, `Alt+0` or `Escape` returns home.
- The home follows the One layout: Habit and Day on the left, the calendar and Marks in the middle, Dump on the right. Every card has **Open →** for its page.
- The calendar card is a Monday–Sunday strip with each day's load and the chosen day's events and dated TickTick tasks. Its page has the full day, week and month calendar beside TickTick.
- The Day page shows the next seven days from Nitorel Day next to the daily note.
- New Contour page: lists `.contour` and `.excalidraw` boards in a chosen folder, shows their nodes and connections, copies the context as Markdown or Mermaid, and saves it as a new Markdown file beside the board. Boards are only read; nothing is overwritten.
- The profile menu shows the account and opens Settings, My account and Sign out. Settings opens as a page below the top bar. My account shows the plan and each app's permission, with Authorize buttons for missing ones. Sign out asks first.
- Nitorelmarks page is a full library: views (Inbox, Read later, Favorites, Read, Archive, All), the nested collection tree and tags on the left, search, paging and link capture in the middle, and the selected bookmark on the right with its status, collection, tags, title and note. Edits save with **Save** or `Ctrl+S`; unsaved edits are kept when you toggle a status and block switching to another bookmark until saved or discarded. Read/Archive views, tags, paging and content edits turn on when the Nitorel server advertises them (nitorelmarks #87, nitorel #530).
- Dump now says it needs authorization (with a Set up button) when the server offers Dump but the permission was not granted, instead of calling it unavailable.

## 0.4.0 · Unreleased

- Nitorel-focused module set: TickTick, Google and iCloud calendars, Nitorel Planner, Habit, Dump, Marks and a daily note.
- Added Nitorel Marks: inbox, read later, favorites, collections and search; add a link to the inbox; mark items done, read or read later.
- The daily note is now stored in Nitorel Marks, one note per day in the Marks inbox. You can open earlier days. If the note changes in Marks while a draft is open, the draft is kept and you choose which copy to keep.
- Added Nitorel Planner: the next seven days from day.nitorel.com, read-only.
- Removed Obsidian, Todoist and Hermes. Saved layouts from earlier versions are adapted automatically.
- Requires the Nitorel Marks MCP tools and `marks:read` / `marks:write` permissions on the server; Settings › Nitorel offers the authorization once they are available.

## 0.3.0

- Installs with `omarchy plugin add` from the repository root and adds an optional bar button that opens the workspace and switches to it. Right-click shows or hides the window. `scripts/workspace.sh --focus` gives the same action for a keybinding.
- Follows the Omarchy language live through `i18n/` catalogs, with English and Turkish. Dates use the selected language's locale, counts use plural rules, and right-to-left languages mirror the layout.
- Animations respect Omarchy's animation setting.
- Panels that are not connected show a **Set up** button that opens the matching Settings page.
- Refreshed the interface across all panels: lighter controls, status beside each panel title, a shared activity line, a priority ring and hover actions for tasks, a habit check-in toggle, a compact calendar day rail and month grid, note names with folders in Obsidian, chat bubbles in Hermes, and a single toolbar for the daily note.
- Dump browses the Inbox and every list, captures into a chosen list with tag suggestions, and refreshes the target list after an acknowledged save. Dump and Habit load in parallel with the account check and keep their data when the window reopens.
- Provider text renders as plain text in every list, menu and drop-down. A static test enforces it, together with catalog completeness and placeholders.
- Fixed command palette items that did nothing when clicked.
- Removed unused capture and tile components.

## 0.2.0

- Added provider selection for TickTick and Todoist and a Calendar surface with Google Calendar and iCloud CalDAV adapters.
- Added onboarding, centralized settings, a command palette, layout persistence, and shared Omarchy-themed controls.
- Added vault editing and preview improvements and a streaming Hermes gateway client.
- Added package validation, automatic activation recovery, and local rollback.

## MVP prototype
- Approved product scope and conceptual workspace layout.
- Established design-first roadmap and technical validation gates.
- No installable version yet.
