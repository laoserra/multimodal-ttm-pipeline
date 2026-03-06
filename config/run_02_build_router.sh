#!/usr/bin/env bash

# ==========================================================
# Script: config/run_02_build_router.sh
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ==========================================================
#
# Wrapper to build the R5 routing network.
#
# Description:
#   - Reads routing log configuration from config/pipeline.yaml
#   - Runs R/02_build_router.R
#   - Writes structured stdout and stderr logs
#
# Usage (run from project root):
#
#   bash config/run_02_build_router.sh
#
#   Dry run option:
#   bash config/run_02_build_router.sh --dry-run
#
# Configuration:
#   - config/pipeline.yaml
#
# Notes:
#   - Stops immediately if router build fails
#
# ==========================================================

set -euo pipefail

# 1. Load dynamic environment (Memory/Threads)
source config/setup_env.sh

PIPELINE_YAML="config/pipeline.yaml"

# 2. Setup System Error Logging
# We extract paths from YAML to ensure alignment with the R script
LOG_DIR=$(yq e ".pipeline.log_dir" "$PIPELINE_YAML")
ROUTER_LOG_DIR=$(yq e ".pipeline.routing.log_dir" "$PIPELINE_YAML")
SYSTEM_ERR_LOG="$LOG_DIR/$ROUTER_LOG_DIR/system_router_stderr.log"

mkdir -p "$(dirname "$SYSTEM_ERR_LOG")"

# 3. Handle Dry Run Notification
# If the user passed --dry-run, we show a blue notice in the terminal
if [[ "$*" == *"--dry-run"* ]]; then
    echo -e "\033[0;34m[NOTICE] Running in DRY-RUN mode. No files will be modified.\033[0m"
fi

echo "Starting Router Build Process..."

# 4. Run R script
# "$@" passes all command line arguments (like --dry-run) to Rscript.
# We redirect stderr to a system log to catch JVM crashes.
Rscript R/02_build_router.R "$@" 2> >(tee -a "$SYSTEM_ERR_LOG" >&2)

echo "Process finished. Detailed logs: $LOG_DIR/$ROUTER_LOG_DIR/"
