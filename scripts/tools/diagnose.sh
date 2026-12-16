#!/bin/bash
# diagnose.sh [bottle] [--no-wine] - diagnostics for the InBody USB dongle and the Wine bottle.
#   --no-wine  skip running portlist.exe inside Wine
# It does not talk to the dongle beyond opening and closing its COM port (portlist.exe). No sudo needed.
# portlist.exe is optional: build it with build-diagnostics.sh.
# Writes ./diag-<timestamp>.txt and prints a PASS/FAIL summary. The report contains file paths (your user name),
# USB device names and the end of the app's Wine log: read it before you share it.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
APP=""; NOWINE=0
for a in "$@"; do case "$a" in --no-wine) NOWINE=1 ;; -h|--help) sed -n '2,7p' "$0"; exit 0 ;; *) APP="$a" ;; esac; done
if [ -z "$APP" ]; then
  if [ -d "$HERE/../../Contents" ]; then APP="$(cd "$HERE/../.." && pwd -P)"      # running from inside the bottle
  else APP="${INBODY_HOME:-$HOME/lookinbody-wine}/bottle"; fi
fi
OUT="$PWD/diag-$(date +%Y%m%d-%H%M%S).txt"
SUM=()
pass() { SUM+=("PASS  $*"); }
fail() { SUM+=("FAIL  $*"); }
info() { SUM+=("INFO  $*"); }
sec() { echo; echo "==================== $* ===================="; }

driver_for() {  # vid -> human hint
  case "$1" in
    10c4) echo "Silicon Labs CP210x - needs the Silicon Labs VCP driver (CP210x macOS driver) installed + allowed in Security & Privacy; device shows as /dev/cu.SLAB_USBtoUART*" ;;
    0403) echo "FTDI - built into macOS (AppleUSBFTDI); shows as /dev/cu.usbserial-*" ;;
    1a86) echo "WCH CH34x - built into macOS 11+ (AppleUSBCHCOM); shows as /dev/cu.usbserial-* (or wchusbserial* with WCH driver)" ;;
    067b) echo "Prolific PL2303 - needs Prolific driver on macOS 12; shows as /dev/cu.usbserial-*" ;;
    *) echo "unknown vendor - check if a /dev/cu.* device appears when plugged in" ;;
  esac
}

