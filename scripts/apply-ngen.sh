#!/bin/bash
# apply-ngen.sh <bottle> [--queue]
# Pre-compiles .NET 4.8 native images (32-bit ngen) for LookinBody 120 inside the
# app's Wine prefix so the app may start faster (roughly 13-18 s -> 6-9 s in a rough, unrepeated test).
# Adds about 200-335 MB. Idempotent: ngen skips assemblies that
# already have valid native images, so re-running is cheap. Runs at low priority.
set -u
APP="${1:?usage: $0 <bottle> [--queue]}"
APP="$(cd "$APP" && pwd)" || exit 1
PREFIX="$APP/Contents"
WINE="$PREFIX/Frameworks/wswine.bundle/bin/wine"
WINESERVER="$PREFIX/Frameworks/wswine.bundle/bin/wineserver"
APPDIR="$PREFIX/drive_c/InBody/LookinBody120"
NGEN='C:\windows\Microsoft.NET\Framework\v4.0.30319\ngen.exe'
NI="$PREFIX/drive_c/windows/assembly/NativeImages_v4.0.30319_32"
LOG="$PREFIX/Logs/apply-ngen.log"

[ -x "$WINE" ] || { echo "wine not found: $WINE" >&2; exit 1; }
[ -f "$APPDIR/LB120.exe" ] || { echo "LB120.exe not found in $APPDIR" >&2; exit 1; }
mkdir -p "$PREFIX/Logs"

export WINEPREFIX="$PREFIX" WINEDEBUG=-all
ngen() { nice -n 15 "$WINE" "$NGEN" "$@" /nologo >>"$LOG" 2>&1; }

echo "== apply-ngen $(date) ==" >>"$LOG"
before=$(du -sk "$NI" 2>/dev/null | cut -f1)

# 1. (optional, --queue) Finish the .NET installer's leftover ngen queue. Measured: ~4 min,
#    +132 MB, almost all WPF/MSBuild/etc. that LB120 never loads -> skipped by default;
#    step 2 compiles the framework assemblies LB120 actually depends on.
if [ "${2:-}" = "--queue" ]; then
  echo "ngen executeQueuedItems ..."
  ngen executeQueuedItems
fi

# 2. LB120.exe plus its static dependency closure (ngen resolves them from APPDIR).
cd "$APPDIR" || exit 1
echo "ngen install LB120.exe ..."
ngen install "C:\\InBody\\LookinBody120\\LB120.exe"

# 3. LBPC.* assemblies that LB120 loads dynamically (not in the static closure).
#    Already-compiled ones are skipped by ngen almost instantly.
for f in LBPC.*.dll; do
  [ -f "$f" ] || continue
  ngen install "C:\\InBody\\LookinBody120\\$f"
done

"$WINESERVER" -w 2>/dev/null
after=$(du -sk "$NI" 2>/dev/null | cut -f1)
echo "done. NativeImages_32: ${before:-0} KB -> ${after:-0} KB (+$(( ${after:-0} - ${before:-0} )) KB). Log: $LOG"
