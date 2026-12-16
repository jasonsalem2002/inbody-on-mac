# shellcheck shell=bash
# lib.sh - settings and helpers shared by the build scripts. Source it, do not run it.
#
# Override any of these in the environment:
#   INBODY_HOME   working folder: downloads, native DLLs, the bottle, backups
#   BOTTLE        the bottle. <BOTTLE>/Contents is the Wine prefix; the engine sits inside it in
#                 Contents/Frameworks/wswine.bundle
#   LAUNCH_DIR    where LookinBody.app is created
# Avoid spaces in INBODY_HOME: winetricks is not reliable with them.

INBODY_HOME="${INBODY_HOME:-$HOME/lookinbody-wine}"
BOTTLE="${BOTTLE:-$INBODY_HOME/bottle}"
DOWNLOADS="${DOWNLOADS:-$INBODY_HOME/downloads}"
NATIVE="${NATIVE:-$INBODY_HOME/native}"
LAUNCH_DIR="${LAUNCH_DIR:-$HOME/Applications}"

PFX="$BOTTLE/Contents"
FW="$PFX/Frameworks"
ENG="$FW/wswine.bundle"
WINE="$ENG/bin/wine"
WSRV="$ENG/bin/wineserver"
APPDIR="$PFX/drive_c/InBody/LookinBody120"

die()  { echo "ERROR: $*" >&2; exit 1; }
step() { echo; echo "--- $* ($(date '+%T'))"; }
need() { local c; for c in "$@"; do command -v "$c" >/dev/null 2>&1 || die "'$c' not found (see docs/install.md, step 1)"; done; }

sha() { shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'; }

# fetch <url> <destination> <sha256>: download once, always verify
fetch() {
  local url="$1" dst="$2" want="$3"
  mkdir -p "$(dirname "$dst")"
  if [ -f "$dst" ] && [ "$(sha "$dst")" = "$want" ]; then echo "  have $(basename "$dst")"; return 0; fi
  echo "  downloading $(basename "$dst")"
  curl -fL --retry 3 -o "$dst.part" "$url" || { rm -f "$dst.part"; die "download failed: $url"; }
  [ "$(sha "$dst.part")" = "$want" ] || die "wrong checksum for $url (kept as $dst.part)"
  mv -f "$dst.part" "$dst"
}

use_wine() {
  [ -x "$WINE" ] || die "no Wine engine at $ENG (run fetch-engine.sh)"
  export WINEPREFIX="$PFX" WINEDEBUG="${WINEDEBUG:--all}"
}

# prefix_pids <pattern>: processes matching the pattern that have files of THIS prefix open
prefix_pids() {
  local pid
  for pid in $(pgrep -f "$1" 2>/dev/null); do
    [ "$pid" = "$$" ] && continue
    if lsof -p "$pid" -Fn 2>/dev/null | grep -qF "n$PFX/"; then echo "$pid"; fi
  done
}
