#!/usr/bin/env bash
# ==========================================================
# config/wrapper_compute_ttm.sh
# ----------------------------------------------------------
# Wrapper to compute TTM (walk or bicycle) safely
# Optionally runs bicycle TTM adjustment
# ==========================================================

set -euo pipefail

PIPELINE_YAML="config/pipeline.yaml"

# -----------------------------
# Read config
# -----------------------------
MODES_PATH=".pipeline.ttm.modes[]"     # WALK | BICYCLE
LOG_DIR_KEY=".pipeline.log_dir"
TTM_LOG_DIR_KEY=".pipeline.ttm.log_dir"
TTM_LOG_FILE_KEY=".pipeline.ttm.log_file_base"

TTM_MODES=$(yq e "$MODES_PATH" "$PIPELINE_YAML")
LOG_DIR=$(yq e "$LOG_DIR_KEY" "$PIPELINE_YAML")
TTM_LOG_DIR=$(yq e "$TTM_LOG_DIR_KEY" "$PIPELINE_YAML")
TTM_LOG_FILE=$(yq e "$TTM_LOG_FILE_KEY" "$PIPELINE_YAML")

FULL_LOG_DIR="$LOG_DIR/$TTM_LOG_DIR"
mkdir -p "$FULL_LOG_DIR"

TTM_LOG="$FULL_LOG_DIR/$TTM_LOG_FILE"

echo "✔ TTM mode: $MODE"

# -----------------------------
# Resource defaults
# -----------------------------
DEFAULT_MEMORY_SUBTRACT=14
DEFAULT_THREADS_SUBTRACT=2

MEMORY_SUBTRACT=$(yq e ".pipeline.resources.default_memory_subtract // $DEFAULT_MEMORY_SUBTRACT" "$PIPELINE_YAML")
THREADS_SUBTRACT=$(yq e ".pipeline.resources.default_threads_subtract // $DEFAULT_THREADS_SUBTRACT" "$PIPELINE_YAML")

# -------------------------
# Detect free memory (GB)
# -------------------------
if command -v free >/dev/null 2>&1; then
  FREE_MEM_GB=$(free -g | awk '/^Mem:/ {print $7}')
  [[ -z "$FREE_MEM_GB" ]] && FREE_MEM_GB=48
else
  FREE_MEM_GB=48
fi

JAVA_MEM=$((FREE_MEM_GB - MEMORY_SUBTRACT))
((JAVA_MEM < 4)) && JAVA_MEM=4

export JAVA_MEM
echo "✔ JAVA_MEM set to ${JAVA_MEM}G"

# -------------------------
# Detect CPU threads
# -------------------------
if command -v nproc >/dev/null 2>&1; then
  TOTAL_CORES=$(nproc)
  OMP_NUM_THREADS=$((TOTAL_CORES - THREADS_SUBTRACT))
  ((OMP_NUM_THREADS < 1)) && OMP_NUM_THREADS=1
else
  OMP_NUM_THREADS=1
fi

export OMP_NUM_THREADS
echo "✔ OMP_NUM_THREADS set to $OMP_NUM_THREADS"

# -------------------------
# Summary
# -------------------------
echo "==== TTM COMPUTE SETTINGS ===="
echo "MODE             = $MODE"
echo "JAVA_MEM         = ${JAVA_MEM}G"
echo "OMP_NUM_THREADS  = $OMP_NUM_THREADS"
echo "=============================="

# -------------------------
# Run TTM computation
# -------------------------
for MODE in $TTM_MODES; do
  echo "=== Running TTM for mode: $MODE ==="

  export TTM_MODE="$MODE"

  Rscript R/03_compute_ttm.R \
    > >(tee "${TTM_LOG}.out") \
    2> >(tee "${TTM_LOG}.err" >&2)

  # -------------------------
  # Conditional bike adjustment
  # -------------------------
  if [[ "$MODE" == "BICYCLE" ]]; then
    echo "✔ Running bicycle TTM adjustment"
    Rscript R/04_adjust_ttm_bike.R \
      >> >(tee -a "${TTM_LOG}.out") \
      2>> >(tee -a "${TTM_LOG}.err" >&2)
  else
    echo "✔ No TTM adjustment needed for mode: $MODE"
  fi
done
