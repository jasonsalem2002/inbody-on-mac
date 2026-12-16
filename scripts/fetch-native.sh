#!/bin/bash
# fetch-native.sh - get the Microsoft DLLs that apply-native.sh installs, from Microsoft's own packages:
#   gdiplus.dll                              Windows XP update KB975337
#   ado/msado15.dll, msadox.dll, msadrh15.dll   MDAC 2.7 (mdacxpak.cab)
# They go to $NATIVE. Do not redistribute them; they are Microsoft's.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"
need 7zz cabextract
use_wine
KB_URL="https://web.archive.org/web/20140615000000/http://download.microsoft.com/download/a/b/c/abc45517-97a0-4cee-a362-1957be2f24e1/WindowsXP-KB975337-x86-ENU.exe"
KB_SHA=699e76e9f100db3d50da8762c484a369df4698d4b84f7821d4df0e37ce68bcbe
MDAC_URL="https://web.archive.org/web/20060718123742/http://ftp.gunadarma.ac.id/pub/driver/itegno/USB%20Software/MDAC/MDAC_TYP.EXE"
MDAC_SHA=36d2a3099e6286ae3fab181a502a95fbd825fa5ddb30bf09b345abc7f1f620b4
GDIP_SHA=4137c542351577584e2eb5a3f1b089751d549b88d59670c6e5f5141cc2d2b4f5
mkdir -p "$NATIVE/ado"

if [ "$(sha "$NATIVE/gdiplus.dll")" != "$GDIP_SHA" ]; then
  fetch "$KB_URL" "$DOWNLOADS/WindowsXP-KB975337-x86-ENU.exe" "$KB_SHA"
  # The update uses Microsoft's delta format, which 7-Zip and cabextract cannot read: run its own extractor
  # (/x only unpacks, it installs nothing).
  D="$PFX/drive_c/kb975337"; rm -rf "$D"; mkdir -p "$D"
  cp "$DOWNLOADS/WindowsXP-KB975337-x86-ENU.exe" "$D/kb.exe"
  ( cd "$D" && "$WINE" kb.exe '/x:C:\kb975337\x' /q ) || true
  "$WSRV" -w
  G="$D/x/asms/10/msft/windows/gdiplus/gdiplus.dll"
  [ "$(sha "$G")" = "$GDIP_SHA" ] || die "gdiplus.dll was not extracted, or it is not the expected version"
  cp "$G" "$NATIVE/gdiplus.dll"; rm -rf "$D"
fi

fetch "$MDAC_URL" "$DOWNLOADS/MDAC_TYP.EXE" "$MDAC_SHA"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
7zz x -y -o"$T/m1" "$DOWNLOADS/MDAC_TYP.EXE" >/dev/null
cabextract -q -L -d "$T/mdac" "$T/m1/mdacxpak.cab"            # -L: lower-case names (msADOX.dll -> msadox.dll)
for f in msado15.dll msadox.dll msadrh15.dll; do cp -f "$T/mdac/$f" "$NATIVE/ado/$f"; done
echo "native DLLs ready in $NATIVE (apply-native.sh verifies their checksums)"
