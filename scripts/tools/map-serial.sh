#!/bin/bash
# map-serial.sh - make Mac USB serial devices (and USB HID devices) visible to the Windows app in a Wine bottle.
#
# Usage:  map-serial.sh <bottle> [options]
#   --dry-run         show what would be done, change nothing
#   --force           restart the bottle's Wine session even if the app is running (closes LookinBody!)
#   --keep-running    leave the freshly started Wine session running after verification
#   --first N         lowest COM number to hand out (default 3; COM1/COM2 are left alone like on a real PC)
#   --include-other   also map non-USB, non-Bluetooth cu devices (PCI/Thunderbolt serial adapters etc.)
#   --include-all     also map Bluetooth / debug cu devices (TEST ONLY - lets you test without a USB dongle)
#   --add /dev/X      map an explicit device path as well (TEST ONLY, e.g. a pseudo-terminal /dev/ttys004)
#   --hid             also set winebus "Enable SDL"=0 so Wine exposes all macOS HID devices (not needed for InBody)
#
# What it does (idempotent - safe to run before every launch of the app):
#   1. Finds every /dev/cu.* device and asks IOKit (ioreg) what it is. Only USB serial devices are selected by
#      default (usbserial*, usbmodem*, SLAB_USBtoUART*, wchusbserial*, or anything whose IOKit parent is USB).
#      Bluetooth-Incoming-Port, debug-console and wireless/Bluetooth ports are skipped: LookinBody tries the
#      ports one after another and gives up after some seconds, so the list must stay short.
#   2. Gives each a COM number. A device that already has a COM port keeps it; new ones get the lowest free number.
#   3. Writes HKLM\Software\Wine\Ports "COMn"="/dev/cu.X" (the ONLY thing this Wine build honours - it creates
#      \DosDevices\COMn and HKLM\HARDWARE\DEVICEMAP\SERIALCOMM from it when the Wine session starts), deletes
#      values whose device is gone, removes stale dosdevices/comN symlinks and writes matching symlinks.
#   4. Restarts this bottle's wineserver (only this bottle) so the change takes effect, then verifies with
#      'wine reg query HKLM\HARDWARE\DEVICEMAP\SERIALCOMM' - that is what .NET SerialPort.GetPortNames() reads.
# Log: ~/Library/Logs/inbody-map-serial.log (and stdout). No sudo, no DYLD_*, never touches other Wine bottles.
# Exit: 0 = ok and verified, 1 = nothing to map, 3 = registry write failed, 4 = verification failed,
#       5 = app running (rerun with --force or quit LookinBody first).

set -u
APP=""; INCLUDE_ALL=0; INCLUDE_OTHER=0; DRY=0; DO_HID=0; KEEP=0; FIRST=3; FORCE=0; EXTRA=()
while [ $# -gt 0 ]; do
  case "$1" in
    --include-all) INCLUDE_ALL=1 ;;
    --dry-run) DRY=1 ;;
    --hid) DO_HID=1 ;;
    --no-hid) DO_HID=0 ;;
    --force) FORCE=1 ;;
    --include-other) INCLUDE_OTHER=1 ;;
    --add) shift; EXTRA+=("$1") ;;
    --keep-running) KEEP=1 ;;
    --first) shift; FIRST="$1" ;;
    -h|--help) sed -n '2,27p' "$0"; exit 0 ;;
    *) APP="$1" ;;
  esac
  shift
done

if [ -z "$APP" ]; then
  APP="${INBODY_HOME:-$HOME/lookinbody-wine}/bottle"
fi
[ -n "$APP" ] && [ -d "$APP/Contents" ] || { echo "ERROR: give the path to the bottle (not found: '${APP}')"; exit 2; }
APP="$(cd "$APP" && pwd)"
PREFIX="$APP/Contents"
ENGINE="$PREFIX/Frameworks/wswine.bundle/bin"
WINE="$ENGINE/wine"; WINESERVER="$ENGINE/wineserver"
[ -x "$WINE" ] || { echo "ERROR: Wine engine not found at $WINE"; exit 2; }
DOSDEV="$PREFIX/dosdevices"

LOG="$HOME/Library/Logs/inbody-map-serial.log"
mkdir -p "$HOME/Library/Logs"
log() { echo "$*"; echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }
log "=== map-serial.sh $(date) prefix=$PREFIX include_all=$INCLUDE_ALL dry_run=$DRY"

