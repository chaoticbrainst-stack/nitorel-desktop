#!/usr/bin/env bash
set -u
id=com.nitorel.desktop
dest="$HOME/.config/omarchy/plugins/$id"
echo "=== Installed files ==="
ls -l "$dest" 2>/dev/null || true
echo "=== Manifest ==="
cat "$dest/manifest.json" 2>/dev/null || true
echo "=== Quickshell instances ==="
qs list --all 2>&1 || true
echo "=== Nitorel windows ==="
if command -v jq >/dev/null; then
  hyprctl clients -j | jq '[.[] | select(.title == "Nitorel Desktop") | {title,workspace,floating,size}]'
fi
echo "=== Relevant journal messages ==="
journalctl --user -b --no-pager -n 3000 2>/dev/null | grep -Ei 'com\.nitorel\.desktop|Nitorel P0|Panel\.qml|WorkspaceTile\.qml' | tail -n 60 || true
echo "Review output for personal paths before sharing publicly."
