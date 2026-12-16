#!/bin/bash
# apply-native.sh <bottle> [native-dir]
#   <bottle>      folder that holds the Wine prefix in Contents/ (e.g. ~/lookinbody-wine/bottle)
#   [native-dir]  folder with gdiplus.dll + ado/{msado15,msadox,msadrh15}.dll (default: ~/lookinbody-wine/native, filled by fetch-native.sh)
#
# Installs two Microsoft components that Wine's built-in versions get wrong for LookinBody120:
#  1. GDI+ (KB975337 gdiplus.dll, 32-bit) as C:\InBody\LookinBody120\gdiplus.dll
#     + HKCU\Software\Wine\AppDefaults\LB120.exe\DllOverrides gdiplus=native,builtin
#     (Wine's gdiplus aborts LB120 with "Assertion failed: graphics->hdc_refs == 0" after activation)
#  2. ADO + ADOX (MDAC 2.7: msado15.dll, msadox.dll, msadrh15.dll) in
#     C:\Program Files (x86)\Common Files\System\ado\ , HKCU\Software\Wine\DllOverrides msado15=native,builtin,
#     registered with the 32-bit (syswow64) regsvr32
#     (without ADOX LookinBody's first-run DB setup "MDB Relink" fails -> FE links w/o password -> no login)
#
# Idempotent and safe on a prefix where this was already done by hand: files are only copied when their
# SHA256 differs (the replaced file is kept once in <prefix>/.pre-native/), registry values are re-set to the
# same value, regsvr32 re-registration is harmless. Never touches the LookinBody database.
# Refuses to run while LB120.exe of this prefix is running.
# Undo: see <prefix>/.pre-native/UNDO.txt
set -u
die() { echo "apply-native: ERROR: $*" >&2; exit 1; }
[ $# -ge 1 ] || die "usage: $0 <bottle> [native-dir]"
[ -d "$1/Contents" ] || die "no Contents/ in $1"
PFX="$(cd "$1/Contents" && pwd -P)"
SRC="${2:-${NATIVE:-${INBODY_HOME:-$HOME/lookinbody-wine}/native}}"
ENG="$PFX/Frameworks/wswine.bundle/bin"
WINE="$ENG/wine"; WSRV="$ENG/wineserver"
APPDIR="$PFX/drive_c/InBody/LookinBody120"
ADODIR="$PFX/drive_c/Program Files (x86)/Common Files/System/ado"
BK="$PFX/.pre-native"
[ -x "$WINE" ] || die "no Wine engine at $ENG"
[ -f "$PFX/system.reg" ] || die "no Wine prefix at $PFX"
[ -f "$APPDIR/LB120.exe" ] || die "LB120.exe not found in $APPDIR"
[ -d "$PFX/drive_c/windows/syswow64" ] || die "no syswow64 in prefix (not a 64-bit prefix?)"
export WINEPREFIX="$PFX" WINEDEBUG="${WINEDEBUG:--all}"

# expected files (name in native-dir | sha256)
GDIP_SHA=4137c542351577584e2eb5a3f1b089751d549b88d59670c6e5f5141cc2d2b4f5
ADO_FILES="msado15.dll:54b5bd4d0d83eb4b0864aa71d82e2388f036c84fd6f2bcaae4fe3d33660d8db1
msadox.dll:ff7000fa61b13b2387db0e3af85fad0e2fe658984975e5941d179fcf5fdbde0f
msadrh15.dll:1a161806d78343d9864ee4f85f71d83e014eced2f67243e574198dd9834bd30c"
sha() { shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'; }
[ "$(sha "$SRC/gdiplus.dll")" = "$GDIP_SHA" ] || die "$SRC/gdiplus.dll missing or wrong checksum"
for e in $ADO_FILES; do [ "$(sha "$SRC/ado/${e%%:*}")" = "${e#*:}" ] || die "$SRC/ado/${e%%:*} missing or wrong checksum"; done

# LB120 of THIS prefix must not run (it holds gdiplus/ADO loaded; regsvr32 needs a quiet prefix)
for pid in $(pgrep -f 'LB120\.exe' 2>/dev/null); do
  case "$(ps -o comm= -p "$pid" 2>/dev/null)" in *LB120.exe) ;; *) continue ;; esac
  lsof -p "$pid" -Fn 2>/dev/null | grep -qF "n$PFX/" && die "LookinBody (LB120.exe pid $pid) is running for this prefix -- close it first"
