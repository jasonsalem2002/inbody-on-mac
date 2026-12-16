#!/bin/bash
# backup.sh - zipped backup of the LookinBody data folder.
#
# Usage: backup.sh [data-folder] [backup-folder]
#   data-folder    default: ~/LookinBody-Data            (what C:\LookinBody120 points to)
#   backup-folder  default: ~/Documents/LookinBody-Backups (with iCloud "Desktop & Documents" sync
#                  on, that is also an off-site copy of health data: decide whether you want that)
# Environment:
#   KEEP=30          number of newest backups to keep
#   SKIP_IF_OPEN=1   skip, instead of labelling, when LookinBody has the databases open
#
# Exit codes: 0 ok, 1 error, 75 skipped because the databases were open (only with SKIP_IF_OPEN=1).
set -euo pipefail
umask 077                                   # client health data: only this user can read the backups

DATA="${1:-$HOME/LookinBody-Data}"
BK="${2:-$HOME/Documents/LookinBody-Backups}"
KEEP="${KEEP:-30}"
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

[[ -d "$DATA/" ]] || { log "ERROR: data folder '$DATA' not found"; exit 1; }
[[ -d "$DATA/Database" || -f "$DATA/Settings.xml" ]] || { log "ERROR: '$DATA' does not look like a LookinBody data folder"; exit 1; }
mkdir -p "$BK" || { log "ERROR: cannot create '$BK' (a launchd job writing to ~/Documents needs Full Disk Access for /bin/bash)"; exit 1; }

# Is LookinBody using the databases right now? (Wine keeps the .mdb files open while it runs.)
OPEN=0
MDBS=(); while IFS= read -r -d '' f; do MDBS+=("$f"); done < <(find "$DATA/" -name '*.mdb' -print0)
# (lsof exits 1 if ANY named file is not open, so test its output, not its exit code)
if [[ ${#MDBS[@]} -gt 0 && -n "$(lsof -t "${MDBS[@]}" 2>/dev/null || true)" ]]; then OPEN=1; fi
if [[ $OPEN == 1 ]]; then
  if [[ "${SKIP_IF_OPEN:-0}" == 1 ]]; then log "SKIPPED: LookinBody has the databases open. Close the app for a clean backup."; exit 75; fi
  log "WARNING: LookinBody is running. The backup may catch a database in the middle of a write; it is labelled -while-open."
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
SUFFIX=""; [[ $OPEN == 1 ]] && SUFFIX="-while-open"
NAME="LookinBody-$STAMP$SUFFIX.zip"; n=1
while [[ -e "$BK/$NAME" ]]; do NAME="LookinBody-$STAMP$SUFFIX-$((n++)).zip"; done
WORK="$(mktemp -d -t lookinbody-backup)"
trap 'rm -rf "$WORK"' EXIT

# 1) Take a quick copy first so the zip is built from a frozen snapshot. Jet .ldb lock files are left out.
/usr/bin/ditto "$DATA/" "$WORK/LookinBody120"
rm -rf "$WORK/LookinBody120/Log" "$WORK/LookinBody120/Main/Log"   # app logs are not client data
find "$WORK/LookinBody120" -name '*.ldb' -delete
# 2) Zip it and test the archive's CRCs.
/usr/bin/ditto -c -k --norsrc --noextattr --noacl --keepParent "$WORK/LookinBody120" "$WORK/$NAME"
/usr/bin/unzip -tq "$WORK/$NAME" >/dev/null || { log "ERROR: zip test failed"; exit 1; }
# 3) Copy it in under a temporary name, then rename it in one step, so a half-written zip never looks complete.
cp "$WORK/$NAME" "$BK/.$NAME.partial"
mv "$BK/.$NAME.partial" "$BK/$NAME"
log "OK: $BK/$NAME ($(du -h "$BK/$NAME" | cut -f1))"

# 4) Keep only the newest $KEEP backups.
ls -1t "$BK"/LookinBody-*.zip 2>/dev/null | tail -n +$((KEEP+1)) | while IFS= read -r old; do
  rm -f -- "$old" && log "pruned $(basename "$old")"
done
