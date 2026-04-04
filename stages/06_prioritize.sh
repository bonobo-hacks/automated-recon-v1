#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

MASTER="$ROOT_DIR/data/master_urls.tsv"
WEB_DIR="$ROOT_DIR/output/web"
API_DIR="$ROOT_DIR/output/api"
FINDINGS_DIR="$ROOT_DIR/output/findings"
MANUAL="$ROOT_DIR/output/manual_review.txt"

OUTPUT="$ROOT_DIR/output/priority.txt"
LOG_FILE="$ROOT_DIR/logs/06_prioritize.log"

TMP_DIR="$ROOT_DIR/data/tmp_prioritize"
mkdir -p "$TMP_DIR"

: > "$LOG_FILE"
: > "$OUTPUT"

echo "[*] Starting prioritization stage" | tee -a "$LOG_FILE"

# -------------------------
# Step 1: Collect all IDs
# -------------------------
cat "$WEB_DIR"/*.txt "$API_DIR"/*.txt 2>/dev/null \
    | sort -u > "$TMP_DIR/all_ids.txt"

# -------------------------
# Step 2: Initialize scores
# -------------------------
awk '{print $1"\t0"}' "$TMP_DIR/all_ids.txt" > "$TMP_DIR/scores.tsv"

# Helper: increment score
inc_score() {
    local ids_file="$1"
    local weight="$2"

    while read -r id; do
        awk -F'\t' -v id="$id" -v w="$weight" 'BEGIN{OFS="\t"}
        $1==id {$2+ = w} {print}' "$TMP_DIR/scores.tsv" > "$TMP_DIR/tmp.tsv" \
        && mv "$TMP_DIR/tmp.tsv" "$TMP_DIR/scores.tsv"
    done < "$ids_file"
}

# -------------------------
# Step 3: Apply weights
# -------------------------

# High-value buckets
inc_score "$API_DIR/idor.txt" 5
inc_score "$WEB_DIR/idor.txt" 4

inc_score "$API_DIR/auth.txt" 5
inc_score "$WEB_DIR/auth.txt" 4

inc_score "$API_DIR/access_control.txt" 5
inc_score "$WEB_DIR/access_control.txt" 4

# API endpoints generally higher value
inc_score "$API_DIR/filtered.txt" 3

# Multi-bucket boost
cat "$WEB_DIR"/*.txt "$API_DIR"/*.txt \
    | sort | uniq -c | awk '$1 > 1 {print $2}' > "$TMP_DIR/multi.txt"

inc_score "$TMP_DIR/multi.txt" 3

# Interesting findings
if [[ -f "$MANUAL" ]]; then
    awk '{print $1}' "$MANUAL" > "$TMP_DIR/manual_ids.txt"
    inc_score "$TMP_DIR/manual_ids.txt" 5
fi

# -------------------------
# Step 4: De-prioritize low-value
# -------------------------
awk -F'\t' 'BEGIN{OFS="\t"}
{
    url_cmd = "awk -F\"\\t\" \047$1==\"" $1 "\" {print $2}\047 " "'"$MASTER"'"
    url_cmd | getline url
    close(url_cmd)

    if (url ~ /search=|q=|query=/) {
        $2 -= 3
    }

    print
}' "$TMP_DIR/scores.tsv" > "$TMP_DIR/scored.tsv"

# -------------------------
# Step 5: Sort and select top
# -------------------------
sort -k2 -nr "$TMP_DIR/scored.tsv" > "$TMP_DIR/sorted.tsv"

head -n 100 "$TMP_DIR/sorted.tsv" > "$TMP_DIR/top.tsv"

# -------------------------
# Step 6: Resolve IDs → URLs
# -------------------------
while IFS=$'\t' read -r id score; do
    url=$(awk -F'\t' -v id="$id" '$1==id {print $2}' "$MASTER")
    [[ -z "$url" ]] && continue
    echo -e "$id\t$score\t$url" >> "$OUTPUT"
done < "$TMP_DIR/top.tsv"

echo "[*] Prioritization complete. Output: $OUTPUT" | tee -a "$LOG_FILE"
