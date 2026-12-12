#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
URL_FILE="${1:-${SCRIPT_DIR}/urls.txt}"
OUT_FILE="${2:-${SCRIPT_DIR}/output.txt}"

if [ ! -f "$URL_FILE" ]; then
  echo "ERROR: URL list not found: $URL_FILE" >&2
  exit 1
fi

TMP_RAW="$(mktemp)"
TMP_ONE="$(mktemp)"
TMP_BL_OLD="$(mktemp)"
TMP_BL_BODY="$(mktemp)"
trap 'rm -f "$TMP_RAW" "$TMP_ONE" "$TMP_BL_OLD" "$TMP_BL_BODY"' EXIT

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

GENERATED_AT="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
OUT_COUNT="$(wc -l < "${OUT_FILE}.tmp" | tr -d ' ')"
{
  echo "# Generated: ${GENERATED_AT}"
  echo "# Domains: ${OUT_COUNT}"
  cat "${OUT_FILE}.tmp"
} > "$OUT_FILE"
rm -f "${OUT_FILE}.tmp"

if [ -f "${SCRIPT_DIR}/blacklist.txt" ]; then
  BEFORE_COUNT="$(tr -d '\r' < "${SCRIPT_DIR}/blacklist.txt" | grep -cvE '^[[:space:]]*(#|$)' || true)"
  HEADER_COUNT="$(awk -F': ' '/^# Domains:/ { print $2; exit }' "${SCRIPT_DIR}/blacklist.txt" | tr -d '\r ')"

  # Extract existing body (everything except Generated/Domains headers)
  LC_ALL=C awk '/^# (Generated|Domains):/ { next } { sub(/\r$/, ""); print }' "${SCRIPT_DIR}/blacklist.txt" > "$TMP_BL_OLD"

  # Prune overlaps with output.txt, deduplicate, and normalize
  LC_ALL=C awk '
    function flush_block(    cmd, i) {
      if (block_len == 0) return
      cmd = "LC_ALL=C sort"
      for (i = 1; i <= block_len; i++) {
        print block[i] | cmd
      }
      close(cmd)
      delete block
      block_len = 0
    }
    NR == FNR {
      if ($1 == "0.0.0.0" && $2 != "") {
        upstream[tolower($2)] = 1
      }
      next
    }
    /^# (Generated|Domains):/ { next }
    {
      sub(/\r$/, "")
      if ($0 ~ /^[[:space:]]*#/ || $0 ~ /^[[:space:]]*$/) {
        flush_block()
        print
        next
      }
      sub(/#.*/, "")
      gsub(/^[[:space:]]+|[[:space:]]+$/, "")
      if ($1 == "0.0.0.0" || $1 == "127.0.0.1" || $1 == "::" || $1 == "::1") {
        domain = tolower($2)
      } else if (NF == 1) {
        domain = tolower($1)
      } else {
        next
      }
      if (domain == "" || (domain in upstream)) next
      if (!seen[domain]++) {
        block[++block_len] = "0.0.0.0 " domain
      }
    }
    END {
      flush_block()
    }
  ' "$OUT_FILE" "${SCRIPT_DIR}/blacklist.txt" > "$TMP_BL_BODY"

  BL_COUNT="$(grep -c '^0\.0\.0\.0 ' "$TMP_BL_BODY" || true)"
  PRUNED_COUNT=$((BEFORE_COUNT - BL_COUNT))

  # Only rewrite blacklist.txt if its body changed or its # Domains: header was inaccurate
  if cmp -s "$TMP_BL_OLD" "$TMP_BL_BODY" && [ "$HEADER_COUNT" = "$BL_COUNT" ]; then
    echo "  -> No changes in blacklist.txt (${BL_COUNT} custom domains); leaving file untouched."
  else
    {
      echo "# Generated: ${GENERATED_AT}"
      echo "# Domains: ${BL_COUNT}"
      cat "$TMP_BL_BODY"
    } > "${SCRIPT_DIR}/blacklist.txt.tmp"

    mv "${SCRIPT_DIR}/blacklist.txt.tmp" "${SCRIPT_DIR}/blacklist.txt"
    echo "  -> Updated blacklist.txt: ${BL_COUNT} custom domains (${PRUNED_COUNT} pruned/deduplicated)."
  fi
fi

echo "==> Done! Fetched: ${fetched}, Failed: ${failed}, Upstream domains: ${OUT_COUNT}"
