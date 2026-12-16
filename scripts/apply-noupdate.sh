#!/bin/bash
# apply-noupdate.sh <bottle>
#
# Stops LookinBody 120 (running under Wine) from checking for / offering updates,
# using only LookinBody's own Settings.xml entries. No InBody binary is modified,
# nothing licence/hardlock-related is touched, nothing outside the given bottle.
#
#   UPDATE_SERVER_TYPE      = TEST                  (built-in switch read by Settings.RefreshUpdateFileDomain)
#   UPDATE_FILE_TEST_DOMAIN = http://127.0.0.1:9    (version-check URL -> closed loopback port: fails instantly, offline)
#   AUTO_UPDATE             = N                     (official flag; used by the legacy LBPC.AutoUpdateCheck.exe
#                                                    launcher and by LB120's post-update report)
#
# Original values are saved once in Settings.xml.noupdate-state (next to Settings.xml)
# so undo-noupdate.sh can restore them exactly. Safe to run repeatedly.
# Never observed live (no update was on offer during testing). If LookinBody regenerates Settings.xml, run
# this again. Remember to check for updates yourself.
# Close LookinBody first: the app rewrites Settings.xml from memory when it saves settings.
set -euo pipefail

APP="${1:-}"
if [ -z "$APP" ] || [ ! -d "$APP/Contents/drive_c" ]; then
  echo "usage: $0 <bottle>" >&2; exit 2
fi
APP="$(cd "$APP" && pwd)"
HERE="$(cd "$(dirname "$0")" && pwd)"
PY=/usr/bin/python3
XML="$HERE/noupdate_xml.py"
DATA="$APP/Contents/drive_c/LookinBody120"
SET="$DATA/Settings.xml"
STATE="$DATA/Settings.xml.noupdate-state"
BAK="$DATA/Settings.xml.pre-noupdate.bak"
DEAD_URL="http://127.0.0.1:9"

[ -f "$SET" ] || { echo "ERROR: $SET not found (run LookinBody once first)" >&2; exit 1; }
[ -f "$XML" ] || { echo "ERROR: helper $XML missing" >&2; exit 1; }

get() { "$PY" -I "$XML" get "$SET" "$1" 2>/dev/null || echo "__ABSENT__"; }

if [ ! -f "$STATE" ]; then
  cp -p "$SET" "$BAK"
  {
    echo "UPDATE_SERVER_TYPE=$(get UPDATE_SERVER_TYPE)"
    echo "UPDATE_FILE_TEST_DOMAIN=$(get UPDATE_FILE_TEST_DOMAIN)"
    echo "AUTO_UPDATE=$(get AUTO_UPDATE)"
  } > "$STATE"
  echo "Saved original values to $STATE (full backup: $BAK)"
else
  echo "State file already present ($STATE) - keeping original values from first run"
fi

"$PY" -I "$XML" set "$SET" UPDATE_SERVER_TYPE TEST
"$PY" -I "$XML" set "$SET" UPDATE_FILE_TEST_DOMAIN "$DEAD_URL"
"$PY" -I "$XML" set "$SET" AUTO_UPDATE N

echo "Now:"
for k in UPDATE_SERVER_TYPE UPDATE_FILE_TEST_DOMAIN AUTO_UPDATE; do echo "  $k=$(get $k)"; done
echo "Update checks disabled. Takes effect the next time LookinBody starts."
