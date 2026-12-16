#!/bin/bash
# install-jet.sh - install Jet 4.0 SP8 and the OLE DB core of MDAC 2.7 in the prefix.
#
# LookinBody keeps its data in Jet 4.0 (.mdb) databases and opens them through OLE DB. Wine has no Jet, and
# its oledb32.dll has no provider enumerator, which gives "An OLE DB Provider was not specified".
# winetricks' jet40/mdac27 verbs refuse a 64-bit prefix, so the files are extracted and registered here.
# Re-run install-jetfix.sh after this script: it puts the original msjetoledb40.dll back.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"
need 7zz cabextract
use_wine
JET_URL="https://web.archive.org/web/20210225171713/http://download.microsoft.com/download/4/3/9/4393c9ac-e69e-458d-9f6d-2fe191c51469/Jet40SP8_9xNT.exe"
JET_SHA=b060246cd499085a31f15873689d5fa7df817e407c8261a5c71fa6b9f7042560
MDAC_URL="https://web.archive.org/web/20060718123742/http://ftp.gunadarma.ac.id/pub/driver/itegno/USB%20Software/MDAC/MDAC_TYP.EXE"
MDAC_SHA=36d2a3099e6286ae3fab181a502a95fbd825fa5ddb30bf09b345abc7f1f620b4
fetch "$JET_URL"  "$DOWNLOADS/Jet40SP8_9xNT.exe" "$JET_SHA"
fetch "$MDAC_URL" "$DOWNLOADS/MDAC_TYP.EXE"      "$MDAC_SHA"

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
7zz x -y -o"$T/j1" "$DOWNLOADS/Jet40SP8_9xNT.exe" >/dev/null
7zz x -y -o"$T/j2" "$T/j1/jetsetup.exe" >/dev/null
cabextract -q -d "$T/jet" "$T/j2/jetsetup.cab"
7zz x -y -o"$T/m1" "$DOWNLOADS/MDAC_TYP.EXE" >/dev/null
cabextract -q -d "$T/mdac" "$T/m1/mdacxpak.cab"

SW="$PFX/drive_c/windows/syswow64"
CF="$PFX/drive_c/Program Files (x86)/Common Files"
DAO="$CF/Microsoft Shared/dao"; OLEDB="$CF/System/OLE DB"; MSADC="$CF/System/msadc"
mkdir -p "$DAO" "$OLEDB" "$MSADC"
for f in "$T"/jet/*; do
  b="$(basename "$f")"
  case "$b" in
    msjetol1.dll) cp -f "$f" "$SW/msjetoledb40.dll" ;;      # the package ships it under its short name
    dao360.dll)   cp -f "$f" "$DAO/" ;;
    *)            cp -f "$f" "$SW/" ;;
  esac
done
cp -f "$T"/mdac/{oledb32.dll,oledb32r.dll,msdasc.dll,msdaenum.dll,msdaer.dll,msdatt.dll} "$OLEDB/"
cp -f "$T"/mdac/{msdart.dll,msdatl3.dll} "$SW/"
cp -f "$T"/mdac/{msadce.dll,msadcer.dll} "$MSADC/"
"$WINE" reg add 'HKCU\Software\Wine\DllOverrides' /v oledb32 /t REG_SZ /d native,builtin /f >/dev/null

# 32-bit regsvr32 on purpose: the app and these DLLs are 32-bit
reg32() { "$WINE" 'C:\windows\syswow64\regsvr32.exe' /s "$1" >/dev/null 2>&1; }
C='C:\Program Files (x86)\Common Files'
for d in msjet40.dll msjetoledb40.dll "$C\\Microsoft Shared\\dao\\dao360.dll" "$C\\System\\OLE DB\\oledb32.dll" \
         "$C\\System\\OLE DB\\msdaenum.dll" "$C\\System\\OLE DB\\msdasc.dll"; do
  reg32 "$d" || die "could not register $d"
done
for d in msrd2x40.dll msrd3x40.dll msexch40.dll msexcl40.dll msltus40.dll mspbde40.dll mstext40.dll msxbde40.dll \
         msjtes40.dll "$C\\System\\OLE DB\\msdaer.dll" "$C\\System\\OLE DB\\msdatt.dll" "$C\\System\\msadc\\msadce.dll"; do
  reg32 "$d" || echo "  note: $d did not register (a secondary component)"
done
"$WSRV" -w
echo "Jet 4.0 SP8 and the MDAC 2.7 OLE DB core are installed"
