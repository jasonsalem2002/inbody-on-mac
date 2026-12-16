#!/bin/bash
# apply-look.sh <bottle>
# Idempotent "look & feel" tuning for LookinBody 120 under Wine.
#  - anti-aliased text (grayscale by default; CLEARTYPE=1 for RGB subpixel)
#  - font substitutes for faces the app asks for but macOS/Wine lack (Dotum, Gulim, Calibri, Segoe UI, ...)
#  - only with THEME_OFF=1: Wine's "light" visual style off -> classic, neutral Windows system colours
#  - crash dialogs off
# Re-running is harmless: every value is set with `reg add /f` (overwrite). Undo: undo-look.sh <bottle>.
set -euo pipefail
APP="${1:?usage: apply-look.sh <bottle>}"
P="$(cd "$APP/Contents" && pwd)"
E="$P/Frameworks/wswine.bundle/bin"
[ -x "$E/wine" ] || { echo "no engine at $E" >&2; exit 1; }
export WINEPREFIX="$P" WINEDEBUG=-all
R() { "$E/wine" reg add "$@" /f >/dev/null; }

# stop only this prefix's wineserver so the .reg files are flushed and stable
"$E/wineserver" -k 2>/dev/null || true; sleep 1
# 0. backup the registry once (used by undo-look.sh)
for f in user.reg system.reg; do [ -f "$P/$f.prelook" ] || cp -p "$P/$f" "$P/$f.prelook"; done

# 1. no crash dialogs
R 'HKCU\Software\Wine\WineDbg' /v ShowCrashDialog /t REG_DWORD /d 0

# 2. font smoothing
D='HKCU\Control Panel\Desktop'
if [ "${CLEARTYPE:-0}" = 1 ]; then TYPE=2; else TYPE=1; fi   # 1=standard(grayscale AA) 2=ClearType
R "$D" /v FontSmoothing            /t REG_SZ    /d 2
R "$D" /v FontSmoothingType        /t REG_DWORD /d $TYPE
R "$D" /v FontSmoothingGamma       /t REG_DWORD /d 1400
R "$D" /v FontSmoothingOrientation /t REG_DWORD /d 1

# 3. font substitutes (HKLM FontSubstitutes = Windows-standard mechanism, Wow6432Node is a link to it)
FS='HKLM\Software\Microsoft\Windows NT\CurrentVersion\FontSubstitutes'
sub() { R "$FS" /v "$1" /t REG_SZ /d "$2"; }
# Korean faces used by several LBPC UI dlls -> Apple SD Gothic Neo (macOS, has Hangul + Latin)
sub "Dotum"            "Apple SD Gothic Neo"
sub "DotumChe"         "Apple SD Gothic Neo"
sub "Gulim"            "Apple SD Gothic Neo"
sub "GulimChe"         "Apple SD Gothic Neo"
sub "Malgun Gothic"    "Apple SD Gothic Neo"
sub "돋움"              "Apple SD Gothic Neo"
sub "굴림"              "Apple SD Gothic Neo"
sub "맑은 고딕"          "Apple SD Gothic Neo"
# Office / Vista-era faces not shipped on macOS -> closest metric-ish macOS faces
sub "Calibri"          "Arial"
sub "Segoe UI"         "Tahoma"
sub "Segoe UI Semibold" "Tahoma"
sub "Meiryo"           "Hiragino Sans"
sub "Meiryo UI"        "Hiragino Sans"
sub "Microsoft YaHei"  "PingFang SC"
sub "Noto Sans"        "Arial"
# (Arial, Arial Narrow, Microsoft Sans Serif, Tahoma, Verdana, Times New Roman, Courier New, Trebuchet MS
#  are real macOS fonts in /System/Library/Fonts/Supplemental and need no mapping.)

# 4. optional (THEME_OFF=1): turn the Wine visual style off -> plain classic controls, standard Windows colours
if [ "${THEME_OFF:-0}" = 1 ]; then
TM='HKCU\Software\Microsoft\Windows\CurrentVersion\ThemeManager'
R "$TM" /v ThemeActive /t REG_SZ /d 0
C='HKCU\Control Panel\Colors'
col() { R "$C" /v "$1" /t REG_SZ /d "$2"; }
# Windows "Windows Standard"/2000 palette, softened title bars (title bars are drawn by macOS anyway)
col ActiveBorder "212 208 200";  col ActiveTitle "10 36 106";   col AppWorkspace "128 128 128"
col Background "58 110 165";     col ButtonAlternateFace "181 181 181"; col ButtonDkShadow "64 64 64"
col ButtonFace "240 240 240";    col ButtonHilight "255 255 255"; col ButtonLight "227 227 227"
col ButtonShadow "160 160 160";  col ButtonText "0 0 0";         col GradientActiveTitle "166 202 240"
col GradientInactiveTitle "192 192 192"; col GrayText "109 109 109"; col Hilight "0 120 215"
col HilightText "255 255 255";   col HotTrackingColor "0 102 204"; col InactiveBorder "244 247 252"
col InactiveTitle "191 205 219"; col InactiveTitleText "0 0 0";  col InfoText "0 0 0"
col InfoWindow "255 255 225";    col Menu "240 240 240";         col MenuBar "240 240 240"
col MenuHilight "0 120 215";     col MenuText "0 0 0";           col Scrollbar "200 200 200"
col TitleText "255 255 255";     col Window "255 255 255";       col WindowFrame "100 100 100"
col WindowText "0 0 0"
fi

"$E/wineserver" -w 2>/dev/null || true
echo "look applied to $P"
