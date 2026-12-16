#!/bin/bash
# make-launcher.sh <bottle> <output-dir>
# Creates <output-dir>/LookinBody.app: a small double-clickable launcher that runs
# LookinBody 120 (LB120.exe) with the Wine engine and prefix inside the bottle.
# Plain bash + stock macOS tools only (sips, iconutil, codesign, plutil). macOS 11+.
set -euo pipefail

die() { echo "make-launcher: $*" >&2; exit 1; }
[ $# -eq 2 ] || die "usage: $0 <bottle> <output-dir>"

[ -d "$1" ] || die "not a directory: $1"
SRC_APP="$(cd "$1" && pwd -P)"
PREFIX="$SRC_APP/Contents"
ENGINE="$PREFIX/Frameworks/wswine.bundle"
PROGDIR="$PREFIX/drive_c/InBody/LookinBody120"

[ -x "$ENGINE/bin/wine" ]       || die "Wine engine not found: $ENGINE/bin/wine"
[ -x "$ENGINE/bin/wineserver" ] || die "wineserver not found: $ENGINE/bin/wineserver"
[ -f "$PREFIX/system.reg" ]     || die "no Wine prefix (system.reg) in: $PREFIX"
[ -f "$PROGDIR/LB120.exe" ]     || die "LB120.exe not found in: $PROGDIR"
case "$PREFIX" in *$'\n'*) die "path must not contain newlines";; esac

mkdir -p "$2"
OUT_DIR="$(cd "$2" && pwd -P)"
APP="$OUT_DIR/LookinBody.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# ---- config (absolute paths; read line-by-line by the launcher, never sourced) ----
{
  printf 'ENGINE=%s\n'  "$ENGINE"
  printf 'PREFIX=%s\n'  "$PREFIX"
  printf 'PROGDIR=%s\n' "$PROGDIR"
} > "$APP/Contents/Resources/config"

# ---- launcher executable ----
cat > "$APP/Contents/MacOS/LookinBody" <<'LAUNCHER'
#!/bin/bash
# LookinBody launcher: starts LB120.exe under Wine using paths from Resources/config.
HERE="$(cd "$(dirname "$0")/.." && pwd -P)"
CONF="$HERE/Resources/config"
LOG="$HOME/Library/Logs/LookinBody-wine.log"
mkdir -p "$HOME/Library/Logs"
log() { printf '%s [launcher %s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "$*" >> "$LOG"; }
fail() {
  log "ERROR: $*"
  /usr/bin/osascript -e "display alert \"LookinBody could not start\" message \"$*\"" >/dev/null 2>&1 || true
  exit 1
}

ENGINE=""; PREFIX=""; PROGDIR=""
[ -r "$CONF" ] || fail "Missing config file: $CONF"
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    ENGINE=*)  ENGINE="${line#ENGINE=}" ;;
    PREFIX=*)  PREFIX="${line#PREFIX=}" ;;
    PROGDIR=*) PROGDIR="${line#PROGDIR=}" ;;
  esac
done < "$CONF"
[ -x "$ENGINE/bin/wine" ]   || fail "Wine engine not found at $ENGINE (was the bottle moved? run make-launcher.sh again)"
[ -d "$PREFIX/drive_c" ]    || fail "Wine prefix not found at $PREFIX"
[ -f "$PROGDIR/LB120.exe" ] || fail "LB120.exe not found in $PROGDIR"

# Is an LB120.exe belonging to THIS prefix running? (other prefixes are ignored)
lb120_running() {
  local pid
  for pid in $(/usr/bin/pgrep -f 'LB120\.exe' 2>/dev/null); do
    [ "$pid" = "$$" ] && continue
    # only real LB120.exe processes (skip shells whose command line merely mentions it)
    case "$(/bin/ps -o comm= -p "$pid" 2>/dev/null)" in *LB120.exe) ;; *) continue ;; esac
    # Wine process belongs to this prefix if it has files of this prefix open (cwd, dlls, nls)
    if /usr/sbin/lsof -p "$pid" -Fn 2>/dev/null | /usr/bin/grep -qF "n$PREFIX/"; then
      return 0
    fi
  done
  return 1
}

log "start (prefix: $PREFIX)"
if lb120_running; then
  log "LB120.exe already running for this prefix; nothing to do"
  exit 0
fi

# No LB120 for this prefix: clear any stale wineserver of this prefix only.
WINEPREFIX="$PREFIX" "$ENGINE/bin/wineserver" -k >> "$LOG" 2>&1 && log "stopped stale wineserver for prefix"
WINEPREFIX="$PREFIX" "$ENGINE/bin/wineserver" -w >> "$LOG" 2>&1 || true

cd "$PROGDIR" || fail "cannot cd to $PROGDIR"
export WINEPREFIX="$PREFIX"
export WINEDEBUG="${WINEDEBUG:--all}"
# keep logs small: wine log <=5 MB (trim to last 1 MB), backup log <=1 MB, LookinBody's own *.log files kept 14 days
for f in "$LOG:5000000:1000000" "$HOME/Library/Logs/lookinbody-backup.log:1000000:200000"; do
  p="${f%%:*}"; r="${f#*:}"; max="${r%%:*}"; keep="${r#*:}"
  if [ -f "$p" ] && [ "$(/usr/bin/stat -f %z "$p")" -gt "$max" ]; then /usr/bin/tail -c "$keep" "$p" > "$p.tmp" && mv -f "$p.tmp" "$p"; fi
