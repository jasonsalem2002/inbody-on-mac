#!/bin/bash
# install.sh <LookinBody120 setup .exe> [options] - build a working LookinBody 120 for this Mac with free Wine.
#   --skip-ngen   faster .NET install (see create-prefix.sh)
#   --ngen        afterwards precompile LookinBody's own .NET code (see apply-ngen.sh)
#   --check       only check the requirements
#
# You need your own copy of InBody's installer, and your own licence dongle to activate the program.
# Everything goes to ~/lookinbody-wine (INBODY_HOME) plus ~/Applications/LookinBody.app. No sudo.
# Every step can be re-run: finished steps are skipped. Read docs/install.md first.
#
# NOT TESTED end to end. The single steps are cleaned-up versions of what built the working setup; see
# "What is verified" in docs/install.md.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"
SETUP=""; PREFIX_OPTS=""; NGEN=0; CHECK=0
for a in "$@"; do
  case "$a" in
    --skip-ngen) PREFIX_OPTS=--skip-ngen ;;
    --ngen) NGEN=1 ;;
    --check) CHECK=1 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    -*) die "unknown option: $a" ;;
    *) SETUP="$a" ;;
  esac
done

step "0. requirements"
echo "macOS $(sw_vers -productVersion), $(uname -m)"
arch -x86_64 /usr/bin/true 2>/dev/null || die "Rosetta 2 is missing: softwareupdate --install-rosetta"
xcode-select -p >/dev/null 2>&1 || die "the Xcode Command Line Tools are missing: xcode-select --install"
need curl 7zz cabextract unshield winetricks x86_64-w64-mingw32-gcc i686-w64-mingw32-gcc
mkdir -p "$INBODY_HOME"
case "$INBODY_HOME" in *" "*) echo "WARNING: spaces in INBODY_HOME can break winetricks" ;; esac
free_gb="$(df -g "$INBODY_HOME" | awk 'NR==2{print $4}')"
echo "free disk space: ${free_gb} GB"
[ "${free_gb:-0}" -ge 10 ] || die "10 GB of free space is recommended for the build"
[ $CHECK = 1 ] && { echo "all requirements found"; exit 0; }
[ -n "$SETUP" ] || [ -f "$APPDIR/LB120.exe" ] || die "usage: $0 <LookinBody120 setup .exe> [options]"
[ -z "$(prefix_pids 'LB120\.exe')" ] || die "close LookinBody first"

step "1. Wine engine";             "$HERE/fetch-engine.sh"
step "2. prefix and .NET 4.8";     "$HERE/create-prefix.sh" $PREFIX_OPTS
step "3. LookinBody program files"
if [ -f "$APPDIR/LB120.exe" ]; then echo "already there"; else "$HERE/unpack-installer.sh" "$SETUP"; fi
step "4. Jet 4.0 and OLE DB"
if [ -f "$PFX/drive_c/windows/syswow64/msjet40.dll" ]; then echo "already there"; else "$HERE/install-jet.sh"; fi
"$HERE/install-jetfix.sh"
# These must be in place BEFORE LookinBody's first start: the first start builds its databases through ADOX.
step "5. Microsoft GDI+ and ADO/ADOX"
"$HERE/fetch-native.sh"
"$HERE/apply-native.sh" "$BOTTLE" "$NATIVE"
step "6. fonts and text smoothing"
if [ -f "$PFX/user.reg.prelook" ]; then echo "already applied"; else "$HERE/apply-look.sh" "$BOTTLE"; fi
step "7. 'InBody PDF' printer";    "$HERE/apply-printing.sh" "$BOTTLE"

step "8. tools in the bottle"
T="$PFX/inbody-tools"; mkdir -p "$T"; cp -f "$HERE"/tools/*.sh "$T/"; echo "$T"
"$WSRV" -k 2>/dev/null || true; "$WSRV" -w 2>/dev/null || true
rc=0; /bin/bash "$T/map-serial.sh" "$BOTTLE" || rc=$?
case $rc in
  0) ;;
  1) echo "no USB serial device plugged in; that is fine, the launcher checks again at every start" ;;
  *) echo "WARNING: map-serial.sh exit $rc" ;;
esac
if [ $NGEN = 1 ]; then step "precompile LookinBody"; "$HERE/apply-ngen.sh" "$BOTTLE"; fi

step "9. launcher"
mkdir -p "$LAUNCH_DIR"; "$HERE/make-launcher.sh" "$BOTTLE" "$LAUNCH_DIR"
echo
echo "Done. Plug in the dongle, then:  open \"$LAUNCH_DIR/LookinBody.app\""
echo "Log: ~/Library/Logs/LookinBody-wine.log"
echo "After the first start: re-run apply-printing.sh to preset the app's printer, install-daily-backup.sh for backups."
