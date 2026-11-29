# Changelog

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
