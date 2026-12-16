#!/bin/bash
# undo-look.sh <bottle> : revert apply-look.sh
# Note: the snapshot is the whole registry from before apply-look.sh. Registry changes made after that are
# lost, so undo the look before you install anything else, or re-run the other install scripts afterwards.
# Preferred: restore the registry snapshot apply-look.sh saved (user.reg.prelook / system.reg.prelook).
# Fallback (no snapshot): put back the stock values of this prefix with reg add/delete.
set -euo pipefail
APP="${1:?usage: undo-look.sh <bottle>}"
P="$(cd "$APP/Contents" && pwd)"
E="$P/Frameworks/wswine.bundle/bin"
export WINEPREFIX="$P" WINEDEBUG=-all
"$E/wineserver" -k 2>/dev/null || true   # only this prefix's server
if [ -f "$P/user.reg.prelook" ] && [ -f "$P/system.reg.prelook" ]; then
  mv -f "$P/user.reg.prelook" "$P/user.reg"
  mv -f "$P/system.reg.prelook" "$P/system.reg"
  echo "registry restored from snapshot in $P"; exit 0
fi
R() { "$E/wine" reg "$@" /f >/dev/null 2>&1 || true; }
D='HKCU\Control Panel\Desktop'
R add "$D" /v FontSmoothing /t REG_SZ /d 2
R add "$D" /v FontSmoothingType /t REG_DWORD /d 1
R add "$D" /v FontSmoothingGamma /t REG_DWORD /d 0
R add "$D" /v FontSmoothingOrientation /t REG_DWORD /d 1
FS='HKLM\Software\Microsoft\Windows NT\CurrentVersion\FontSubstitutes'
for v in Dotum DotumChe Gulim GulimChe "Malgun Gothic" "돋움" "굴림" "맑은 고딕" Calibri "Segoe UI" \
         "Segoe UI Semibold" Meiryo "Meiryo UI" "Microsoft YaHei" "Noto Sans"; do R delete "$FS" /v "$v"; done
R add 'HKCU\Software\Microsoft\Windows\CurrentVersion\ThemeManager' /v ThemeActive /t REG_SZ /d 1
"$E/wineserver" -w 2>/dev/null || true
echo "stock look values restored in $P (Control Panel\\Colors left as set)"
