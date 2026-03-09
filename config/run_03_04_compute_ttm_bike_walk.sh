#!/usr/bin/env bash

# ==========================================================
# Script: config/run_03_04_compute_ttm_bike_walk.sh
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ==========================================================
#
# Wrapper to compute Travel Time Matrices (TTM)
# for WALK and BICYCLE modes.
#
# Description:
#   - Reads TTM modes from config/pipeline.yaml OR from Snakefile
#   - Runs R/03_compute_ttm_bike_walk.R per mode
#   - Conditionally runs R/04_adjust_ttm_bike.R for BICYCLE
#
# Usage (run from project root, if running outside snakemake):
#
#   bash config/run_03_04_compute_ttm_bike_walk.sh
#
#   Dry run option:
#   bash config/run_05_compute_ttm_transit.sh --dry-run
#
# Configuration:
#   - config/pipeline.yaml
#
# Notes:
#   - Designed for controlled pipeline execution
#   - Stops immediately if any step fails
#
# ==========================================================

set -euo pipefail

# 1. Load dynamic environment (Memory/Threads)
source config/setup_env.sh

PIPELINE_YAML="config/pipeline.yaml"

# 2. Determine Modes to Process
# ---------------------------------------------------------
# Check if an argument was passed (e.g., from Snakemake)
if [ -n "${1:-}" ]; then
    echo "▶ Single Mode Detected: Processing only [$1]"
    TTM_MODES="$1"
else
    # Fallback: Read all modes from YAML for independent manual runs
    echo "▶ No argument detected: Reading all modes from $PIPELINE_YAML"
    TTM_MODES=$(yq e ".pipeline.ttm.modes[]" "$PIPELINE_YAML")
fi

# Ensure TTM_MODES is not empty before proceeding
if [ -z "$TTM_MODES" ]; then
    echo "❌ Error: No modes found. Check your YAML or command line arguments."
    exit 1
fi
# ---------------------------------------------------------

LOG_DIR=$(yq e ".pipeline.log_dir" "$PIPELINE_YAML")
TTM_LOG_DIR=$(yq e ".pipeline.ttm.log_dir" "$PIPELINE_YAML")

# Define system error log for JVM or script startup crashes
SYSTEM_ERR_LOG="$LOG_DIR/$TTM_LOG_DIR/system_bike_walk_stderr.log"
mkdir -p "$(dirname "$SYSTEM_ERR_LOG")"

echo "Started Bike/Walk pipeline at: $(date -u)"
echo "Detailed logs in: $LOG_DIR/$TTM_LOG_DIR/"

# 3. Run TTM computation loop
for MODE in $TTM_MODES; do
    echo "=== Running TTM for mode: $MODE ==="

    # Capture stderr to the system log while letting the R script handle its own stdout logging
    if ! Rscript R/03_compute_ttm_bike_walk.R "$MODE" 2> >(tee -a "$SYSTEM_ERR_LOG" >&2); then
        echo "❌ TTM computation failed for mode: $MODE. See $SYSTEM_ERR_LOG"
        exit 1
    fi

    # -------------------------
    # Conditional bike adjustment
    # -------------------------
    if [[ "$MODE" == "BICYCLE" ]]; then
        echo "✔ Running bicycle TTM adjustment"
        if ! Rscript R/04_adjust_ttm_bike.R 2> >(tee -a "$SYSTEM_ERR_LOG" >&2); then
            echo "❌ TTM adjustment failed. See $SYSTEM_ERR_LOG"
            exit 1
        fi
    fi
done

echo "Finished Bike/Walk pipeline at: $(date -u)"
