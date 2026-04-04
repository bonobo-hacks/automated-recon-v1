#!/bin/bash

set -euo pipefail

# Paths
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INPUT_FILE="$ROOT_DIR/data/hosts.txt"
OUTPUT_FILE="$ROOT_DIR/data/master_urls.tsv"
LOG_FILE="$ROOT_DIR/logs/02_collection.log"
TMP_DIR="$ROOT_DIR/data/tmp_collection"

mkdir -p "$TMP_DIR"
: > "$LOG_FILE"

echo "[*] Starting collection stage" | tee -a "$LOG_FILE"

# Extract hosts (remove tag column from previous stage)
cut -f1 "$INPUT_FILE" > "$TMP_DIR/hosts_clean.txt"

# -------------------------
# Step 1: Katana crawling (with JS crawling)
# -------------------------
echo "[*] Running katana (with -jc)" | tee -a "$LOG_FILE"
katana -list "$TMP_DIR/hosts_clean.txt" -silent -jc \
    | tee "$TMP_DIR/katana_urls.txt" >> "$LOG_FILE"

# -------------------------
# Step 2: gau (historical)
# -------------------------
echo "[*] Running gau" | tee -a "$LOG_FILE"
gau < "$TMP_DIR/hosts_clean.txt" \
    | tee "$TMP_DIR/gau_urls.txt" >> "$LOG_FILE"

# -------------------------
# Step 3: Combine + dedupe
# -------------------------
cat "$TMP_DIR/katana_urls.txt" \
    | sed 's/^/katana\t/' > "$TMP_DIR/tagged_katana.txt"

cat "$TMP_DIR/gau_urls.txt" \
    | sed 's/^/gau\t/' > "$TMP_DIR/tagged_gau.txt"

cat "$TMP_DIR/tagged_katana.txt" "$TMP_DIR/tagged_gau.txt" \
    | awk -F'\t' '{print $2"\t"$1}' \
    | sort -u > "$TMP_DIR/unique_urls.txt"

# -------------------------
# Step 4: Assign IDs
# -------------------------
echo -e "ID\tURL\tSOURCE\tTAGS" > "$OUTPUT_FILE"

ID=1
while IFS=$'\t' read -r url source; do
    printf "ID%06d\t%s\t%s\traw\n" "$ID" "$url" "$source" >> "$OUTPUT_FILE"
    ((ID++))
done < "$TMP_DIR/unique_urls.txt"

echo "[*] Collection complete. Output: $OUTPUT_FILE" | tee -a "$LOG_FILE"