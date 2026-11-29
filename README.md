# Nitorel Desktop

A native personal workspace for Omarchy. Choose optional providers for Tasks, Calendar, Habit, Dump, Obsidian and Hermes from the same settings dialog.

This checkout is a development build. See [the verification report](docs/VERIFICATION.md) for tested paths and open production gates.

## Validate

```bash
bash scripts/install.sh --check
python -m unittest discover -s tests
bash tests/smoke_qml.sh
bash tests/smoke_install.sh
```

## Install or update on Omarchy

```bash
bash scripts/install.sh
```

The installer validates the plugin, backs up the current installation, activates the new files and restores the prior installation if activation fails. It briefly restarts the Omarchy shell. To open the workspace afterward, run the command printed by the installer. The default workspace is 9, and Settings can change it.

To restore a backup printed by the installer, run:

```bash
bash scripts/rollback.sh /absolute/path/to/nitorel-backup.XXXXXXXX
```

To remove a fresh installation, run `bash scripts/uninstall.sh`. Uninstall preserves the plugin files and the optional managed autostart file in a backup. Provider accounts and local preferences stay in place.

## Connect providers

- **TickTick** uses the authenticated CLI already in the user's session. **Todoist** accepts an API token and stores it in the Linux keyring.
- **Google Calendar** uses a Google OAuth desktop client and opens OAuth in the system browser. **iCloud Calendar** uses an Apple Account and an app-specific password via CalDAV. The iCloud adapter needs the Python `icalendar` module.
- **Habit and Dump** use the Nitorel account. Supported writes appear when both the tool and its write permission are available.
- **Obsidian** uses the vault folder selected in Settings.
- **Hermes** uses the running gateway's loopback API port and key.

[Product scope](docs/PRODUCT.md) · [Nitorel account contract](docs/MCP-INTEGRATION.md) · [Security](SECURITY.md)