{
echo "InBody/Wine diagnostics  $(date)   bottle=$APP"
sec "macOS"
sw_vers; uname -m

sec "USB devices (ioreg -p IOUSB)"
USBLIST="$(ioreg -p IOUSB -l -w0 2>/dev/null | awk '
  /\+-o /{ if (name!="") printf "%s  VID=%s PID=%s  %s\n", name, vid, pid, prod; name=$0; sub(/.*\+-o /,"",name); sub(/  <class.*/,"",name); vid="-"; pid="-"; prod="" }
  /"idVendor" = /{ v=$0; sub(/.*= /,"",v); vid=sprintf("%04x", v+0) }
  /"idProduct" = /{ v=$0; sub(/.*= /,"",v); pid=sprintf("%04x", v+0) }
  /"USB Product Name" = /{ v=$0; sub(/.*= /,"",v); prod=v }
  /"USB Vendor Name" = /{ v=$0; sub(/.*= /,"",v); prod=prod " vendor=" v }
  END{ if (name!="") printf "%s  VID=%s PID=%s  %s\n", name, vid, pid, prod }')"
echo "$USBLIST"
CAND=0
for vid in 10c4 0403 1a86 067b; do
  if echo "$USBLIST" | grep -q "VID=$vid "; then
    CAND=1; echo "  -> VID $vid: $(driver_for $vid)"
  fi
done
if [ $CAND -eq 1 ]; then pass "USB serial-type device present ($(echo "$USBLIST" | grep -oE 'VID=(10c4|0403|1a86|067b) PID=[0-9a-f]+' | tr '\n' ' '))"
else fail "no known USB-serial chip (CP210x/FTDI/CH34x/PL2303) on USB - dongle not plugged in, bad cable/hub, or unknown chip (see list)"; fi

sec "/dev/cu.* devices"
ls -l /dev/cu.* 2>&1
USBCU="$(ls /dev/cu.* 2>/dev/null | grep -vE 'Bluetooth|debug-console|wlan-debug|MALS|SOC|WirelessiAP')"
if [ -n "$USBCU" ]; then pass "USB serial device node(s): $(echo $USBCU)"; else fail "no USB /dev/cu.* device - macOS has no driver for the dongle (CP210x needs Silicon Labs VCP driver)"; fi

sec "kernel / driver extensions (serial)"
kextstat 2>/dev/null | grep -iE 'serial|silabs|ftdi|prolific|wch|usbcdc' || echo "(no matching kexts listed)"
systemextensionsctl list 2>/dev/null | grep -iE 'serial|silabs|ftdi|wch|prolific' || echo "(no matching system extensions)"

if [ -n "$APP" ] && [ -d "$APP/Contents" ]; then
  PREFIX="$APP/Contents"; ENGINE="$PREFIX/Frameworks/wswine.bundle/bin"
  sec "Wine COM mappings"
  ls -l "$PREFIX/dosdevices" 2>&1 | grep -i ' com' || echo "(no dosdevices/comN symlinks)"
  echo "-- system.reg [Software\\Wine\\Ports]:"
  awk '/^\[Software\\\\Wine\\\\Ports\]/{f=1;next} /^\[/{f=0} f && /COM/' "$PREFIX/system.reg"
  MAPPED="$(awk '/^\[Software\\\\Wine\\\\Ports\]/{f=1;next} /^\[/{f=0} f && /COM/' "$PREFIX/system.reg")"
  if [ -n "$MAPPED" ]; then
    pass "Wine\\Ports has COM mapping(s): $(echo $MAPPED)"
    for dev in $(echo "$MAPPED" | sed -E 's/.*="([^"]*)".*/\1/'); do [ -e "$dev" ] || fail "mapped device $dev does not exist (stale - rerun map-serial.sh)"; done
  else fail "no COM port mapped in Wine - run: map-serial.sh \"$APP\""; fi

  if [ $NOWINE -eq 0 ]; then
    sec "Inside Wine: portlist.exe"
    if [ ! -f "$HERE/portlist.exe" ]; then
      echo "portlist.exe not built"; info "COM port open test skipped (run build-diagnostics.sh to enable it)"
    elif pgrep -f 'LB120\.exe' >/dev/null 2>&1; then
      echo "LookinBody is running - skipping Wine tests (they would share its session)"; info "Wine tests skipped (LookinBody running)"
    else
      D="$PREFIX/drive_c/inbody-diag"; mkdir -p "$D"
      cp "$HERE/portlist.exe" "$D/"
      export WINEPREFIX="$PREFIX" WINEDEBUG=-all
      "$ENGINE/wine" reg add 'HKCU\Software\Wine\WineDbg' /v ShowCrashDialog /t REG_DWORD /d 0 /f >/dev/null 2>&1
      PL="$( cd "$D" && "$ENGINE/wine" 'C:\inbody-diag\portlist.exe' 2>&1 | grep -v fixme )"; echo "$PL"
      echo "$PL" | grep -q 'OPEN OK' && pass "portlist: a COM port opens at 115200 under Wine" || fail "portlist: no COM port opened under Wine"
      echo "$PL" | grep -q 'page fault' && fail "portlist CRASHED inside Wine (serial event-wait crash, see report)"
      echo "$PL" | grep -q 'GetPortNames(): 0' && fail "SerialPort.GetPortNames() is empty"
      "$ENGINE/wineserver" -k >/dev/null 2>&1
    fi
  fi
else
  fail "bottle not found - pass its path as first argument"
fi

sec "LookinBody-wine.log (last 200 lines)"
tail -n 200 "$HOME/Library/Logs/LookinBody-wine.log" 2>&1

sec "map-serial log (last 40 lines)"
tail -n 40 "$HOME/Library/Logs/inbody-map-serial.log" 2>&1

sec "SUMMARY"
for s in "${SUM[@]}"; do echo "$s"; done
} > "$OUT" 2>&1

echo "Report written to: $OUT"
awk '/==================== SUMMARY/{f=1;next} f' "$OUT"
grep -q '^FAIL' "$OUT" && { echo "OVERALL: FAIL (see $OUT)"; exit 1; } || { echo "OVERALL: PASS"; exit 0; }