done
/usr/bin/find "$PREFIX/drive_c/LookinBody120/Log" "$PREFIX/drive_c/LookinBody120/Main/Log" -maxdepth 1 -type f -name '*.log' -mtime +14 -delete 2>/dev/null
# Map USB serial devices (the dongle) to COM ports before every start. Exit 1 = no USB device: fine.
MAPSER="$PREFIX/inbody-tools/map-serial.sh"
if [ -f "$MAPSER" ]; then
  /bin/bash "$MAPSER" "$(dirname "$PREFIX")" >> "$LOG" 2>&1; log "map-serial exit $?"
fi

# Warm-up + auto-retry: under heavy CPU load Wine's desktop (explorer) can start too late and
# LB120 dies with "Error creating window handle". Pre-start the prefix, then retry up to 3x.
(
  trap "" HUP
  for attempt in 1 2 3; do
    "$ENGINE/bin/wine" cmd /c exit >> "$LOG" 2>&1 < /dev/null   # boots wineserver/services/explorer
    sleep 2
    log "launching LB120.exe (attempt $attempt)"
    MARK=$(/usr/bin/wc -c < "$LOG")
    START=$(date +%s)
    DW="$PREFIX/inbody-tools/dongle-watch.sh"; DWP=""; if [ -f "$DW" ]; then /bin/bash "$DW" >/dev/null 2>&1 & DWP=$!; fi
    "$ENGINE/bin/wine" LB120.exe >> "$LOG" 2>&1 < /dev/null
    RC=$?; [ -n "$DWP" ] && kill "$DWP" 2>/dev/null
    DUR=$(( $(date +%s) - START ))
    log "LB120 exited rc=$RC after ${DUR}s"
    if [ "$DUR" -lt 90 ] && /usr/bin/tail -c +"$((MARK+1))" "$LOG" | /usr/bin/grep -qE 'Error creating window handle|explorer process failed|nodrv_CreateWindow'; then
      log "window-handle startup failure detected; restarting prefix and retrying"
      "$ENGINE/bin/wineserver" -k >> "$LOG" 2>&1; "$ENGINE/bin/wineserver" -w >> "$LOG" 2>&1
      sleep 3; continue
    fi
    break
  done
  BK="$PREFIX/inbody-tools/backup-all.sh"
  if [ -f "$BK" ]; then sleep 2; log "backing up LookinBody data after close"; /bin/bash "$BK" close >> "$LOG" 2>&1; log "backup done"; fi
) >/dev/null 2>&1 < /dev/null &
log "launcher supervisor started (pid $!)"
exit 0
LAUNCHER
chmod 755 "$APP/Contents/MacOS/LookinBody"

# ---- icon ----
ICON_SRC=""
for c in "$PROGDIR/Di_64.ico" $(find "$PROGDIR" -maxdepth 2 \( -iname '*.ico' -o -iname '*.png' \) 2>/dev/null | head -n 5); do
  [ -f "$c" ] && { ICON_SRC="$c"; break; }
done
HAVE_ICON=0
if [ -n "$ICON_SRC" ]; then
  TMP="$(mktemp -d "${TMPDIR:-/tmp}/lbicon.XXXXXX")"
  SET="$TMP/LookinBody.iconset"; mkdir -p "$SET"
  if /usr/bin/sips -s format png "$ICON_SRC" --out "$TMP/base.png" >/dev/null 2>&1; then
    for s in 16 32 128 256 512; do
      /usr/bin/sips -z $s $s "$TMP/base.png" --out "$SET/icon_${s}x${s}.png" >/dev/null 2>&1
      d=$((s*2))
      /usr/bin/sips -z $d $d "$TMP/base.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null 2>&1
    done
    /usr/bin/iconutil -c icns "$SET" -o "$APP/Contents/Resources/LookinBody.icns" && HAVE_ICON=1
  fi
  rm -rf "$TMP"
fi
[ $HAVE_ICON -eq 1 ] || echo "make-launcher: warning: no icon generated" >&2

# ---- Info.plist ----
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>LookinBody</string>
  <key>CFBundleIdentifier</key><string>com.local.lookinbody</string>
  <key>CFBundleName</key><string>LookinBody</string>
  <key>CFBundleDisplayName</key><string>LookinBody</string>
  <key>CFBundleIconFile</key><string>LookinBody</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"
/usr/bin/plutil -lint "$APP/Contents/Info.plist" >/dev/null || die "Info.plist invalid"

# ---- ad-hoc sign + verify ----
/usr/bin/xattr -cr "$APP" 2>/dev/null || true
/usr/bin/codesign --force --deep -s - "$APP"
/usr/bin/codesign -v "$APP" || die "codesign verification failed"
echo "Created: $APP"
echo "  engine: $ENGINE"
echo "  prefix: $PREFIX"
