#!/bin/sh
# InBody PDF printer backend. Wine's spooler pipes the PostScript job to stdin.
# Converts with Apple's pstopdf (present on macOS 12, removed from current macOS), else cupsfilter, else
# cxps2pdf if the Wine engine has one (CrossOver-based engines only; the Wine 10.0 engine does not).
# Only the pstopdf path was tested on the target Mac. A failed job is kept as a .ps file.
HERE="$(cd "$(dirname "$0")" && pwd)"
OUTDIR="$HOME/Documents/InBody PDFs"; OPEN=1
[ -f "$HERE/config" ] && . "$HERE/config"
[ -n "${INBODY_PDF_OUTDIR:-}" ] && OUTDIR="$INBODY_PDF_OUTDIR"   # test override
[ -n "${INBODY_PDF_OPEN:-}" ] && OPEN="$INBODY_PDF_OPEN"
mkdir -p "$OUTDIR" || OUTDIR="$HOME"
LOG="$HERE/pdfprint.log"
TMP="$(mktemp -t inbodyps)" || exit 1; PS="$TMP.ps"; mv "$TMP" "$PS"
cat > "$PS"
OUT="$OUTDIR/InBody_$(date +%Y%m%d_%H%M%S)_$$.pdf"
ok=0
if [ ! -s "$PS" ]; then echo "$(date '+%F %T') EMPTY job" >>"$LOG"; rm -f "$PS"; exit 1; fi
if [ -x /usr/bin/pstopdf ] && /usr/bin/pstopdf "$PS" -o "$OUT" >>"$LOG" 2>&1 && [ -s "$OUT" ]; then ok=1; m=pstopdf; fi
if [ $ok = 0 ] && [ -x /usr/sbin/cupsfilter ] && /usr/sbin/cupsfilter -i application/postscript -m application/pdf "$PS" > "$OUT" 2>>"$LOG" && [ -s "$OUT" ]; then ok=1; m=cupsfilter; fi
CX="$HERE/../Frameworks/wswine.bundle/bin/cxps2pdf"
if [ $ok = 0 ] && [ -x "$CX" ] && "$CX" "$PS" "$OUT" >>"$LOG" 2>&1 && [ -s "$OUT" ]; then ok=1; m=cxps2pdf; fi
if [ $ok = 1 ]; then
  echo "$(date '+%F %T') OK($m) $OUT" >>"$LOG"; rm -f "$PS"
  [ "$OPEN" = 1 ] && /usr/bin/open -a Preview "$OUT" >/dev/null 2>&1
  exit 0
fi
rm -f "$OUT"; KEEP="$OUTDIR/FAILED_$(date +%Y%m%d_%H%M%S).ps"; mv "$PS" "$KEEP"
echo "$(date '+%F %T') FAILED, PostScript kept at $KEEP" >>"$LOG"; exit 1
