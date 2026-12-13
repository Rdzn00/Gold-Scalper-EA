#!/usr/bin/env bash
# Compile every Gold Scalper .mq5 inside the MT5 data folder with MetaEditor (via Wine)
# and print a short summary of each compile log.
#
# Usage:
#   ./scripts/compile.sh                 # compile everything (run deploy.sh first)
#   ./scripts/compile.sh path/to/X.mq5   # compile only the given file(s), relative to MQL5/
#
# Exit code: 0 only when every file compiles with 0 errors AND 0 warnings.
#
# Override paths with:  WINEPREFIX=...  MT5_DIR="/path/to/MetaTrader 5"
set -uo pipefail

export WINEPREFIX="${WINEPREFIX:-$HOME/.mt5}"
export WINEDEBUG="${WINEDEBUG:--all}"
MT5_DIR="${MT5_DIR:-$WINEPREFIX/drive_c/Program Files/MetaTrader 5}"
EDITOR_EXE="$MT5_DIR/MetaEditor64.exe"
MQL5_DIR="$MT5_DIR/MQL5"

if [[ ! -f "$EDITOR_EXE" ]]; then
  echo "ERROR: MetaEditor not found: $EDITOR_EXE" >&2
  echo "Check the real path with:  ls \"$WINEPREFIX/drive_c/Program Files/\"" >&2
  exit 2
fi
command -v wine >/dev/null || { echo "ERROR: wine not found in PATH" >&2; exit 2; }

# Collect targets.
targets=()
if (( $# > 0 )); then
  for rel in "$@"; do targets+=("$MQL5_DIR/${rel#MQL5/}"); done
else
  for kind in Experts Indicators Scripts; do
    [[ -d "$MQL5_DIR/$kind/GoldScalper" ]] || continue
    while IFS= read -r -d '' f; do targets+=("$f"); done \
      < <(find "$MQL5_DIR/$kind/GoldScalper" -type f -name '*.mq5' -print0 | sort -z)
  done
fi
if (( ${#targets[@]} == 0 )); then
  echo "Nothing to compile. Run ./scripts/deploy.sh first." >&2
  exit 2
fi

# Read a MetaEditor log (usually UTF-16LE with BOM) as UTF-8 text.
read_log() {
  if head -c2 "$1" | od -An -tx1 | grep -q 'ff fe'; then
    iconv -f UTF-16 -t UTF-8 "$1" | tr -d '\r'
  else
    tr -d '\r' < "$1"
  fi
}

total_err=0; total_warn=0; failed=()
for src in "${targets[@]}"; do
  rel="${src#"$MQL5_DIR/"}"
  if [[ ! -f "$src" ]]; then
    echo "✕ $rel — file not found"; failed+=("$rel"); continue
  fi
  log="${src%.mq5}.log"
  rm -f "$log"
  win_src="$(winepath -w "$src" 2>/dev/null)"
  win_log="$(winepath -w "$log" 2>/dev/null)"
  wine "$EDITOR_EXE" /compile:"$win_src" /log:"$win_log" >/dev/null 2>&1

  if [[ ! -f "$log" ]]; then
    echo "✕ $rel — no log produced (MetaEditor did not run?)"; failed+=("$rel"); continue
  fi
  text="$(read_log "$log")"
  result="$(grep -iE 'result:? *[0-9]+ errors?' <<<"$text" | tail -1)"
  err="$(grep -oiE '[0-9]+ errors?' <<<"$result" | grep -oE '[0-9]+' || echo 0)"
  warn="$(grep -oiE '[0-9]+ warnings?' <<<"$result" | grep -oE '[0-9]+' || echo 0)"
  [[ -z "$result" ]] && { err=1; result="(no result line in log)"; }
  total_err=$((total_err + err)); total_warn=$((total_warn + warn))

  if (( err == 0 && warn == 0 )); then
    echo "✓ $rel — 0 errors, 0 warnings"
  else
    echo "✕ $rel — $err error(s), $warn warning(s)"
    grep -iE ' (error|warning) ' <<<"$text" | sed 's/^/    /' | head -40
    failed+=("$rel")
  fi
done

echo "────────────────────────────────────────"
echo "Total: ${#targets[@]} file(s), $total_err error(s), $total_warn warning(s)"
if (( ${#failed[@]} > 0 )); then
  echo "NOT CLEAN: ${failed[*]}"
  exit 1
fi
echo "CLEAN ✓"
