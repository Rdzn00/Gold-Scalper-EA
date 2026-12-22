#!/usr/bin/env bash
# Copy Gold Scalper source from this repo into the MT5 data folder.
#
# Usage:
#   ./scripts/deploy.sh            # copy
#   ./scripts/deploy.sh --dry-run  # show what would be copied
#
# Override the MT5 folder with:  WINEPREFIX=... or MT5_DIR="/path/to/MetaTrader 5" ./scripts/deploy.sh
#
# Only the GoldScalper sub-folders are touched. Journal CSVs in
# MQL5/Files/GoldScalper are never overwritten; news.csv is copied only
# if MT5 does not already have one.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MT5_DIR="${MT5_DIR:-${WINEPREFIX:-$HOME/.mt5}/drive_c/Program Files/MetaTrader 5}"
SRC="$REPO_DIR/MQL5"
DST="$MT5_DIR/MQL5"
DRY_RUN=0
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=1

if [[ ! -d "$DST" ]]; then
  echo "ERROR: MT5 MQL5 folder not found: $DST" >&2
  echo "Check the real path with:  ls ~/.mt5/drive_c/Program\\ Files/" >&2
  echo "Then run:  MT5_DIR=\"/real/path/MetaTrader 5\" $0" >&2
  exit 1
fi

copied=0
copy_file() { # src dst
  local src="$1" dst="$2"
  if [[ -f "$dst" ]] && cmp -s "$src" "$dst"; then return; fi
  echo "  -> ${dst#"$DST/"}"
  if (( ! DRY_RUN )); then
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
  fi
  copied=$((copied + 1))
}

echo "Deploy: $SRC"
echo "    to: $DST"
(( DRY_RUN )) && echo "(dry run — nothing is written)"

for kind in Experts Indicators Include Scripts; do
  dir="$SRC/$kind/GoldScalper"
  [[ -d "$dir" ]] || continue
  while IFS= read -r -d '' f; do
    copy_file "$f" "$DST/$kind/GoldScalper/${f#"$dir/"}"
  done < <(find "$dir" -type f \( -name '*.mq5' -o -name '*.mqh' \) -print0)
done

# Images (EA icon): MQL5/Images/GoldScalper/*.ico
img_dir="$SRC/Images/GoldScalper"
if [[ -d "$img_dir" ]]; then
  while IFS= read -r -d '' f; do
    copy_file "$f" "$DST/Images/GoldScalper/${f#"$img_dir/"}"
  done < <(find "$img_dir" -type f -name '*.ico' -print0)
fi

# Strategy Tester presets: MQL5/Profiles/Tester/*.set (third-party research tests)
set_dir="$SRC/Profiles/Tester"
if [[ -d "$set_dir" ]]; then
  while IFS= read -r -d '' f; do
    copy_file "$f" "$DST/Profiles/Tester/${f#"$set_dir/"}"
  done < <(find "$set_dir" -maxdepth 1 -type f -name '*.set' -print0)
fi

# news.csv: seed it once, never overwrite the owner's edited copy.
news_src="$SRC/Files/GoldScalper/news.csv"
news_dst="$DST/Files/GoldScalper/news.csv"
if [[ -f "$news_src" && ! -f "$news_dst" ]]; then
  copy_file "$news_src" "$news_dst"
fi

echo "Done: $copied file(s) $( (( DRY_RUN )) && echo "would be " )copied."
