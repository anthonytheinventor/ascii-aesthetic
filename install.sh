#!/bin/bash
# Installs or updates ASCII Aesthetic for the current user and turns it on.
# Usage: bash install.sh
set -euo pipefail

uuid="ascii-aesthetic@anthonytheinventor"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
target="${XDG_DATA_HOME:-$HOME/.local/share}/cinnamon/extensions/$uuid"

fail() { echo "Error: $*" >&2; exit 1; }

[ "$(id -u)" -ne 0 ] || fail "run this as your normal user, without sudo."

# The release ZIP holds the extension folder itself; the repository keeps it under files/.
source=""
for dir in "$here/$uuid/files/$uuid" "$here/$uuid"; do
    if [ -f "$dir/extension.js" ]; then source="$dir"; break; fi
done
[ -n "$source" ] || fail "can't find the extension files. Extract the whole ZIP and run install.sh from its folder."

command -v cinnamon >/dev/null || fail "Cinnamon isn't installed."
version="$(cinnamon --version | grep -oE '[0-9]+\.[0-9]+' | head -n 1)" || fail "can't read the Cinnamon version."
if [ "${version%%.*}" -lt 6 ] || { [ "${version%%.*}" -eq 6 ] && [ "${version#*.}" -lt 8 ]; }; then
    fail "you have Cinnamon $version. ASCII Aesthetic needs 6.8 or newer."
fi

# Adds the extension to Cinnamon's list of enabled extensions, or takes it out.
# Exits with 3 when it takes the extension out, so the caller knows it was on.
switch() {
    python3 - "$1" "$uuid" <<'PY'
import sys
from gi.repository import Gio
action, uuid = sys.argv[1:]
settings = Gio.Settings.new("org.cinnamon")
old = settings.get_strv("enabled-extensions")
new = [name for name in old if name.lstrip("!") != uuid]
if action == "on":
    new.append(uuid)
if new != old:
    if not settings.set_strv("enabled-extensions", new):
        sys.exit("Error: can't change Cinnamon's settings.")
    Gio.Settings.sync()
sys.exit(3 if action == "off" and new != old else 0)
PY
}

# Cinnamon loads new code only when an extension goes off and on again.
status=0
switch off || status=$?
case "$status" in
    0) ;;
    3) sleep 2 ;;
    *) fail "can't change Cinnamon's settings." ;;
esac

mkdir -p "$target"
cp -r "$source/." "$target/"
switch on

echo "ASCII Aesthetic is installed and on."
echo "Press Ctrl+Alt+L to lock the screen and see it."
echo "To choose a scene, open System Settings > Extensions and click its gear button."
