#!/bin/bash

set -euo pipefail

# Paths
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MASTER="$ROOT_DIR/data/master_urls.tsv"
WEB_IN="$ROOT_DIR/output/web/filtered.txt"
API_IN="$ROOT_DIR/output/api/filtered.txt"
LOG_FILE="$ROOT_DIR/logs/04_bucketize.log"

WEB_OUT_DIR="$ROOT_DIR/output/web"
API_OUT_DIR="$ROOT_DIR/output/api"

: > "$LOG_FILE"

echo "[*] Starting bucketization stage" | tee -a "$LOG_FILE"

# Buckets
WEB_BUCKETS=(idor auth access_control xss sqli ssrf lfi redirect debug upload cors)
API_BUCKETS=(idor auth access_control xss sqli ssrf lfi redirect debug upload cors graphql)

# Initialize files
for b in "${WEB_BUCKETS[@]}"; do
    : > "$WEB_OUT_DIR/$b.txt"
done

for b in "${API_BUCKETS[@]}"; do
    : > "$API_OUT_DIR/$b.txt"
done

# Helper: get URL by ID
get_url() {
    awk -F'\t' -v id="$1" '$1==id {print $2}' "$MASTER"
}

# Pattern checks
is_idor() {
    grep -Eiq '([?&](id|user_id|account|org|project|uid)=|/[0-9a-fA-F-]{6,})'
}
is_auth() {
    grep -Eiq '(login|auth|token|session|oauth|jwt|signin|signup)'
}
is_access() {
    grep -Eiq '(admin|internal|staff|dashboard|role|permission)'
}
is_xss() {
    grep -Eiq '(q=|search=|query=|input=)'
}
is_sqli() {
    grep -Eiq '(id=|select|query=)'
}
is_ssrf() {
    grep -Eiq '(url=|uri=|dest=|redirect=|callback=)'
}
is_lfi() {
    grep -Eiq '(file=|path=|page=)'
}
is_redirect() {
    grep -Eiq '(redirect=|url=|next=|return=)'
}
is_debug() {
    grep -Eiq '(debug|test|dev|stage)'
}
is_upload() {
    grep -Eiq '(upload|file|multipart)'
}
is_cors() {
    grep -Eiq '(origin|cors)'
}
is_graphql() {
    grep -Eiq '(graphql)'
}

# Process function
process_ids() {
    local input_file=$1
    local out_dir=$2
    shift 2
    local buckets=("$@")

    while read -r id; do
        url=$(get_url "$id")
        [[ -z "$url" ]] && continue

        for b in "${buckets[@]}"; do
            case "$b" in
                idor) echo "$url" | is_idor && echo "$id" >> "$out_dir/idor.txt" ;;
                auth) echo "$url" | is_auth && echo "$id" >> "$out_dir/auth.txt" ;;
                access_control) echo "$url" | is_access && echo "$id" >> "$out_dir/access_control.txt" ;;
                xss) echo "$url" | is_xss && echo "$id" >> "$out_dir/xss.txt" ;;
                sqli) echo "$url" | is_sqli && echo "$id" >> "$out_dir/sqli.txt" ;;
                ssrf) echo "$url" | is_ssrf && echo "$id" >> "$out_dir/ssrf.txt" ;;
                lfi) echo "$url" | is_lfi && echo "$id" >> "$out_dir/lfi.txt" ;;
                redirect) echo "$url" | is_redirect && echo "$id" >> "$out_dir/redirect.txt" ;;
                debug) echo "$url" | is_debug && echo "$id" >> "$out_dir/debug.txt" ;;
                upload) echo "$url" | is_upload && echo "$id" >> "$out_dir/upload.txt" ;;
                cors) echo "$url" | is_cors && echo "$id" >> "$out_dir/cors.txt" ;;
                graphql) echo "$url" | is_graphql && echo "$id" >> "$out_dir/graphql.txt" ;;
            esac
        done

    done < "$input_file"

    # Deduplicate each bucket
    for b in "${buckets[@]}"; do
        sort -u "$out_dir/$b.txt" -o "$out_dir/$b.txt"
    done
}

# Run for web and api
process_ids "$WEB_IN" "$WEB_OUT_DIR" "${WEB_BUCKETS[@]}"
process_ids "$API_IN" "$API_OUT_DIR" "${API_BUCKETS[@]}"

echo "[*] Bucketization complete" | tee -a "$LOG_FILE"
