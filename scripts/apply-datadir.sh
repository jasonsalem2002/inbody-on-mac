#!/bin/bash
# apply-datadir.sh — keep LookinBody's data in a normal Mac folder (Time Machine backs it up)
# while the Windows app under Wine still sees it at C:\LookinBody120.
#
# Usage:
#   apply-datadir.sh [--dry-run] [--allow-icloud] <bottle> <mac-data-folder>
#   apply-datadir.sh --status <bottle>
#
# How it works: <bottle>/Contents/drive_c/LookinBody120 (Wine's C:\LookinBody120) becomes a unix
# symlink to <mac-data-folder>. Wine follows it, and Jet 4.0 opens, locks (.ldb) and writes
# the .mdb files in the Mac folder. (Tested with the older Wine 9.0 based engine, not with Wine 10.)
#
# Safety rules:
#  * It refuses to run while this Wine prefix is running (that would mean open .mdb files).
#  * It never deletes the original data. It copies the data to a staging folder, checks every
#    file's SHA-256, moves the staging folder into place, and only then swaps the real folder for
#    the symlink. The original folder is kept as drive_c/LookinBody120.pre-migration-<timestamp>.
#  * You can run it again safely. If the link is already in place it does nothing. If a run was
#    interrupted it picks up from where it stopped. It will not merge two different data sets.
#  * It refuses folders that iCloud syncs (~/Documents, ~/Desktop, iCloud Drive) unless you pass --allow-icloud.
set -euo pipefail

