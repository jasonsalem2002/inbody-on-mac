#!/bin/bash
# undo-noupdate.sh <bottle>
# Restores the three Settings.xml entries changed by apply-noupdate.sh to their
# original values (or removes them if they did not exist). Safe to run repeatedly.
# Close LookinBody first.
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

[ -f "$SET" ] || { echo "ERROR: $SET not found" >&2; exit 1; }
if [ ! -f "$STATE" ]; then
  echo "Nothing to undo (no $STATE)."; exit 0
fi

while IFS='=' read -r k v; do
  [ -n "$k" ] || continue
  if [ "$v" = "__ABSENT__" ]; then
    "$PY" -I "$XML" del "$SET" "$k"
  else
    "$PY" -I "$XML" set "$SET" "$k" "$v"
  fi
  echo "  restored $k -> $v"
done < "$STATE"

rm -f "$STATE"
echo "Update checks restored to original behaviour (backup Settings.xml.pre-noupdate.bak left in place)."
