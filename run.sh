#!/bin/bash

set -euo pipefail
trap 'echo "[ERROR] Command failed at line $LINENO: $BASH_COMMAND" | tee -a "$LOG_FILE"' ERR

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="$ROOT_DIR/config/settings.conf"
LOG_FILE="$ROOT_DIR/logs/run.log"

echo "ROOT_DIR=$ROOT_DIR"

INTERACTIVE=0
STAGE="all"

# -------------------------
# Parse arguments
# -------------------------
while [[ $# -gt 0 ]]; do
    case $1 in
        --interactive)
            INTERACTIVE=1
            shift
            ;;
        --stage)
            STAGE="$2"
            shift 2
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

mkdir -p "$ROOT_DIR/logs"
: > "$LOG_FILE"

echo "[*] Starting pipeline" | tee -a "$LOG_FILE"

# -------------------------
# Load config
# -------------------------
if [[ -f "$CONFIG" ]]; then
    source "$CONFIG"
else
    echo "[!] Missing config/settings.conf" | tee -a "$LOG_FILE"
    exit 1
fi

# -------------------------
# Validate structure
# -------------------------
REQUIRED_DIRS=(
    "$ROOT_DIR/config"
    "$ROOT_DIR/data"
    "$ROOT_DIR/stages"
    "$ROOT_DIR/output/web"
    "$ROOT_DIR/output/api"
    "$ROOT_DIR/output/findings"
    "$ROOT_DIR/logs"
    "$ROOT_DIR/evidence"
)

for dir in "${REQUIRED_DIRS[@]}"; do
    [[ ! -d "$dir" ]] && mkdir -p "$dir"
done

# -------------------------
# Stage runner
# -------------------------
run_stage() {
    local num="$1"
    local script="$ROOT_DIR/stages/$num"

    if [[ "$STAGE" != "all" && "$STAGE" != "$num" ]]; then
        return
    fi

    if [[ ! -f "$script" ]]; then
        echo "[!] Missing script: $script" | tee -a "$LOG_FILE"
        exit 1
    fi

    echo "[*] Running $num" | tee -a "$LOG_FILE"
    bash "$script" | tee -a "$LOG_FILE"

    if [[ "$INTERACTIVE" -eq 1 ]]; then
        echo "[*] Checkpoint reached after $num"
        read -p "Continue? (y/n): " choice
        [[ "$choice" != "y" ]] && exit 0
    fi
}

# -------------------------
# Input validation per stage
# -------------------------
validate_stage_inputs() {
    case $1 in
        01_discovery.sh)
            if [[ ! -f "$ROOT_DIR/config/scope.txt" ]]; then
                echo "Missing scope.txt"
                exit 1
            fi
            ;;
        02_collection.sh)
            [[ ! -f "$ROOT_DIR/data/hosts.txt" ]] && echo "Missing hosts.txt" && exit 1
            ;;
        03_filtering.sh)
            [[ ! -f "$ROOT_DIR/data/master_urls.tsv" ]] && echo "Missing master_urls.tsv" && exit 1
            ;;
        04_bucketize.sh)
            [[ ! -f "$ROOT_DIR/output/web/filtered.txt" ]] && exit 1
            [[ ! -f "$ROOT_DIR/output/api/filtered.txt" ]] && exit 1
            ;;
        05_scan.sh)
            [[ ! -f "$ROOT_DIR/data/master_urls.tsv" ]] && exit 1
            ;;
        06_prioritize.sh)
            [[ ! -d "$ROOT_DIR/output/findings" ]] && exit 1
            ;;
    esac
}

# -------------------------
# Execution order
# -------------------------
STAGES=(
    "01_discovery.sh"
    "02_collection.sh"
    "03_filtering.sh"
    "04_bucketize.sh"
    "05_scan.sh"
    "06_prioritize.sh"
)

for stage_script in "${STAGES[@]}"; do
    validate_stage_inputs "$stage_script"
    run_stage "$stage_script"
done

echo "[*] Pipeline complete" | tee -a "$LOG_FILE"