# ---------- 1. discover cu devices with their IOKit ancestry ----------
# Output lines: /dev/cu.X <TAB> kind(usb|bluetooth|debug|other) <TAB> vid:pid <TAB> product
discover() {
  ioreg -p IOService -l -w0 2>/dev/null | LC_ALL=C grep -aE '\+-o |"(idVendor|idProduct|USB Product Name|IOCalloutDevice)" = ' | awk '
    function hx(v) { return sprintf("%04x", v+0) }
    /\+-o / {
      d = index($0, "+-o"); cls = $0; sub(/.*<class /, "", cls); sub(/,.*/, "", cls)
      nm = $0; sub(/.*\+-o /, "", nm); sub(/  <class.*/, "", nm)
      cdepth = d; C[d] = cls " " nm; V[d] = ""; P[d] = ""; N[d] = ""
      for (k in C) if (k+0 > d) delete C[k]
      next
    }
    /"idVendor" = /  { v=$0; sub(/.*= /,"",v); V[cdepth]=hx(v) }
    /"idProduct" = / { v=$0; sub(/.*= /,"",v); P[cdepth]=hx(v) }
    /"USB Product Name" = / { v=$0; sub(/.*= "/,"",v); sub(/"$/,"",v); N[cdepth]=v }
    /"IOCalloutDevice" = / {
      dev=$0; sub(/.*= "/,"",dev); sub(/"$/,"",dev)
      kind="other"; vid=""; pid=""; prod=""
      for (k = cdepth; k > 0; k--) if (k in C) {
        if (C[k] ~ /USB/ && kind != "bluetooth") kind="usb"
        if (C[k] ~ /[Bb]luetooth/) kind="bluetooth"
        if (C[k] ~ /UART|OnboardSerial/ && kind == "other") kind="debug"
        if (vid == "" && V[k] != "") { vid=V[k]; pid=P[k]; prod=N[k] }
      }
      if (kind == "other" && dev ~ /debug-console|wlan-debug/) kind="debug"
      printf "%s\t%s\t%s\t%s\n", dev, kind, (vid=="" ? "-" : vid ":" pid), (prod=="" ? "-" : prod)
    }'
}
DISC="$(discover)"
SELECTED=()   # /dev/cu.* paths to map
for dev in /dev/cu.*; do
  [ -e "$dev" ] || continue
  line="$(printf '%s\n' "$DISC" | awk -F'\t' -v d="$dev" '$1==d' | head -1)"
  kind="$(printf '%s' "$line" | cut -f2)"; idp="$(printf '%s' "$line" | cut -f3)"; prod="$(printf '%s' "$line" | cut -f4)"
  base="${dev#/dev/cu.}"
  if [ -z "$kind" ]; then   # not in ioreg (should not happen) -> classify by name
    case "$base" in
      usbserial*|usbmodem*|SLAB_USBtoUART*|wchusbserial*|*usb*|*USB*) kind="usb" ;;
      Bluetooth*|*-WirelessiAP|*AirPods*) kind="bluetooth" ;;
      debug-console|wlan-debug|MALS|SOC) kind="debug" ;;
      *) kind="other" ;;
    esac
  fi
  case "$base" in usbserial*|usbmodem*|SLAB_USBtoUART*|wchusbserial*) kind="usb" ;; esac
  if [ "$kind" = "usb" ] || { [ "$kind" = "other" ] && [ $INCLUDE_OTHER -eq 1 ]; } || [ $INCLUDE_ALL -eq 1 ]; then
    SELECTED+=("$dev"); log "  found  $dev  kind=$kind usb_id=${idp:--} product=${prod:--}  -> WILL MAP"
  else
    log "  found  $dev  kind=$kind  -> skipped (not USB)"
  fi
done
for dev in "${EXTRA[@]:-}"; do
  [ -n "$dev" ] || continue
  if [ -e "$dev" ]; then SELECTED+=("$dev"); log "  extra  $dev  (--add, test) -> WILL MAP"; else log "  extra  $dev does not exist - ignored"; fi
