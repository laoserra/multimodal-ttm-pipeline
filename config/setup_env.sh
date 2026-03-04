#!/usr/bin/env bash

# ==========================================================
# Script: script/setup_env.sh
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ==========================================================
#
# Configure runtime environment for routing and TTM steps.
#
# Description:
#   - Detects total system RAM and allocates 75% to the JVM
#   - Ensures a minimum of 4GB Java heap
#   - Detects available CPU cores
#   - Reserves one core for the OS (uses N-1 for R5R)
#   - Exports environment variables used by R5/R5R
#
# Usage:
#
#   Source this script before running routing or TTM steps:
#
#     source config/setup_env.sh
#
#   or inside Snakemake:
#
#     shell:
#         "source config/setup_env.sh && Rscript R/02_build_router.R"
#
# Environment Variables Set:
#
#   _JAVA_OPTIONS  → JVM heap size and Garbage Collection strategy
#   JAVA_MEM_GB    → Heap size (GB)
#   R5R_THREADS    → Number of threads for R5R
#
# Notes:
#   - Must be sourced (not executed) to persist variables
#   - Designed for Linux environments
#   - Safe for local and server execution
#
# ==========================================================

# 1. Calculate 75% of total RAM for the JVM
TOTAL_MEM_GB=$(free -g | awk '/^Mem:/{print $2}')
JAVA_MEM_GB=$((TOTAL_MEM_GB * 3 / 4))

# Safety floor
if ((JAVA_MEM_GB < 4)); then JAVA_MEM_GB=4; fi

# 2. Export the "Aggressive" variables
export _JAVA_OPTIONS="-Xmx${JAVA_MEM_GB}G -XX:+UseG1GC"
export JAVA_MEM_GB=$JAVA_MEM_GB

# 3. Calculate Cores (Total - 1) for R5R internal use
TOTAL_CORES=$(nproc)
export R5R_THREADS=$((TOTAL_CORES > 1 ? TOTAL_CORES - 1 : 1))

echo "Environment: Java ${JAVA_MEM_GB}G | Threads ${R5R_THREADS}"
