# Nitorel Desktop

A keyboard-first personal workspace for [Omarchy](https://omarchy.org). Tasks, calendar, daily note, Obsidian notes, habits, quick capture and an AI chat share one tiled window on its own workspace. The Omarchy bar, theme and workspace switching stay as they are.

Every module is optional. Connect only what you use; the rest shows a **Set up** button that opens the right Settings page. Your data stays with the service or vault that owns it. Nitorel Desktop keeps local preferences and unsaved drafts only.

| Module | Connects to |
| --- | --- |
| Tasks | TickTick (through its CLI) or Todoist (API token) |
| Calendar | Google Calendar and iCloud Calendar (CalDAV), with dated tasks as a separate layer |
| Daily note | Today's note in your Obsidian vault, using your folder and filename format |
| Obsidian | Search, preview and edit Markdown notes in your vault |
| Habit and Dump | A [Nitorel](https://nitorel.com) account, for habit check-ins and quick capture into Dump lists |
| Hermes | A local [Hermes](https://hermes-agent.nousresearch.com) gateway, for chats with streamed replies |

The interface follows the language selected under **Setup › Language** in Omarchy, live. English and Turkish are included; other languages fall back to English and can be added as one JSON file each in `i18n/`.

## Install

```bash
omarchy plugin add https://github.com/chaoticbrainst-stack/nitorel-desktop.git --enable
```

Omarchy shows a trust prompt, validates the plugin and enables it. Update later with `omarchy plugin update com.nitorel.desktop`.

## Open

- **Bar button:** after enabling, add the Nitorel Desktop widget to the bar (Omarchy asks where to place it). Click it to open the workspace and switch to it; right-click to show or hide the window.
- **Keyboard:** bind this command to a key in your Hyprland bindings. Settings › Workspace shows the exact path on your system.

  ```bash
  bash ~/.config/omarchy/plugins/com.nitorel.desktop/scripts/workspace.sh --focus
  ```

The window opens tiled on workspace 9 by default. Settings › Workspace changes the number and can start it at login.

Inside the workspace: `Ctrl+K` command palette (configurable), `Ctrl+Shift+N` quick capture to Dump, `Ctrl+Shift+F` search notes, `Escape` back to all panels, `Ctrl+Enter` saves a capture or sends a message, `Ctrl+S` saves the open note. In Dump, `Alt+1…9` picks a list.

## Connect providers

Open **Settings** (or a panel's **Set up** button). On first launch a short setup walks through the same pages.

- **TickTick** uses the TickTick CLI already signed in on this computer. **Todoist** takes an API token from Todoist › Settings › Integrations › Developer.
- **Google Calendar** needs a Google OAuth *Desktop* client JSON and signs in through your browser. **iCloud Calendar** uses your Apple Account email and an [app-specific password](https://support.apple.com/en-us/102654); it needs the Python `icalendar` module.
- **Nitorel** signs in through your browser. Habit check-ins and Dump captures ask for their own write permission.
- **Obsidian** needs the vault folder, plus the daily note folder and filename format if you use daily notes.
- **Hermes** uses the running gateway's loopback API port and key.

Tokens and passwords are stored in the Linux keyring (Secret Service). Network access goes only to the providers you connect, with timeouts and response size limits.

## Requirements

Omarchy with its shell plugins (Quickshell), Python 3, `secret-tool` for stored credentials, and `hyprctl`/`jq` for the workspace command. Provider-specific tools are only needed for the provider you choose.

## Remove

```bash
omarchy plugin remove com.nitorel.desktop
```

Provider accounts and the local preference files under `~/.config/nitorel-desktop*` stay in place; delete them if you no longer need them. Stored credentials can be removed from Settings before removing the plugin.

## Develop

```bash
bash scripts/install.sh --check   # validate the manifest and Python sources
python -m unittest discover -s tests
bash tests/smoke_qml.sh           # offscreen workspace run; NITOREL_SMOKE_LANGUAGE=tr for Turkish
bash tests/smoke_install.sh       # isolated install, failed-activation recovery and rollback
bash scripts/install.sh           # install this checkout with automatic rollback on failure
```

`scripts/install.sh` backs up the current installation and briefly restarts the Omarchy shell. `bash scripts/rollback.sh <backup>` restores a printed backup.

To translate, copy `i18n/en.json` to `i18n/<code>.json` using an Omarchy language code and translate the values. Keep `%1` placeholders; plural entries take the categories your language uses. `tests/test_qml_safety.py` checks catalogs and placeholders.

[Product scope](docs/PRODUCT.md) · [Architecture](docs/ARCHITECTURE.md) · [Verification](docs/VERIFICATION.md) · [Nitorel account contract](docs/MCP-INTEGRATION.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md)