done
[ ${#SELECTED[@]} -eq 0 ] && log "  no USB serial devices present (is the dongle plugged in? check 'ls /dev/cu.*')"

# ---------- 2. existing mapping (symlinks) ----------
is_selected() { local s; for s in "${SELECTED[@]:-}"; do [ "$s" = "$1" ] && return 0; done; return 1; }
declare -a COMDEV    # COMDEV[n] = /dev/cu.X  (final mapping)
declare -a USED      # USED[n]=1 if number taken by something we keep
STALE_LINKS=()
for l in "$DOSDEV"/com*; do
  [ -L "$l" ] || continue
  n="${l##*/com}"; case "$n" in ''|*[!0-9]*) continue ;; esac
  tgt="$(readlink "$l")"
  if is_selected "$tgt" && [ -z "${COMDEV[$n]:-}" ]; then
    COMDEV[$n]="$tgt"; USED[$n]=1
  elif [ ! -e "$tgt" ] || [[ "$tgt" == /dev/* ]]; then
    STALE_LINKS+=("$l")
  else
    USED[$n]=1; log "  keeping non-USB mapping com$n -> $tgt (not managed by this script)"
  fi
done
# ---------- 3. assign numbers to new devices ----------
for dev in "${SELECTED[@]:-}"; do
  [ -n "$dev" ] || continue
  have=0; for n in "${!COMDEV[@]}"; do [ "${COMDEV[$n]}" = "$dev" ] && have=1; done
  [ $have -eq 1 ] && continue
  n=$FIRST; while [ -n "${USED[$n]:-}" ]; do n=$((n+1)); done
  COMDEV[$n]="$dev"; USED[$n]=1
done

# ---------- 4. wine session handling ----------
export WINEPREFIX="$PREFIX" WINEDEBUG=-all
read DEVHEX INOHEX < <(stat -f '%d %i' "$PREFIX" | awk '{printf "%x %x\n", $1, $2}')
SOCK="/tmp/.wine-$(id -u)/server-$DEVHEX-$INOHEX/socket"
WAS_RUNNING=0; [ -S "$SOCK" ] && WAS_RUNNING=1
if [ $WAS_RUNNING -eq 1 ] && [ $DRY -eq 0 ]; then
  if [ $FORCE -eq 1 ]; then
    log "  Wine session of this bottle is running - stopping it (--force)"; "$WINESERVER" -k >/dev/null 2>&1; sleep 1
  else
    log "ERROR: this bottle's Wine session is running (LookinBody open?). Quit LookinBody and rerun, or add --force."
    exit 5
  fi
fi

# existing Wine\Ports values
PORTS_NOW="$("$WINE" reg query 'HKLM\Software\Wine\Ports' 2>/dev/null | tr -d '\r' | awk '$2=="REG_SZ" && toupper($1) ~ /^COM[0-9]+$/ {print toupper($1) "\t" $3}')"

# ---------- 5. build registry file ----------
REG="$(mktemp -t inbody_ports).reg"
{
  echo "Windows Registry Editor Version 5.00"; echo
  echo "[HKEY_LOCAL_MACHINE\\Software\\Wine\\Ports]"
  while IFS=$'\t' read -r name val; do
    [ -n "$name" ] || continue
    n="${name#COM}"
    if [ -z "${COMDEV[$n]:-}" ] && { [ ! -e "$val" ] || [[ "$val" == /dev/* ]]; }; then
      echo "\"$name\"=-"
    fi
  done <<< "$PORTS_NOW"
  for n in "${!COMDEV[@]}"; do echo "\"COM$n\"=\"${COMDEV[$n]}\""; done
  echo
  echo "[-HKEY_LOCAL_MACHINE\\HARDWARE\\DEVICEMAP\\SERIALCOMM]"
  echo "[HKEY_LOCAL_MACHINE\\HARDWARE\\DEVICEMAP\\SERIALCOMM]"
  for n in "${!COMDEV[@]}"; do echo "\"\\\\Device\\\\Serial$((n-1))\"=\"COM$n\""; done
  # keep non-managed symlinked ports listed too
  for n in "${!USED[@]}"; do [ -z "${COMDEV[$n]:-}" ] && echo "\"\\\\Device\\\\Serial$((n-1))\"=\"COM$n\""; done
  if [ $DO_HID -eq 1 ]; then
    echo; echo "[HKEY_LOCAL_MACHINE\\System\\CurrentControlSet\\Services\\winebus]"; echo "\"Enable SDL\"=dword:00000000"
  fi
} > "$REG"

if [ $DRY -eq 1 ]; then
  log "DRY RUN - would remove: ${STALE_LINKS[*]:-(nothing)}"; log "DRY RUN - registry file:"; cat "$REG"
  for n in "${!COMDEV[@]}"; do log "  WOULD MAP COM$n -> ${COMDEV[$n]}"; done
  rm -f "$REG"; exit 0
fi

# ---------- 6. apply ----------
for l in "${STALE_LINKS[@]:-}"; do [ -n "$l" ] && { log "  removing stale ${l##*/} -> $(readlink "$l")"; rm -f "$l"; }; done
for n in "${!COMDEV[@]}"; do ln -sfn "${COMDEV[$n]}" "$DOSDEV/com$n"; done
if "$WINE" reg import "$REG" >/dev/null 2>&1; then log "  registry updated (Wine\\Ports, SERIALCOMM$( [ $DO_HID -eq 1 ] && echo ', winebus Enable SDL=0'))"
else log "  ERROR: 'wine reg import' failed (file kept: $REG)"; exit 3; fi
rm -f "$REG"
# Restart this bottle's session so mountmgr rebuilds \DosDevices\COMn + SERIALCOMM from Wine\Ports, then verify.
"$WINESERVER" -k >/dev/null 2>&1; sleep 1
SC="$("$WINE" reg query 'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM' 2>/dev/null | tr -d '\r' | awk '$2=="REG_SZ"{print $3 "\t" $1}')"
[ $KEEP -eq 0 ] && "$WINESERVER" -k >/dev/null 2>&1

# ---------- 7. report ----------
RC=0
if [ ${#COMDEV[@]} -eq 0 ]; then
  log "RESULT: no COM ports mapped (plug the dongle in and rerun)"; RC=1
else
  for n in "${!COMDEV[@]}"; do
    if printf '%s\n' "$SC" | grep -q "^COM$n	"; then log "MAPPED  COM$n -> ${COMDEV[$n]}   (SERIALCOMM verified)"
    else log "MAPPED  COM$n -> ${COMDEV[$n]}   but NOT in SERIALCOMM after restart!"; RC=4; fi
  done
  log "SERIALCOMM now: $(printf '%s' "$SC" | cut -f1 | tr '\n' ' ')"
  [ $RC -eq 0 ] && log "RESULT: OK - ${#COMDEV[@]} COM port(s) mapped and verified" || log "RESULT: FAIL - verification failed"
fi
exit $RC
