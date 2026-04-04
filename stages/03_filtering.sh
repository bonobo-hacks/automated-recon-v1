#!/bin/bash

set -euo pipefail

# Paths
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INPUT_FILE="$ROOT_DIR/data/master_urls.tsv"
WEB_OUT="$ROOT_DIR/output/web/filtered.txt"
API_OUT="$ROOT_DIR/output/api/filtered.txt"
LOG_FILE="$ROOT_DIR/logs/03_filtering.log"
TMP_DIR="$ROOT_DIR/data/tmp_filtering"

mkdir -p "$TMP_DIR"
: > "$LOG_FILE"
: > "$WEB_OUT"
: > "$API_OUT"

echo "[*] Starting filtering stage" | tee -a "$LOG_FILE"

# Remove header
tail -n +2 "$INPUT_FILE" > "$TMP_DIR/all.tsv"

# Extract ID + URL
awk -F'\t' '{print $1"\t"$2}' "$TMP_DIR/all.tsv" > "$TMP_DIR/id_url.txt"

# Normalize URLs
cut -f2 "$TMP_DIR/id_url.txt" | uro > "$TMP_DIR/normalized_urls.txt"

# Re-map normalized URLs back to IDs (first match wins)
paste "$TMP_DIR/id_url.txt" "$TMP_DIR/normalized_urls.txt" \
    | awk -F'\t' '{print $1"\t"$3}' \
    | sort -u > "$TMP_DIR/id_norm.txt"

# High-signal filtering
grep -Ei '(\?|=|/api/|/v[0-9]+/|graphql|login|auth|token|session|oauth|admin|internal|user|account|org|project|id=)' \
    "$TMP_DIR/id_norm.txt" > "$TMP_DIR/high_signal.txt"

# Collapse by behavior (parameter normalization)
cut -f2 "$TMP_DIR/high_signal.txt" \
    | qsreplace FUZZ \
    | sort -u > "$TMP_DIR/patterns.txt"

# Map patterns back to IDs
> "$TMP_DIR/final_ids.txt"
while read -r pattern; do
    grep -F "$pattern" "$TMP_DIR/high_signal.txt" | head -n 1 >> "$TMP_DIR/final_ids.txt" || true
done < "$TMP_DIR/patterns.txt"

# Split API vs WEB
while IFS=$'\t' read -r id url; do
    if echo "$url" | grep -Eiq '(/api/|/v[0-9]+/|graphql|\.json)'; then
        echo "$url" >> "$API_OUT"
        tag="api,filtered"
    else
        echo "$url" >> "$WEB_OUT"
        tag="web,filtered"
    fi

    # Update TAGS in master file
    awk -F'\t' -v id="$id" -v tag="$tag" 'BEGIN{OFS="\t"} 
        $1==id {$4=$4","tag} {print}' "$INPUT_FILE" > "$TMP_DIR/tmp.tsv" \
        && mv "$TMP_DIR/tmp.tsv" "$INPUT_FILE"

done < "$TMP_DIR/final_ids.txt"

echo "[*] Filtering complete. Outputs:"
echo " - $WEB_OUT"
echo " - $API_OUT" | tee -a "$LOG_FILE"
