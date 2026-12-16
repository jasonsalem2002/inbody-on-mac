#!/bin/bash
# install-daily-backup.sh [--remove] - run the daily LookinBody backup with launchd (13:00 and at login).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"
LABEL=com.local.lookinbody-backup
P="$HOME/Library/LaunchAgents/$LABEL.plist"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
if [ "${1:-}" = --remove ]; then rm -f "$P"; echo "daily backup removed"; exit 0; fi
[ -f "$PFX/inbody-tools/backup-all.sh" ] || die "no tools in the bottle (run install.sh)"
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
sed -e "s|__BOTTLE__|$BOTTLE|g" -e "s|__HOME__|$HOME|g" "$HERE/$LABEL.plist" > "$P"
plutil -lint "$P" >/dev/null
launchctl bootstrap "gui/$(id -u)" "$P"
echo "daily backup installed: $P"
