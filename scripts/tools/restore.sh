#!/bin/bash
# restore.sh            - list the newest backups
# restore.sh <zip-file> - restore LookinBody's data folder from a backup
# Lives in <bottle>/Contents/inbody-tools. LookinBody must be closed. The current data is kept next to the
# data folder as <name>.before-restore-<time>; it is never deleted.
set -euo pipefail
BOTTLE="$(cd "$(dirname "$0")/../.." && pwd -P)"
DATA="$BOTTLE/Contents/drive_c/LookinBody120"
BASE="${INBODY_BACKUP_DIR:-$(dirname "$BOTTLE")/backups}"
[ -L "$DATA" ] && DATA="$(cd "$DATA" && pwd -P)"          # data moved to a Mac folder by apply-datadir.sh
if [ $# -eq 0 ]; then
  echo "Newest backups:"
  ls -1t "$BASE"/*/LookinBody-*.zip "$HOME"/Documents/LookinBody-Backups/LookinBody-*.zip 2>/dev/null | head -15 || true
  exit 0
fi
ZIP="$1"; [ -f "$ZIP" ] || { echo "no such file: $ZIP"; exit 1; }
if pgrep -f 'LB120\.exe' >/dev/null; then echo "Close LookinBody first."; exit 1; fi
unzip -tq "$ZIP" >/dev/null || { echo "zip is damaged: $ZIP"; exit 1; }
W="$(mktemp -d -t lbrestore)"; trap 'rm -rf "$W"' EXIT
unzip -q "$ZIP" -d "$W"
[ -d "$W/LookinBody120/Database" ] || { echo "zip has no Database folder"; exit 1; }
OLD="$DATA.before-restore-$(date +%Y%m%d-%H%M%S)"
[ -d "$DATA" ] && mv "$DATA" "$OLD"
/usr/bin/ditto "$W/LookinBody120" "$DATA"
# backups leave the app's own logs out; carry them over
for d in Log Main/Log; do
  if [ -d "$OLD/$d" ] && [ ! -d "$DATA/$d" ]; then mkdir -p "$(dirname "$DATA/$d")"; /usr/bin/ditto "$OLD/$d" "$DATA/$d"; fi
done
echo "Restored from $ZIP. Previous data kept in $OLD"
