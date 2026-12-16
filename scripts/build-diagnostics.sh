#!/bin/bash
# build-diagnostics.sh - compile src/diagnostics/*.cs with the .NET compiler inside the prefix.
# The .exe files go to C:\inbody-diag; portlist.exe is also copied next to diagnose.sh in the bottle.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"
use_wine
D="$PFX/drive_c/inbody-diag"; mkdir -p "$D"
cp "$HERE"/../src/diagnostics/*.cs "$D/"
cd "$D"
for f in *.cs; do
  "$WINE" 'C:\windows\Microsoft.NET\Framework\v4.0.30319\csc.exe' /nologo /platform:x86 "/out:${f%.cs}.exe" "$f" \
    || die "could not compile $f"
  echo "built C:\\inbody-diag\\${f%.cs}.exe"
done
"$WSRV" -w
T="$PFX/inbody-tools"
if [ -d "$T" ]; then cp -f portlist.exe "$T/"; fi
