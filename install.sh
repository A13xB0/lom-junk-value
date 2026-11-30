#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
addons="${LEGENDARYMIR_ADDONS:-$HOME/.local/share/LegendaryMir/game/etc/addons}"
[ -d "$addons" ] || { echo "No addons folder at $addons (set LEGENDARYMIR_ADDONS)"; exit 1; }
[ -d "$addons/gear_check" ] || echo "warning: gear_check is not installed; Junk Value needs it"
rm -rf "$addons/junk_value"
cp -r "$here/junk_value" "$addons/junk_value"
echo "junk_value copied to $addons/junk_value (type /reload in the game)"
