# P0 test installation

Experimental, not Marketplace-ready. Installer checks prerequisites and expected manifest fields, backs up existing plugin files, copies the three QML/manifest files, restarts the existing Omarchy shell and attempts activation. Restart temporarily interrupts the bar and shell UI. No Hyprland rules or dependencies are changed. No full official manifest validation.

Run from the build/native-p0-tools checkout:

```bash
bash scripts/install.sh
```

Switch to an empty workspace normally, then:

```bash
omarchy-shell shell summon com.nitorel.desktop '{}'
bash scripts/diagnose.sh
```

Remove while preserving plugin files: `bash scripts/uninstall.sh`.

Runtime test still required. No automatic workspace binding, autostart, live integrations or release claims. Review diagnostic output before sharing.
