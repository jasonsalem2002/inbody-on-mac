#!/bin/bash
# dongle-watch.sh - runs beside LookinBody (started/stopped by the launcher). Read-only.
# Alerts if the InBody USB Bluetooth dongle drops or re-enumerates: LookinBody keeps a dead
# COM-port handle after a USB drop and only reconnects after a restart.
GLOB="${DONGLE_GLOB:-/dev/cu.usbserial-*}"; INT="${DONGLE_INTERVAL:-3}"; LOG="${DONGLE_LOG:-$HOME/Library/Logs/LookinBody-wine.log}"
log(){ echo "$(date '+%F %T') [dongle] $*" >> "$LOG"; }
sig(){ local s=""; for d in $GLOB; do [ -e "$d" ] && s="$s $(basename "$d"):$(stat -f '%i' "$d")"; done; echo "$s"; }
alert(){ [ -n "${DONGLE_TEST:-}" ] && { echo "ALERT: $1"; return; }
  /usr/bin/osascript -e "display alert \"InBody dongle\" message \"$1\" as warning giving up after 600" >/dev/null 2>&1 & }
base="$(sig)"; state=ok; log "watching:${base:- none}"
while :; do
  sleep "$INT"; now="$(sig)"
  if [ -z "$now" ]; then
    [ "$state" = gone ] || { state=gone; log "dongle disconnected"; alert "The InBody USB dongle was disconnected. Plug it back in firmly (avoid loose adapters)."; }
  elif [ "$now" != "$base" ]; then
    log "dongle reconnected/changed ($base -> $now)"; state=ok; base="$now"
    alert "The InBody dongle reconnected. Close LookinBody and open it again so it can reach the scale."
  elif [ "$state" = gone ]; then state=ok
  fi
done
