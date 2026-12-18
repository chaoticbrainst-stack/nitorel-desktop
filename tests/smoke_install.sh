#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_space="$(mktemp -d)"
trap 'rm -rf -- "$test_space"' EXIT
export XDG_CONFIG_HOME="$test_space/config"
mkdir -p "$test_space/bin" "$XDG_CONFIG_HOME/omarchy/plugins/com.nitorel.desktop"
export PATH="$test_space/bin:$PATH"
for command in omarchy-plugin-enable omarchy-plugin-disable omarchy-restart-shell sleep; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$test_space/bin/$command"
done
cat > "$test_space/bin/omarchy-shell" <<'FIXTURE'
#!/usr/bin/env bash
if [[ "${NITOREL_FIXTURE_FAIL:-}" == 1 ]]; then exit 1; fi
exit 0
FIXTURE
chmod +x "$test_space"/bin/*

dest="$XDG_CONFIG_HOME/omarchy/plugins/com.nitorel.desktop"
cp "$repo/manifest.json" "$repo/Panel.qml" "$repo/BarWidget.qml" "$dest/"
printf 'previous bytes\n' > "$dest/prior.txt"
if NITOREL_FIXTURE_FAIL=1 bash "$repo/scripts/install.sh"; then
  echo "Expected failed activation" >&2
  exit 1
fi
test "$(cat "$dest/prior.txt")" = "previous bytes"

result="$(bash "$repo/scripts/install.sh")"
test -f "$dest/components/CalendarPane.qml"
test -f "$dest/providers/workspace.py"
test -f "$dest/components/ContourPane.qml"
test -f "$dest/providers/contour.py"
test -f "$dest/assets/nitorel-logo.svg"
test -f "$dest/BarWidget.qml"
test -f "$dest/i18n/en.json"
test -f "$dest/i18n/tr.json"
test ! -e "$dest/prior.txt"
backup="$(sed -n 's/^Rollback backup: //p' <<< "$result")"
bash "$repo/scripts/rollback.sh" "$backup"
test "$(cat "$dest/prior.txt")" = "previous bytes"
printf '%s\n' "Isolated install, failed activation recovery, and rollback passed."
