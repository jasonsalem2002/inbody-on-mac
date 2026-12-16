#!/bin/bash
# fetch-engine.sh - download the free Wine 10.0 engine and its helper libraries, put them in the bottle.
#
#   engine : Sikarugir "WS11Wine10.0_3" (plain Gcenx Wine 10.0). It needs wine >= 9.11 for serial ports.
#   dylibs : freetype, gnutls, inotify, ... taken from a Sikarugir "Template" archive.
#
# The tested setup used Template 1.0.10 (runs on macOS 10.15 and later). Upstream has since removed it.
# The default is now 1.0.31, which needs macOS 14 and has NOT been tested with this engine. If you have a
# 1.0.10 archive, use it:   TEMPLATE_ARCHIVE=/path/Template-1.0.10.tar.xz scripts/fetch-engine.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"; . "$HERE/lib.sh"

ENGINE_URL="https://github.com/Sikarugir-App/Engines/releases/download/v1.0/WS11Wine10.0_3.tar.xz"
ENGINE_SHA=088815f9e551cd236d4c5fc5178be5f65ae8927ec005f47c378ab617a84d9f0c
TEMPLATE_URL="https://github.com/Sikarugir-App/Template/releases/download/v1.0/Template-1.0.31.tar.xz"
TEMPLATE_SHA=39f8d3ee1bfbb6f106cddef7a6106159b49d4ac5427e7f138f1284e7091a81f5
TEMPLATE_1010_SHA=7eaa983dbe3d670705e594f7910ab5f260ec4c90512b61a80763778395ad6466

LIBS="libbrotlicommon.1 libbrotlidec.1 libbrotlienc.1 libbz2.1.0 libffi.8 libfreetype.6 libfreetype
libgmp.10 libgnutls.30 libgnutls libhogweed.6 libiconv.2 libidn2.0 libinotify.0 libinotify libintl.8
libnettle.8 libp11-kit.0 libpng16.16 libtasn1.6 libunistring.5 libz.1 libzstd.1"

if [ -x "$WINE" ]; then echo "engine already installed: $("$WINE" --version)"; exit 0; fi

step "engine"
fetch "$ENGINE_URL" "$DOWNLOADS/WS11Wine10.0_3.tar.xz" "$ENGINE_SHA"
if [ -n "${TEMPLATE_ARCHIVE:-}" ]; then
  [ -f "$TEMPLATE_ARCHIVE" ] || die "no such file: $TEMPLATE_ARCHIVE"
  [ "$(sha "$TEMPLATE_ARCHIVE")" = "$TEMPLATE_1010_SHA" ] || echo "  note: $TEMPLATE_ARCHIVE is not the tested 1.0.10 archive"
else
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] \
    || die "macOS 14 or later is needed for the Template archive that is still online. On older macOS set TEMPLATE_ARCHIVE to a 1.0.10 archive."
  TEMPLATE_ARCHIVE="$DOWNLOADS/Template-1.0.31.tar.xz"
  fetch "$TEMPLATE_URL" "$TEMPLATE_ARCHIVE" "$TEMPLATE_SHA"
fi

mkdir -p "$INBODY_HOME"
W="$(mktemp -d "$INBODY_HOME/.engine.XXXXXX")"; trap 'chmod -R u+w "$W" 2>/dev/null; rm -rf "$W"' EXIT
mkdir -p "$W/fw" "$W/tpl"
# wine-mono is not wanted (real .NET 4.8 is installed later); the 64-bit gecko is never used
tar -xJf "$DOWNLOADS/WS11Wine10.0_3.tar.xz" -C "$W/fw" \
  --exclude '*/share/wine/mono/*' --exclude '*/share/wine/gecko/*-x86_64' --exclude '*/share/wine/gecko/*-x86_64/*'
[ -x "$W/fw/wswine.bundle/bin/wine" ] || die "unexpected engine archive layout"
chmod -R u+w "$W/fw"
tar -xJf "$TEMPLATE_ARCHIVE" -C "$W/tpl"
T="$(find "$W/tpl" -maxdepth 3 -type d -name Frameworks | head -1)"; [ -n "$T" ] || die "no Frameworks folder in the Template archive"

# The engine resolves its libraries in wswine.bundle/lib (rpath), so no DYLD_* variables are needed.
for l in $LIBS; do
  [ -e "$T/$l.dylib" ] || die "$l.dylib is missing from the Template archive"
  cp -L "$T/$l.dylib" "$W/fw/$l.dylib"
done
# only the older Template (macOS < 14 builds) needs this one
[ -e "$T/libMacportsLegacySupport.dylib" ] && cp -L "$T/libMacportsLegacySupport.dylib" "$W/fw/"
for f in "$W/fw"/*.dylib; do ln -f "$f" "$W/fw/wswine.bundle/lib/$(basename "$f")"; done

mkdir -p "$PFX"
[ -e "$FW" ] && die "$FW exists but has no working engine; move it away first"
mv "$W/fw" "$FW"
xattr -dr com.apple.quarantine "$FW" 2>/dev/null || true
"$WINE" --version || die "the engine does not start (Rosetta 2 installed?)"
"$WSRV" --version >/dev/null || die "wineserver does not start (missing library?)"
echo "engine installed in $FW"
