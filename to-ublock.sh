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
  function extract_domain(line,    d) {
    sub(/\r$/, "", line)
    if (line ~ /^[[:space:]]*$/ || line ~ /^[[:space:]]*#/) return ""
    sub(/#.*/, "", line)
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
    split(line, f, /[[:space:]]+/)
    if (f[1] == "0.0.0.0" || f[1] == "127.0.0.1" || f[1] == "::" || f[1] == "::1") {
      d = tolower(f[2])
    } else if (length(f) == 1) {
      d = tolower(f[1])
    } else {
      return ""
    }
    if (d == "" || d == "0.0.0.0" || d == "127.0.0.1") return ""
    return d
  }
  function has_parent(d,    pos, parent) {
    parent = d
    while ((pos = index(parent, ".")) > 0) {
      parent = substr(parent, pos + 1)
      if (parent in domains) return 1
    }
    return 0
  }
  NR == FNR {
    d = extract_domain($0)
    if (d != "") domains[d] = 1
    next
  }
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
    domain = extract_domain($0)
    if (domain == "" || has_parent(domain)) next
    if (!seen[domain]++) {
      print "||" domain "^"
    }
  }
' "$IN_FILE" "$IN_FILE" > "$TMP_BODY"

ENTRY_COUNT="$(grep -c '^||' "$TMP_BODY" || true)"

if [ -f "$OUT_FILE" ]; then
  TMP_OLD="$(mktemp)"
  trap 'rm -f "$TMP_BODY" "$TMP_OLD"' EXIT
  LC_ALL=C awk '/^! (Title|Last modified|Entries):/ { next } { sub(/\r$/, ""); print }' "$OUT_FILE" > "$TMP_OLD"
  HEADER_COUNT="$(awk -F': ' '/^! Entries:/ { print $2; exit }' "$OUT_FILE" | tr -d '\r ')"

  if cmp -s "$TMP_OLD" "$TMP_BODY" && [ "$HEADER_COUNT" = "$ENTRY_COUNT" ]; then
    echo "No changes in ${OUT_FILE} (${ENTRY_COUNT} rules); leaving file untouched."
    exit 0
  fi
fi

GENERATED_AT="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"

{
  echo "! Title: Diversion Denylist (uBlock Origin)"
  echo "! Last modified: ${GENERATED_AT}"
  echo "! Entries: ${ENTRY_COUNT}"
  cat "$TMP_BODY"
} > "${OUT_FILE}.tmp"

mv "${OUT_FILE}.tmp" "$OUT_FILE"
echo "Converted ${IN_FILE} -> ${OUT_FILE} (${ENTRY_COUNT} rules)"
