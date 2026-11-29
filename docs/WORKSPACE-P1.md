# Workspace P1 — runtime experiment

Target: one native tiled window on a user-selected numeric workspace. The test script installs a named runtime rule matching the initial title exactly, uses the existing shell's summon IPC, and checks the compositor's actual client list. No permanent configuration edits or additional shell process. Default test workspace: 9.

## Test

After P0 installation and successful runtime check, close the Nitorel window if it is on the wrong workspace. Run:

```bash
bash scripts/workspace.sh 9
```

The rule is applied to newly mapped windows and may disappear on config reload. Existing windows are not forcibly moved. Use the normal workspace shortcut to visit Nitorel. Repeat with another unused workspace after closing Nitorel. Check that the bar remains visible and other windows are not affected.

## Persistent integration gate

Do not enable automatic launch until the runtime experiment passes. Persistent startup must use the user's actual Omarchy Lua include structure and a bounded shell readiness check. Rules must be narrowly scoped to Nitorel, user-configurable, reversible and removed on uninstall. Do not silently append to global config. No autostart implemented in this branch.

References: https://wiki.hypr.land/0.56.0/configuring/basics/window-rules/ and https://omarchy.org/manual/shell-plugins/

Limitations: script not yet tested on target compositor. Initial title availability and rule registration behavior must be verified. Repeated rule registration and shell reload behavior also need testing.
