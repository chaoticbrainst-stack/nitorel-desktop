#!/usr/bin/env bash
set -euo pipefail
id=com.nitorel.desktop
dest="$HOME/.config/omarchy/plugins/$id"
[[ -d "$dest" && ! -L "$dest" ]] || { echo "No regular plugin directory found"; exit 1; }
omarchy-plugin-disable "$id"
backup="$(mktemp -d "$HOME/.config/omarchy/nitorel-removed.XXXXXXXX")"
mv "$dest" "$backup/plugin"
omarchy-shell shell rescanPlugins
omarchy-restart-shell
echo "Plugin removed from discovery path. Preserved at $backup/plugin"
