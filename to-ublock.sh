#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IN_FILE="${1:-${SCRIPT_DIR}/denylist.txt}"
OUT_FILE="${2:-${SCRIPT_DIR}/denylist-ublock.txt}"

if [ ! -f "$IN_FILE" ]; then
  echo "ERROR: Input file not found: $IN_FILE" >&2
  exit 1
fi

TMP_BODY="$(mktemp)"
trap 'rm -f "$TMP_BODY"' EXIT

LC_ALL=C awk '
  /^# (Generated|Domains):/ { next }
  {
    sub(/\r$/, "")
    if ($0 ~ /^[[:space:]]*$/) {
      print ""
      next
    }
    if ($0 ~ /^[[:space:]]*#/) {
      sub(/^[[:space:]]*#[[:space:]]?/, "! ")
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
    if (domain == "" || domain == "0.0.0.0" || domain == "127.0.0.1") next
    if (!seen[domain]++) {
      print "||" domain "^"
    }
  }
' "$IN_FILE" > "$TMP_BODY"

ENTRY_COUNT="$(grep -c '^||' "$TMP_BODY" || true)"
GENERATED_AT="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"

{
  echo "! Title: Diversion Denylist (uBlock Origin)"
  echo "! Last modified: ${GENERATED_AT}"
  echo "! Entries: ${ENTRY_COUNT}"
  cat "$TMP_BODY"
} > "${OUT_FILE}.tmp"

mv "${OUT_FILE}.tmp" "$OUT_FILE"
echo "Converted ${IN_FILE} -> ${OUT_FILE} (${ENTRY_COUNT} rules)"