DRY=0; ALLOW_ICLOUD=0; STATUS=0
while [[ $# -gt 0 && "$1" == --* ]]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --allow-icloud) ALLOW_ICLOUD=1 ;;
    --status) STATUS=1 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

die()  { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }
run()  { if [[ $DRY == 1 ]]; then echo "[dry-run] $*"; else "$@"; fi; }

[[ $# -ge 1 ]] || { sed -n '2,20p' "$0"; exit 2; }
APP="${1%/}"
[[ -d "$APP/Contents/drive_c" ]] || die "'$APP' is not a bottle (no Contents/drive_c)"
APP="$(cd "$APP" && pwd -P)"
PREFIX="$APP/Contents"
LINK="$PREFIX/drive_c/LookinBody120"
WINESERVER="$PREFIX/Frameworks/wswine.bundle/bin/wineserver"

# Resolve a path to an absolute one without requiring it to exist.
abspath() {
  local p="$1" d b
  [[ "$p" == "~"* ]] && p="$HOME${p:1}"
  d="$(dirname "$p")"; b="$(basename "$p")"
  [[ -d "$d" ]] || die "parent folder '$d' does not exist"
  echo "$(cd "$d" && pwd -P)/$b"
}

# Manifest of every file except Jet lock files: "<sha256>  ./relative/path".
# Folders are listed too, so a missing empty folder also counts as a difference.
manifest() {
  ( cd "$1" && {
      find . -type d ! -name . | LC_ALL=C sort | sed 's/^/DIR  /'
      find . -type f ! -name '*.ldb' ! -name '.DS_Store' -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256
    } )
}

prefix_running() {
  # The prefix's wineserver is running only while Wine apps in this prefix are running.
  ps -axo command= | grep -F "$PREFIX/Frameworks/wswine.bundle/" | grep -q 'bin/wineserver'

}

dir_is_empty() { [[ -z "$(ls -A "$1" | grep -v '^\.DS_Store$' || true)" ]]; }

status() {
  echo "Prefix:            $PREFIX"
  if [[ -L "$LINK" ]]; then
    local t; t="$(readlink "$LINK")"
    echo "C:\\LookinBody120 -> $t (symlink)"
    [[ -d "$LINK/" ]] && echo "Target exists:     yes" || echo "Target exists:     NO (app will crash at startup)"
    command -v tmutil >/dev/null && echo "Time Machine:      $(tmutil isexcluded "$t" 2>/dev/null | head -1)"
  elif [[ -d "$LINK" ]]; then echo "C:\\LookinBody120 is a normal folder inside the bottle (not migrated)"
  else echo "C:\\LookinBody120 does not exist yet (the app creates it on first run)"; fi
  ls -d "$LINK".pre-migration-* 2>/dev/null | sed 's/^/Kept original:     /' || true
  prefix_running && echo "Wine prefix:       RUNNING" || echo "Wine prefix:       not running"
}
if [[ $STATUS == 1 ]]; then status; exit 0; fi

[[ $# -eq 2 ]] || die "need <bottle> <mac-data-folder>"
DEST="$(abspath "${2%/}")"

# --- refuse risky destinations ---------------------------------------------------------
case "$DEST" in
  "$PREFIX"/*) die "the data folder must be outside the bottle" ;;
esac
icloud_hit=0
case "$DEST" in
  "$HOME/Library/Mobile Documents"*|"$HOME/Library/CloudStorage"*) icloud_hit=1 ;;
  "$HOME/Documents"|"$HOME/Documents/"*|"$HOME/Desktop"|"$HOME/Desktop/"*) icloud_hit=1 ;;
esac
if [[ $icloud_hit == 1 && $ALLOW_ICLOUD == 0 ]]; then
  die "'$DEST' may be synced by iCloud Drive (Desktop & Documents) or another cloud service.
  iCloud can evict files ('Optimize Mac Storage') and sync a .mdb while it is open, which can corrupt it.
  Use a local folder such as ~/LookinBody-Data (Time Machine backs it up), or pass --allow-icloud."
fi
case "$DEST" in /Volumes/*) echo "WARNING: '$DEST' is on another volume. If it is not mounted, LookinBody will not start." ;; esac

# --- the app must not be running ---------------------------------------------------------
if prefix_running; then
  die "this Wine prefix is running. Quit LookinBody first (or run: WINEPREFIX=\"$PREFIX\" \"$WINESERVER\" -k)."
fi

# --- work out the current state ----------------------------------------------------------
SRC=""
if [[ -L "$LINK" ]]; then
  CUR="$(readlink "$LINK")"
  CUR_ABS="$( [[ -d "$LINK/" ]] && (cd "$LINK/" && pwd -P) || echo "$CUR")"
  DEST_ABS="$( [[ -d "$DEST" ]] && (cd "$DEST" && pwd -P) || echo "$DEST")"
  if [[ "$CUR_ABS" == "$DEST_ABS" && -d "$DEST" ]]; then
    info "Already done: C:\\LookinBody120 -> $DEST. Nothing to do."
    status; exit 0
  fi
  if [[ -d "$LINK/" ]]; then
    SRC="$CUR_ABS"
    info "C:\\LookinBody120 points to '$SRC'. Moving the data to '$DEST'."
  else
    info "C:\\LookinBody120 points to '$CUR', which is missing."
    [[ -d "$DEST" ]] || die "'$DEST' does not exist either. Refusing to guess where the data is."
  fi
elif [[ -d "$LINK" ]]; then
  SRC="$LINK"
  info "Found data inside the bottle: $SRC"
elif [[ -e "$LINK" ]]; then
  die "'$LINK' exists but is not a folder or symlink"
else
  info "No data folder yet (first run has not happened). Will create '$DEST' and link it."
fi

# --- copy and verify ---------------------------------------------------------------------
if [[ -n "$SRC" ]]; then
  # Jet lock files that are still OPEN mean a live session (another prefix or a crashed process).
  LDBS=(); while IFS= read -r -d '' f; do LDBS+=("$f"); done < <(find "$SRC" -name '*.ldb' -print0)
  # lsof exits 1 if ANY named file is not open (stale locks are common), so test its output instead
  if [[ ${#LDBS[@]} -gt 0 && -n "$(lsof -t "${LDBS[@]}" 2>/dev/null || true)" ]]; then
    die "an .ldb lock file in '$SRC' is held open by a running process. Close LookinBody first."
  fi
  SRC_MAN="$(mktemp -t lbsrc)"; trap 'rm -f "$SRC_MAN" "${DST_MAN:-}"' EXIT
  manifest "$SRC" > "$SRC_MAN"
  nfiles=$(grep -vc '^DIR ' "$SRC_MAN" || true)
  info "Source: $nfiles files, $(du -sh "$SRC" | cut -f1)"

  if [[ -d "$DEST" ]] && ! dir_is_empty "$DEST"; then
    DST_MAN="$(mktemp -t lbdst)"; manifest "$DEST" > "$DST_MAN"
    if cmp -s "$SRC_MAN" "$DST_MAN"; then
      info "'$DEST' already holds an identical, verified copy (resuming an earlier run)."
    else
      diff "$SRC_MAN" "$DST_MAN" | head -20 >&2 || true
      die "'$DEST' is not empty and differs from the current data. Refusing to merge or overwrite.
  Choose an empty or new folder, or move '$DEST' away first."
    fi
  else
    STAGE="$(dirname "$DEST")/.$(basename "$DEST").migrating"
    [[ -e "$STAGE" ]] && run rm -rf "$STAGE"          # leftover from an interrupted copy; the source is untouched
    info "Copying to staging folder $STAGE"
    run /usr/bin/ditto "$SRC" "$STAGE"
    run find "$STAGE" -name '*.ldb' -delete           # stale Jet locks are not data
    if [[ $DRY == 0 ]]; then
      DST_MAN="$(mktemp -t lbdst)"; manifest "$STAGE" > "$DST_MAN"
      cmp -s "$SRC_MAN" "$DST_MAN" || { diff "$SRC_MAN" "$DST_MAN" | head -20 >&2; die "verification FAILED. Original untouched, staging left at '$STAGE'."; }
      info "Verified: all $nfiles files match by SHA-256."
    fi
    if [[ -d "$DEST" ]]; then run rm -f "$DEST/.DS_Store"; run rmdir "$DEST"; fi   # it is empty (checked above)
    run mv "$STAGE" "$DEST"
  fi
else
  run mkdir -p "$DEST"
fi

# --- switch over ----------------------------------------------------------------------------
TS="$(date +%Y%m%d-%H%M%S)"
if [[ -L "$LINK" ]]; then
  run ln -sfh "$DEST" "$LINK"                            # repoint (the old target folder is left as is)
elif [[ -d "$LINK" ]]; then
  KEEP="$LINK.pre-migration-$TS"
  run mv "$LINK" "$KEEP"
  if ! run ln -s "$DEST" "$LINK"; then
    run mv "$KEEP" "$LINK"; die "could not create the symlink. Rolled back."
  fi
  info "Original folder kept at: $KEEP  (delete it once LookinBody has worked from the new folder for a while)"
else
  run ln -s "$DEST" "$LINK"
fi

if [[ $DRY == 0 ]]; then
  [[ "$(readlink "$LINK")" == "$DEST" && -d "$LINK/" ]] || die "post-check failed: symlink is not correct"
  if [[ -n "$SRC" ]]; then
    DST_MAN="${DST_MAN:-$(mktemp -t lbdst)}"; manifest "$LINK/" > "$DST_MAN"
    cmp -s "$SRC_MAN" "$DST_MAN" || die "post-check failed: data seen through C:\\LookinBody120 differs from the original"
  fi
  if [[ -n "$SRC" && "$SRC" != "$LINK" ]]; then
    info "Old folder '$SRC' was NOT deleted. Remove it yourself once you are satisfied."
  fi
fi
info "Done."
status
