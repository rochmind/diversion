#!/usr/bin/env bash
set -euo pipefail

APPLY=false
ARGS=()

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      echo "Usage: $0 [--apply] [target_list_file] [reference_list_file]"
      echo "  --apply              Overwrite target_list_file with pruned unique domains (default: dry-run)"
      echo "  target_list_file     File to check for duplicates (default: ./blacklist.txt)"
      echo "  reference_list_file  Reference master list to compare against (default: ./output.txt)"
      exit 0
      ;;
    --apply)
      APPLY=true
      ;;
    *)
      ARGS+=("$arg")
      ;;
  esac
done

TARGET_FILE="${ARGS[0]:-./blacklist.txt}"
REFERENCE_FILE="${ARGS[1]:-./output.txt}"

if [ ! -f "$TARGET_FILE" ]; then
  echo "ERROR: Target list file not found: $TARGET_FILE" >&2
  exit 1
fi

if [ ! -f "$REFERENCE_FILE" ]; then
  echo "ERROR: Reference list file not found: $REFERENCE_FILE" >&2
  exit 1
fi

TMP_TARGET="$(mktemp)"
TMP_REF="$(mktemp)"
TMP_OVERLAP="$(mktemp)"
TMP_UNIQUE="$(mktemp)"
trap 'rm -f "$TMP_TARGET" "$TMP_REF" "$TMP_OVERLAP" "$TMP_UNIQUE"' EXIT

extract_domains() {
  LC_ALL=C awk '
    /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
    {
      sub(/\r$/, "")
      sub(/#.*/, "")
      gsub(/^[[:space:]]+|[[:space:]]+$/, "")
      dom = ($1 == "0.0.0.0" || $1 == "127.0.0.1" || $1 == "::" || $1 == "::1") ? tolower($2) : tolower($1)
      if (dom ~ /^[a-z0-9.-]+\.[a-z]{2,}$/) print dom
    }
  ' "$1" | LC_ALL=C sort -u
}

extract_domains "$TARGET_FILE" > "$TMP_TARGET"
extract_domains "$REFERENCE_FILE" > "$TMP_REF"

LC_ALL=C comm -12 "$TMP_TARGET" "$TMP_REF" > "$TMP_OVERLAP"
LC_ALL=C comm -23 "$TMP_TARGET" "$TMP_REF" > "$TMP_UNIQUE"

TOTAL_TARGET="$(wc -l < "$TMP_TARGET" | tr -d ' ')"
OVERLAP_COUNT="$(wc -l < "$TMP_OVERLAP" | tr -d ' ')"
UNIQUE_COUNT="$(wc -l < "$TMP_UNIQUE" | tr -d ' ')"

if [ "$APPLY" = true ]; then
  GENERATED_AT="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
  {
    echo "# Generated: ${GENERATED_AT}"
    echo "# Domains: ${UNIQUE_COUNT}"
    awk '{ print "0.0.0.0 " $1 }' "$TMP_UNIQUE"
  } > "${TARGET_FILE}.tmp"
  mv "${TARGET_FILE}.tmp" "$TARGET_FILE"

  echo "=== Prune Applied ==="
  echo "Updated file   : $TARGET_FILE ($TOTAL_TARGET -> $UNIQUE_COUNT unique domains)"
  echo "Removed        : $OVERLAP_COUNT duplicates already in $REFERENCE_FILE"
  exit 0
fi

echo "=== Dry-Run Prune Summary (No files modified; pass --apply to overwrite) ==="
echo "Target file    : $TARGET_FILE ($TOTAL_TARGET unique domains)"
echo "Reference file : $REFERENCE_FILE"
echo "Already in ref : $OVERLAP_COUNT"
echo "Unique only    : $UNIQUE_COUNT"
echo ""

if [ "$OVERLAP_COUNT" -gt 0 ]; then
  echo "--- Overlapping domains (first 15) ---"
  head -n 15 "$TMP_OVERLAP"
  echo ""
fi

if [ "$UNIQUE_COUNT" -gt 0 ]; then
  echo "--- Unique domains in $TARGET_FILE (first 25) ---"
  head -n 25 "$TMP_UNIQUE"
fi
