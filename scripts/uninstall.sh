#!/usr/bin/env bash
set -euo pipefail
id=com.nitorel.desktop
config="${XDG_CONFIG_HOME:-$HOME/.config}"
dest="$config/omarchy/plugins/$id"
autostart="$config/autostart/$id.desktop"
[[ -d "$dest" && ! -L "$dest" ]] || { echo "No regular plugin directory found"; exit 1; }
omarchy-plugin-disable "$id"
backup="$(mktemp -d "$config/omarchy/nitorel-removed.XXXXXXXX")"
mv -- "$dest" "$backup/plugin"
if [[ -f "$autostart" && ! -L "$autostart" ]] && rg -qxF 'X-NitorelDesktop-Managed=true' "$autostart"; then
  mv -- "$autostart" "$backup/autostart.desktop"
fi
omarchy-shell shell rescanPlugins
omarchy-restart-shell
echo "Plugin removed from discovery path. Preserved at $backup/plugin"
