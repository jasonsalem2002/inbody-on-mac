#!/bin/sh
# apply-printing.sh <bottle>
#
# Adds a Wine-only virtual printer "InBody PDF" to the bottle (no CUPS/system
# change). Anything printed to it is converted PostScript -> PDF by
# print/pdfprint.sh and saved to a folder on the Mac
# (default ~/Documents/InBody PDFs), then optionally opened in Preview so the
# user can print it to any Mac printer through the native macOS dialog.
# Also writes it into LookinBody's Settings.xml PRINTER_NAME if that is empty
# (skip with INBODY_SET_APP_PRINTER=0).
#
# Idempotent: re-running rewrites the same files/keys.
# Settings (edit after install): <bottle>/Contents/inbody-print/config
#   OUTDIR=<mac folder>   OPEN=1|0   (OPEN=1 opens each PDF in Preview)
set -eu

APP="${1:?usage: $0 <bottle>}"
PREFIX="$(cd "$APP/Contents" && pwd)"
ENGINE="$PREFIX/Frameworks/wswine.bundle/bin"
WINE="$ENGINE/wine"
[ -x "$WINE" ] || { echo "wine engine not found: $WINE" >&2; exit 1; }

PRN="InBody PDF"
DIR="$PREFIX/inbody-print"
mkdir -p "$DIR"

# --- 1. converter (reads PostScript on stdin) ---------------------------
SRC="$(cd "$(dirname "$0")" && pwd)/print"
cp -f "$SRC/pdfprint.sh" "$DIR/pdfprint.sh"
chmod 755 "$DIR/pdfprint.sh"
[ -f "$DIR/config" ] || cp "$SRC/config" "$DIR/config"

# --- 2. PPD for the virtual printer (generic colour PostScript) ---------
for arch in w32x86 x64; do
  d="$PREFIX/drive_c/windows/system32/spool/drivers/$arch/3"
  mkdir -p "$d"
  cat > "$d/InBody_PDF.ppd" <<'EOP'
*PPD-Adobe: "4.3"
*FormatVersion: "4.3"
*FileVersion: "1.0"
*LanguageVersion: English
*LanguageEncoding: ISOLatin1
*PCFileName: "INBPDF.PPD"
*Manufacturer: "InBody"
*Product: "(InBody PDF)"
*ModelName: "InBody PDF"
*ShortNickName: "InBody PDF"
*NickName: "InBody PDF"
*PSVersion: "(3010.000) 0"
*LanguageLevel: "3"
*ColorDevice: True
*DefaultColorSpace: RGB
*FileSystem: False
*Throughput: "1"
*LandscapeOrientation: Plus90
*TTRasterizer: Type42
*DefaultResolution: 600dpi
*OpenUI *PageSize/Media Size: PickOne
*OrderDependency: 10 AnySetup *PageSize
*DefaultPageSize: A4
*PageSize A4/A4: "<</PageSize[595 842]/ImagingBBox null>>setpagedevice"
*PageSize Letter/US Letter: "<</PageSize[612 792]/ImagingBBox null>>setpagedevice"
*PageSize Legal/US Legal: "<</PageSize[612 1008]/ImagingBBox null>>setpagedevice"
*PageSize A5/A5: "<</PageSize[420 595]/ImagingBBox null>>setpagedevice"
*PageSize B5/JIS B5: "<</PageSize[516 729]/ImagingBBox null>>setpagedevice"
*CloseUI: *PageSize
*OpenUI *PageRegion: PickOne
*OrderDependency: 10 AnySetup *PageRegion
*DefaultPageRegion: A4
*PageRegion A4/A4: "<</PageSize[595 842]/ImagingBBox null>>setpagedevice"
*PageRegion Letter/US Letter: "<</PageSize[612 792]/ImagingBBox null>>setpagedevice"
*PageRegion Legal/US Legal: "<</PageSize[612 1008]/ImagingBBox null>>setpagedevice"
*PageRegion A5/A5: "<</PageSize[420 595]/ImagingBBox null>>setpagedevice"
*PageRegion B5/JIS B5: "<</PageSize[516 729]/ImagingBBox null>>setpagedevice"
*CloseUI: *PageRegion
*DefaultImageableArea: A4
*ImageableArea A4/A4: "0 0 595 842"
*ImageableArea Letter/US Letter: "0 0 612 792"
*ImageableArea Legal/US Legal: "0 0 612 1008"
*ImageableArea A5/A5: "0 0 420 595"
*ImageableArea B5/JIS B5: "0 0 516 729"
*DefaultPaperDimension: A4
*PaperDimension A4/A4: "595 842"
*PaperDimension Letter/US Letter: "612 792"
*PaperDimension Legal/US Legal: "612 1008"
*PaperDimension A5/A5: "420 595"
*PaperDimension B5/JIS B5: "516 729"
*DefaultFont: Courier
*Font Courier: Standard "(002.004S)" Standard ROM
*Font Helvetica: Standard "(001.006S)" Standard ROM
*Font Times-Roman: Standard "(001.007S)" Standard ROM
EOP
done

