#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE:-$0}")" && pwd)"
cd "$SCRIPT_DIR"

PREV_COUNT=0
TMP_PREV="$(mktemp)"
trap 'rm -f "$TMP_PREV"' EXIT

if [ -f ./output.txt ]; then
  cp ./output.txt "$TMP_PREV"
  PREV_COUNT="$(grep -c '^0\.0\.0\.0 ' "$TMP_PREV" || true)"
fi

# 1. Run harvest into output.txt
bash ./harvest.sh ./urls.txt ./output.txt

# 2. Only log to stat.txt if output.txt actually changed
if [ -s "$TMP_PREV" ] && cmp -s "$TMP_PREV" ./output.txt; then
  echo "==> No changes in output.txt; skipping stat update."
  exit 0
fi

# 3. Record timestamp, byte size, and unique domain count
SIZE_BYTES="$(wc -c < ./output.txt | tr -d ' ')"
LINE_COUNT="$(grep -c '^0\.0\.0\.0 ' ./output.txt || true)"
DELTA=$((LINE_COUNT - PREV_COUNT))
DELTA_FMT="$(printf '%+d' "$DELTA")"

printf '%s | %s bytes | %s domains (%s)\n' \
  "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
  "$SIZE_BYTES" \
  "$LINE_COUNT" \
  "$DELTA_FMT" >> ./stat.txt

# 4. Keep only entries from the last 7 days in stat.txt
CUTOFF_UTC="$(date -u -d '7 days ago' '+%Y-%m-%dT%H:%M:%SZ')"
LC_ALL=C awk -v cutoff="$CUTOFF_UTC" '$1 >= cutoff' ./stat.txt > ./stat.txt.tmp
mv ./stat.txt.tmp ./stat.txt

echo "==> Blocklist updated: ${LINE_COUNT} domains (${DELTA_FMT}), ${SIZE_BYTES} bytes."
