#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

MASTER="$ROOT_DIR/data/master_urls.tsv"
WEB_DIR="$ROOT_DIR/output/web"
API_DIR="$ROOT_DIR/output/api"

FINDINGS_DIR="$ROOT_DIR/output/findings"
MANUAL="$ROOT_DIR/output/manual_review.txt"
EVIDENCE_DIR="$ROOT_DIR/evidence"
LOG_FILE="$ROOT_DIR/logs/05_scan.log"

mkdir -p "$FINDINGS_DIR" "$EVIDENCE_DIR"
: > "$LOG_FILE"
: > "$MANUAL"

echo "[*] Starting scan stage" | tee -a "$LOG_FILE"

# Helper: resolve ID → URL
get_url() {
    awk -F'\t' -v id="$1" '$1==id {print $2}' "$MASTER"
}

# Helper: basic scan
scan_url() {
    local id="$1"
    local url="$2"

    response=$(httpx -silent -status-code -content-length -json -u "$url" 2>/dev/null || true)

    status=$(echo "$response" | grep -o '"status-code":[0-9]*' | cut -d: -f2)
    length=$(echo "$response" | grep -o '"content-length":[0-9]*' | cut -d: -f2)

    body=$(curl -s "$url" | head -c 2000)

    interesting=0
    reason=""

    # Heuristics
    if echo "$url" | grep -Eiq 'id=|user|account|org'; then
        interesting=1
        reason+="idor_candidate;"
    fi

    if echo "$body" | grep -Eiq 'error|exception|stack|trace'; then
        interesting=1
        reason+="error_leak;"
    fi

    if echo "$body" | grep -Eiq '^\{.*\}$'; then
        interesting=1
        reason+="json_response;"
    fi

    if [[ "$status" == "200" && "$length" -gt 1000 ]]; then
        interesting=1
        reason+="data_rich;"
    fi

    if [[ "$interesting" -eq 1 ]]; then
        echo "$id | $reason" >> "$MANUAL"

        {
            echo "ID: $id"
            echo "URL: $url"
            echo "Status: $status"
            echo "Length: $length"
            echo "Reason: $reason"
            echo "----- RESPONSE SNIPPET -----"
            echo "$body"
        } > "$EVIDENCE_DIR/$id.txt"
    fi

    echo "$id | status:$status | len:$length | $reason"
}

# Process a bucket
process_bucket() {
    local file="$1"
    local name="$2"

    local out="$FINDINGS_DIR/$name.txt"
    : > "$out"

    [[ ! -f "$file" ]] && return

    while read -r id; do
        url=$(get_url "$id")
        [[ -z "$url" ]] && continue

        result=$(scan_url "$id" "$url")
        echo "$result" >> "$out"

    done < "$file"
}

# Buckets to process
for dir in "$WEB_DIR" "$API_DIR"; do
    for file in "$dir"/*.txt; do
        name=$(basename "$file" .txt)
        process_bucket "$file" "$name"
    done
done

# Lightweight XSS scan (dalfox)
if [[ -f "$WEB_DIR/xss.txt" ]]; then
    echo "[*] Running dalfox (light)" | tee -a "$LOG_FILE"
    while read -r id; do
        url=$(get_url "$id")
        [[ -z "$url" ]] && continue

        echo "$url" | dalfox pipe --silence >> "$FINDINGS_DIR/xss.txt" 2>/dev/null || true
    done < "$WEB_DIR/xss.txt"
fi

# Limited SQLi scan
if [[ -f "$WEB_DIR/sqli.txt" ]]; then
    echo "[*] Running sqlmap (limited)" | tee -a "$LOG_FILE"
    head -n 20 "$WEB_DIR/sqli.txt" | while read -r id; do
        url=$(get_url "$id")
        [[ -z "$url" ]] && continue

        sqlmap -u "$url" --batch --level 1 --risk 1 \
            >> "$FINDINGS_DIR/sqli.txt" 2>/dev/null || true
    done
fi

echo "[*] Scan stage complete" | tee -a "$LOG_FILE"
