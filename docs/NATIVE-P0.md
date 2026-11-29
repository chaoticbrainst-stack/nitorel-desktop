# Native P0 — lifecycle gate

Experimental branch, not a release. One QML FloatingWindow within an Item entry point, seven internal placeholder panels, no external processes, no provider access, no changes to Hyprland configuration. Temporary colors; real theme integration later.

References: https://plugins.omarchy.org/develop.html and https://omarchy.org/manual/shell-plugins/

## Local test

Clone this branch into a separate checkout. Run `omarchy plugin validate .` from its root before copying files. If validation fails, stop. Install only into a fresh user-owned plugin directory named com.nitorel.desktop; never overwrite a prior install. Restart Omarchy shell to avoid stale QML component cache, then enable the plugin. Switch manually to an empty workspace and summon it.

## Pass criteria

- Exactly one Nitorel Desktop top-level window (not six).
- Existing bar visible; normal workspace switching works and window stays on original workspace.
- Shell hide, summon, disable and re-enable work; no load errors.
- No separate Quickshell process, network requests, or personal data reads.
- Remove test directory only after disabling; no global settings changed.

Workspace pinning, autostart, theme integration, provider adapters, persistence and interaction parity remain pending. Do not publish or merge until real runtime test passes.
