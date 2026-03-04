#!/usr/bin/env bash

# ==========================================================
# Script: config/run_05_compute_ttm_transit.sh
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ==========================================================
#
# Wrapper to compute Transit Travel Time Matrix (TTM)
#
# Description:
#   - Reads logging configuration from config/pipeline.yaml
#   - Runs R/05_compute_ttm_transit.R
#   - Writes structured logs to the TTM log directory
#
# Usage (run from project root):
#
#   bash config/run_05_compute_ttm_transit.sh
#
# Usage (if dry running from project root):
#
#   bash config/run_05_compute_ttm_transit.sh --dry-run
#
# Configuration:
#   - config/pipeline.yaml
#
# ==========================================================

set -euo pipefail

# 1. Load dynamic environment (Memory/Threads)
source config/setup_env.sh

PIPELINE_YAML="config/pipeline.yaml"

# 2. Setup System Error Logging (backup for JVM/R startup crashes).
LOG_DIR=$(yq e ".pipeline.log_dir" "$PIPELINE_YAML")
TTM_LOG_DIR=$(yq e ".pipeline.ttm.log_dir" "$PIPELINE_YAML")
SYSTEM_ERR_LOG="$LOG_DIR/$TTM_LOG_DIR/system_transit_stderr.log"

mkdir -p "$(dirname "$SYSTEM_ERR_LOG")"

echo "Starting Transit TTM calculation..."
echo "Application logs are being written to: $LOG_DIR/$TTM_LOG_DIR/"

# 3. Run R script
# Redirect stderr to a file so catch Java-level crashes can be caught.
Rscript R/05_compute_ttm_transit.R "$@" 2> >(tee -a "$SYSTEM_ERR_LOG" >&2)

echo "Process finished."
