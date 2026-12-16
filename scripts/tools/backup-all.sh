#!/bin/bash
# backup-all.sh [close|daily] - back up LookinBody's data folder. Lives in <bottle>/Contents/inbody-tools.
#   close  (run by the launcher after LookinBody closes)  -> <backup dir>/on-close AND ~/Documents/LookinBody-Backups
#   daily  (run by launchd)                               -> <backup dir>/daily
# <backup dir> is $INBODY_BACKUP_DIR, or "backups" next to the bottle.
MODE="${1:-close}"
T="$(cd "$(dirname "$0")" && pwd -P)"
BOTTLE="$(cd "$T/../.." && pwd -P)"
DATA="$BOTTLE/Contents/drive_c/LookinBody120"
BASE="${INBODY_BACKUP_DIR:-$(dirname "$BOTTLE")/backups}"
LOG="$HOME/Library/Logs/lookinbody-backup.log"
echo "$(date '+%F %T') ---- backup ($MODE)" >> "$LOG"
if [ "$MODE" = daily ]; then
  KEEP=30 /bin/bash "$T/backup.sh" "$DATA" "$BASE/daily" >> "$LOG" 2>&1
else
  KEEP=40 /bin/bash "$T/backup.sh" "$DATA" "$BASE/on-close" >> "$LOG" 2>&1
  KEEP=40 /bin/bash "$T/backup.sh" "$DATA" "$HOME/Documents/LookinBody-Backups" >> "$LOG" 2>&1 \
    || echo "$(date '+%F %T') Documents copy failed (macOS privacy?) - the local copy above is separate" >> "$LOG"
fi
exit 0
