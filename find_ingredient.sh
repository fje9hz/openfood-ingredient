#!/usr/bin/env bash
# Usage: ./find_ingredient.sh -i "<ingredient>" -d /path/to/folder
# Input: products.csv (TSV) must exist inside the folder.
# Output: product_name<TAB>code for matches, then a final summary line.

set -euo pipefail

INGREDIENT=""
DATA_DIR=""

usage() {
  echo "Usage: $0 -i \"<ingredient>\" -d /path/to/folder"
  echo "  -i ingredient to search (case insensitive)"
  echo "  -d folder containing products.csv (tab separated)"
  echo "  -h show help"
}

while getopts ":i:d:h" opt; do
  case "$opt" in
    i) INGREDIENT="$OPTARG" ;;
    d) DATA_DIR="$OPTARG" ;;
    h) usage; exit 0 ;;
    :) echo "ERROR: -$OPTARG requires an argument" >&2; usage; exit 1 ;;
    \?) echo "ERROR: Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
  esac
done

[ -z "${INGREDIENT:-}" ] && { echo "ERROR: -i <ingredient> is required" >&2; usage; exit 1; }
[ -z "${DATA_DIR:-}" ] && { echo "ERROR: -d /path/to/folder is required" >&2; usage; exit 1; }

[ -d "$DATA_DIR" ] || { echo "ERROR: $DATA_DIR is not a directory" >&2; exit 1; }

CSV="$DATA_DIR/products.csv"
[ -s "$CSV" ] || { echo "ERROR: $CSV not found or empty." >&2; exit 1; }

for cmd in csvcut csvgrep csvformat; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: $cmd not found." >&2; exit 1; }
done

# Allow up to 1 GB per field in csvkit parsing
export CSVKIT_FIELD_SIZE_LIMIT=1000000000

# Check required columns exist in header
HEADER="$(head -n 1 "$CSV" | tr -d '\r')"
TAB=$'\t'

has_col() {
  local col="$1"
  case "$HEADER" in
    "$col"|"$col"$TAB*|*"$TAB$col"$TAB*|*"$TAB$col") return 0 ;;
    *) return 1 ;;
  esac
}

for col in ingredients_text product_name code; do
  has_col "$col" || { echo "ERROR: missing column $col" >&2; exit 1; }
done

# Escape regex metacharacters so the ingredient is treated like a literal string
escape_regex() {
  printf '%s' "$1" | sed -e 's/[][\/.^$*+?(){}|\\]/\\&/g'
}

PATTERN="(?i)$(escape_regex "$INGREDIENT")"

tmp_matches="$(mktemp)"
trap 'rm -f "$tmp_matches"' EXIT

csvcut -t -c ingredients_text,product_name,code "$CSV" \
  | csvgrep -c ingredients_text -r "$PATTERN" \
  | csvcut -c product_name,code \
  | csvformat -T \
  | tail -n +2 \
  | sed -e "s/^${TAB}/MISSING_PRODUCT_NAME${TAB}/" -e "s/${TAB}\$/${TAB}MISSING_CODE/" \
  | tee "$tmp_matches"

count="$(wc -l < "$tmp_matches" | tr -d ' ')"
echo "Found ${count} product(s) containing: \"${INGREDIENT}\""