# --- 3. registry: driver, printer, pipe port, default -------------------
# Pipe port: prefer $WINEPREFIX (set by the launcher) so the bundle can move;
# fall back to the path at install time.
PORT="|sh \"\${WINEPREFIX:-$PREFIX}/inbody-print/pdfprint.sh\""
esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
REG="$DIR/inbody_pdf.reg"
{
  echo 'REGEDIT4'
  for env in "Windows NT x86" "Windows x64"; do
    echo
    echo "[HKEY_LOCAL_MACHINE\\System\\CurrentControlSet\\Control\\Print\\Environments\\$env\\Drivers\\Version-3\\$PRN]"
    echo '"Configuration File"="wineps.drv"'
    echo '"Data File"="InBody_PDF.ppd"'
    echo '"Datatype"="RAW"'
    echo '"Driver"="wineps.drv"'
    echo '"Help File"=""'
    echo '"Monitor"=""'
    echo '"Print Processor"="wineps"'
    echo '"Version"=dword:00000003'
  done
  echo
  echo "[HKEY_LOCAL_MACHINE\\System\\CurrentControlSet\\Control\\Print\\Printers\\$PRN]"
  echo '"Attributes"=dword:00000004'
  echo '"Datatype"="RAW"'
  echo '"Default Priority"=dword:00000000'
  echo '"Description"="Saves to PDF on the Mac (InBody)"'
  echo '"Location"="Mac"'
  echo "\"Name\"=\"$PRN\""
  echo '"Parameters"=""'
  echo "\"Port\"=\"$(esc "$PORT")\""
  echo '"Print Processor"="wineps"'
  echo "\"Printer Driver\"=\"$PRN\""
  echo '"Priority"=dword:00000001'
  echo '"Separator File"=""'
  echo '"Share Name"=""'
  echo '"Status"=dword:00000000'
  echo
  echo '[HKEY_LOCAL_MACHINE\Software\Microsoft\Windows NT\CurrentVersion\Ports]'
  echo "\"$(esc "$PORT")\"=\"\""
  echo
  echo '[HKEY_CURRENT_USER\Software\Microsoft\Windows NT\CurrentVersion\Devices]'
  echo "\"$PRN\"=\"wineps.drv,$(esc "$PORT")\""
  echo
  echo '[HKEY_CURRENT_USER\Software\Microsoft\Windows NT\CurrentVersion\PrinterPorts]'
  echo "\"$PRN\"=\"wineps.drv,$(esc "$PORT"),15,45\""
} > "$REG"

WINEPREFIX="$PREFIX" WINEDEBUG=-all "$WINE" regedit /S "$(WINEPREFIX="$PREFIX" WINEDEBUG=-all "$WINE" winepath -w "$REG" 2>/dev/null)"
# 64-bit view too (32-bit app reads the same Print keys; Ports is redirected)
WINEPREFIX="$PREFIX" WINEDEBUG=-all "$WINE" reg add 'HKLM\Software\Wow6432Node\Microsoft\Windows NT\CurrentVersion\Ports' /v "$PORT" /t REG_SZ /d "" /f >/dev/null 2>&1 || true
WINEPREFIX="$PREFIX" "$ENGINE/wineserver" -w 2>/dev/null || true

# --- 4. LookinBody: use "InBody PDF" if no printer chosen yet ----------
# Wine re-selects the first CUPS printer as Windows default at every start
# (when macOS has no default), so the default cannot be pinned. LookinBody
# prints to Settings.xml PRINTER_NAME; when it is empty some print paths fall
# back to that default (= a physical printer). Fill it only if empty, so a
# printer the user picked in Setup > Printer is never overwritten.
SX="$PREFIX/drive_c/LookinBody120/Settings.xml"
if [ -f "$SX" ] && [ "${INBODY_SET_APP_PRINTER:-1}" = 1 ]; then
  if perl -0ne 'exit(/<entry name="PRINTER_NAME"\s*(\/>|>\s*<\/entry>)/ ? 0 : 1)' "$SX"; then
    [ -f "$SX.bak-printing" ] || cp -p "$SX" "$SX.bak-printing"
    perl -0pi -e 's/<entry name="PRINTER_NAME"\s*(?:\/>|>\s*<\/entry>)/<entry name="PRINTER_NAME">InBody PDF<\/entry>/' "$SX"
    echo "LookinBody PRINTER_NAME set to '$PRN' in $SX"
  else
    echo "LookinBody PRINTER_NAME already set; left unchanged"
  fi
fi
echo "Installed Wine printer '$PRN'. PDF folder / auto-open: $DIR/config"