done

mkdir -p "$BK"
[ -f "$BK/UNDO.txt" ] || cat > "$BK/UNDO.txt" <<EOF
apply-native.sh undo (prefix $PFX), with LookinBody closed:
  rm "$APPDIR/gdiplus.dll"      (or copy back .pre-native/gdiplus.dll if one is there)
  copy .pre-native/ado/*.dll back to "$ADODIR/" (Wine's built-in msado15.dll stub) and rm msadox.dll msadrh15.dll there
  WINEPREFIX="$PFX" "$WINE" reg delete 'HKCU\\Software\\Wine\\AppDefaults\\LB120.exe\\DllOverrides' /v gdiplus /f
  WINEPREFIX="$PFX" "$WINE" reg delete 'HKCU\\Software\\Wine\\DllOverrides' /v msado15 /f
EOF

# put_file <src> <dst> <sha> <backup-subdir>
put_file() {
  if [ "$(sha "$2")" = "$3" ]; then echo "  ok (already in place): $2"; return 0; fi
  mkdir -p "$BK/$4"
  if [ -f "$2" ] && [ ! -e "$BK/$4/$(basename "$2")" ]; then cp -p "$2" "$BK/$4/"; fi
  [ -f "$2" ] && chmod u+w "$2"
  cp "$1" "$2.new.$$" && mv -f "$2.new.$$" "$2" || die "copy to $2 failed"
  [ "$(sha "$2")" = "$3" ] || die "checksum after copy wrong: $2"
  echo "  installed: $2"
}

echo "1. native GDI+ -> $APPDIR/gdiplus.dll"
chmod u+w "$APPDIR" 2>/dev/null
put_file "$SRC/gdiplus.dll" "$APPDIR/gdiplus.dll" "$GDIP_SHA" app
"$WINE" reg add 'HKCU\Software\Wine\AppDefaults\LB120.exe\DllOverrides' /v gdiplus /t REG_SZ /d native,builtin /f >/dev/null 2>&1 \
  || die "reg add gdiplus override failed"
echo "  override LB120.exe gdiplus=native,builtin"

echo "2. Microsoft ADO/ADOX (MDAC 2.7) -> $ADODIR"
mkdir -p "$ADODIR"
for e in $ADO_FILES; do n="${e%%:*}"; put_file "$SRC/ado/$n" "$ADODIR/$n" "${e#*:}" ado; done
"$WINE" reg add 'HKCU\Software\Wine\DllOverrides' /v msado15 /t REG_SZ /d native,builtin /f >/dev/null 2>&1 \
  || die "reg add msado15 override failed"
echo "  override msado15=native,builtin"
for n in msado15.dll msadox.dll msadrh15.dll; do
  "$WINE" 'C:\windows\syswow64\regsvr32.exe' /s "C:\\Program Files (x86)\\Common Files\\System\\ado\\$n" >/dev/null 2>&1 \
    || die "regsvr32 $n failed (exit $?)"
  echo "  registered (32-bit): $n"
done
"$WSRV" -w 2>/dev/null   # registry is flushed to *.reg when the wineserver exits

echo "3. verify"
v=0
grep -q '"gdiplus"="native,builtin"' "$PFX/user.reg" && echo "  gdiplus override in user.reg" || { echo "  MISSING gdiplus override"; v=1; }
grep -q '"msado15"="native,builtin"' "$PFX/user.reg" && echo "  msado15 override in user.reg" || { echo "  MISSING msado15 override"; v=1; }
if grep -A3 -F 'Wow6432Node\\CLSID\\{00000602-0000-0010-8000-00AA006D2EA4}\\InprocServer32]' "$PFX/system.reg" | grep -qi 'msadox.dll'; then
  echo "  ADOX.Catalog (32-bit) -> msadox.dll"
else echo "  MISSING 32-bit ADOX.Catalog registration"; v=1; fi
[ $v = 0 ] && echo "apply-native: done" || die "verification failed"
