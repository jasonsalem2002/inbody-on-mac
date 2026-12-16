#!/bin/bash
# install-jetfix.sh [--undo] - build the small Jet 4.0 proxy DLL from src/jetfix and install it.
#
# It works around an access violation in msjet40.dll on wide rows; docs/how-it-works.md has the details.
# Microsoft's DLL stays in place under the name msjetoledb40_orig.dll.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"
ORIG_SHA=29a6af48e86c46b1936443e8bba383b4dac366d3139fa136c4a7a7f75fa59b3d     # msjetoledb40.dll from Jet 4.0 SP8
SW="$PFX/drive_c/windows/syswow64"; D="$SW/msjetoledb40.dll"; O="$SW/msjetoledb40_orig.dll"
[ -f "$D" ] || die "Jet 4.0 is not installed (run install-jet.sh)"
[ -z "$(prefix_pids 'LB120\.exe')" ] || die "close LookinBody first"

if [ "${1:-}" = --undo ]; then
  [ -f "$O" ] || { echo "nothing to undo"; exit 0; }
  mv -f "$O" "$D"; echo "original Jet provider restored"; exit 0
fi

need i686-w64-mingw32-gcc
B="$INBODY_HOME/jetfix"; mkdir -p "$B"
SRC="$HERE/../src/jetfix"
i686-w64-mingw32-gcc -O2 -shared -nostartfiles -Wl,--entry,_DllMain@12 -s \
  -o "$B/msjetoledb40.dll" "$SRC/jetfix.c" "$SRC/jetfix.def" -lkernel32

if [ "$(sha "$D")" = "$ORIG_SHA" ]; then cp -p "$D" "$O"; fi
[ "$(sha "$O")" = "$ORIG_SHA" ] || die "Microsoft's msjetoledb40.dll was not found: run install-jet.sh again"
cp -f "$B/msjetoledb40.dll" "$D"
echo "jetfix installed (undo: $0 --undo)"
