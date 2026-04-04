#!/bin/bash

set -euo pipefail

# Paths
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCOPE_FILE="$ROOT_DIR/config/scope.txt"
SETTINGS_FILE="$ROOT_DIR/config/settings.conf"
OUTPUT_FILE="$ROOT_DIR/data/hosts.txt"
LOG_FILE="$ROOT_DIR/logs/01_discovery.log"
TMP_DIR="$ROOT_DIR/data/tmp_discovery"

[[ -s "$SCOPE_FILE" ]] || { echo "Scope file empty"; exit 1; }

mkdir -p "$TMP_DIR"
: > "$LOG_FILE"

echo "[*] Starting discovery stage" | tee -a "$LOG_FILE"

# Load settings if present
if [[ -f "$SETTINGS_FILE" ]]; then
    source "$SETTINGS_FILE"
fi

# Defaults (can be overridden in settings.conf)
SUBFINDER_RATE="${SUBFINDER_RATE:-50}"
HTTPX_RATE="${HTTPX_RATE:-50}"
SHUFFLEDNS_RESOLVERS="$ROOT_DIR/config/resolvers.txt"

# Step 1: Subfinder
echo "[*] Running subfinder" | tee -a "$LOG_FILE"
subfinder -dL "$SCOPE_FILE" -silent -rl "$SUBFINDER_RATE" \
    | tee "$TMP_DIR/subfinder.txt" >> "$LOG_FILE"

# Step 2: Alterx (permutations)
# echo "[*] Running alterx" | tee -a "$LOG_FILE"
# alterx -l "$TMP_DIR/subfinder.txt" \
#     | tee "$TMP_DIR/alterx.txt" >> "$LOG_FILE"

# # Combine and dedupe
# cat "$TMP_DIR/subfinder.txt" "$TMP_DIR/alterx.txt" \
#     | sort -u > "$TMP_DIR/all_subs.txt"

# Step 3: Shuffledns (resolve)
echo "[*] Running shuffledns" | tee -a "$LOG_FILE"
shuffledns -l "$TMP_DIR/subfinder.txt" -r "$SHUFFLEDNS_RESOLVERS" -o "$TMP_DIR/resolved.txt" -mode resolve -t 10000 -v \
#    | tee "$TMP_DIR/resolved.txt" >> "$LOG_FILE"

# Step 4: Httpx (alive check)
echo "[*] Running httpx" | tee -a "$LOG_FILE"

httpx -l "$TMP_DIR/resolved.txt" -silent -no-color -rl "$HTTPX_RATE" \
    | tee "$TMP_DIR/httpx_raw.txt" \
    | awk '{print $1}' \
    | sort -u > "$TMP_DIR/live_hosts.txt"

# Separate JSON output with headers + metadata
httpx -l "$TMP_DIR/resolved.txt" -silent -json -rl "$HTTPX_RATE" \
    > "$TMP_DIR/httpx.txt"

# Final output with source tag
awk '{print $0"\tdiscovery"}' "$TMP_DIR/live_hosts.txt" > "$OUTPUT_FILE"

echo "[*] Discovery complete. Output: $OUTPUT_FILE" | tee -a "$LOG_FILE"
