#!/bin/bash
# create-prefix.sh [--skip-ngen] - create the 64-bit Wine prefix and install .NET Framework 4.8 (winetricks).
#   --skip-ngen  stop .NET's slow native-image compiler while the installer runs. The app then starts
#                without precompiled framework images (apply-ngen.sh can build them later).
#
# NOT TESTED as a whole: the working prefix was created on Wine 11 and later upgraded to Wine 10.
# A fresh prefix + dotnet48 was tested on a Wine 9.0 based engine. See docs/history.md.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"
SKIP_NGEN=0; [ "${1:-}" = --skip-ngen ] && SKIP_NGEN=1
need winetricks cabextract
use_wine
WATCH=""; trap '[ -n "$WATCH" ] && kill "$WATCH" 2>/dev/null || true' EXIT

# During "wineboot -u" a hidden 32-bit "rundll32 ... Wow64Install" dialog can block for ever.
# Stopping that one process lets wineboot finish. Only processes that name this prefix are touched.
unstick_wow64() {
  local winpath
  winpath="$(printf '%s' "$PFX" | tr '/' '\\')"
  while :; do
    sleep 60
    ps -axo pid=,command= | grep -F 'Wow64Install' | grep -F "$winpath" | awk '{print $1}' | while read -r pid; do
      echo "  stopping stuck rundll32 (pid $pid)"; kill "$pid" 2>/dev/null || true
    done || true
  done
}

if [ ! -f "$PFX/system.reg" ]; then
  step "wineboot"
  unstick_wow64 & WATCH=$!
  # mscoree/mshtml disabled: no offer to download wine-mono or gecko
  WINEDLLOVERRIDES="mscoree=;mshtml=" "$WINE" wineboot -i
  "$WSRV" -w
  kill "$WATCH" 2>/dev/null || true; WATCH=""
  [ -f "$PFX/system.reg" ] || die "wineboot did not create a prefix"
fi
"$WINE" reg add 'HKCU\Software\Wine\WineDbg' /v ShowCrashDialog /t REG_DWORD /d 0 /f >/dev/null

if [ -f "$PFX/drive_c/windows/dotnet48.installed.workaround" ]; then
  echo ".NET 4.8 already installed"
else
  step ".NET Framework 4.8 (10-20 minutes; about 120 MB download)"
  if [ $SKIP_NGEN = 1 ]; then
    ( while :; do sleep 20; for p in $(prefix_pids 'ngen\.exe|mscorsvw\.exe'); do kill "$p" 2>/dev/null || true; done; done ) & WATCH=$!
  fi
  PATH="$ENG/bin:$PATH" WINE="$WINE" WINESERVER="$WSRV" winetricks -q --force dotnet48
fi
"$WSRV" -w
[ -f "$PFX/drive_c/windows/Microsoft.NET/Framework/v4.0.30319/csc.exe" ] || die ".NET 4.8 is not in the prefix"
echo "prefix ready: $PFX"
