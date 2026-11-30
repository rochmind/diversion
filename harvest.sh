#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE:-$0}")" && pwd)"
URL_FILE="${1:-${SCRIPT_DIR}/urls.txt}"
OUT_FILE="${2:-${SCRIPT_DIR}/output.txt}"

if [ ! -f "$URL_FILE" ]; then
  echo "ERROR: URL list not found: $URL_FILE" >&2
  exit 1
fi

TMP_RAW="$(mktemp)"
TMP_ONE="$(mktemp)"
trap 'rm -f "$TMP_RAW" "$TMP_ONE"' EXIT

echo "==> Harvesting upstream blocklists from $(basename "$URL_FILE")..."
fetched=0
failed=0

while IFS= read -r line || [ -n "$line" ]; do
  url="$(printf '%s' "$line" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  [[ -z "$url" || "$url" == \#* ]] && continue

  echo "  -> Fetching: $url"
  if curl -fsSL --connect-timeout 30 --max-time 120 --retry 3 --retry-delay 2 "$url" -o "$TMP_ONE"; then
    cat "$TMP_ONE" >> "$TMP_RAW"
    printf '\n' >> "$TMP_RAW"
    ((fetched++)) || true
  else
    echo "  !! WARNING: Failed to fetch $url" >&2
    ((failed++)) || true
  fi
done < "$URL_FILE"

if [ "$fetched" -eq 0 ]; then
  echo "ERROR: All URLs failed to download; leaving $OUT_FILE untouched." >&2
  exit 1
fi

echo "==> Normalizing & deduplicating upstream domains into $(basename "$OUT_FILE")..."
LC_ALL=C awk '
  {
    sub(/\r$/, "")
    sub(/#.*/, "")
    gsub(/^[[:space:]]+|[[:space:]]+$/, "")
    if ($0 == "") next
    if ($1 == "0.0.0.0" || $1 == "127.0.0.1" || $1 == "::" || $1 == "::1") {
      domain = tolower($2)
    } else if (NF == 1) {
      domain = tolower($1)
    } else {
      next
    }
    if (domain == "" || domain == "0.0.0.0" || domain == "127.0.0.1" || domain == "localhost" || domain == "localhost.localdomain" || domain == "local" || domain == "broadcasthost" || domain ~ /^ip6-/) next
    if (domain ~ /^[a-z0-9.-]+\.[a-z]{2,}$/) {
      print "0.0.0.0 " domain
    }
  }
' "$TMP_RAW" | LC_ALL=C sort -u > "${OUT_FILE}.tmp"

mv "${OUT_FILE}.tmp" "$OUT_FILE"

if [ -f "${SCRIPT_DIR}/blacklist.txt" ]; then
  BEFORE_BL="$(wc -l < "${SCRIPT_DIR}/blacklist.txt" | tr -d ' ')"
  LC_ALL=C sort -u "${SCRIPT_DIR}/blacklist.txt" -o "${SCRIPT_DIR}/blacklist.txt"
  LC_ALL=C comm -23 "${SCRIPT_DIR}/blacklist.txt" "$OUT_FILE" > "${SCRIPT_DIR}/blacklist.txt.tmp"
  mv "${SCRIPT_DIR}/blacklist.txt.tmp" "${SCRIPT_DIR}/blacklist.txt"
  AFTER_BL="$(wc -l < "${SCRIPT_DIR}/blacklist.txt" | tr -d ' ')"
  echo "  -> Pruned $((BEFORE_BL - AFTER_BL)) duplicates already in $(basename "$OUT_FILE"); blacklist.txt now has ${AFTER_BL} unique custom domains."
fi

echo "==> Done! Fetched: ${fetched}, Failed: ${failed}, Upstream domains: $(wc -l < "$OUT_FILE")"
