#!/usr/bin/env bash
# ==========================================================
# config/wrapper_build_router.sh
# ----------------------------------------------------------
# Pipeline-friendly wrapper to run R5 router build safely
# Computes available RAM and cores, sets JAVA_MEM and OMP_NUM_THREADS
# ==========================================================

set -euo pipefail

# -----------------------------
# Read defaults from pipeline.yaml
# -----------------------------
PIPELINE_YAML="config/pipeline.yaml"
MEMORY_PATH=".pipeline.resources.default_memory_subtract"
THREADS_PATH=".pipeline.resources.default_threads_subtract"

LOG_DIR_KEY='.pipeline.log_dir'
ROUTER_LOG_DIR_KEY='.pipeline.routing.log_dir'
ROUTER_LOG_FILE_KEY='.pipeline.routing.log_file_base'

LOG_DIR=$(yq e "$LOG_DIR_KEY" "$PIPELINE_YAML")
ROUTER_LOG_DIR=$(yq e "$ROUTER_LOG_DIR_KEY" "$PIPELINE_YAML")
ROUTER_LOG_FILE=$(yq e "$ROUTER_LOG_FILE_KEY" "$PIPELINE_YAML")

FULL_LOG_DIR="$LOG_DIR/$ROUTER_LOG_DIR"
mkdir -p "$FULL_LOG_DIR"

BUILD_ROUTER_LOG="$FULL_LOG_DIR/$ROUTER_LOG_FILE"

# Defaults if YAML not set
DEFAULT_MEMORY_SUBTRACT=14 # GB to leave free
DEFAULT_THREADS_SUBTRACT=2 # threads to leave free

# Fallbacks if YAML keys are missing
MEMORY_SUBTRACT=$(yq e "$MEMORY_PATH // $DEFAULT_MEMORY_SUBTRACT" "$PIPELINE_YAML")
echo "Memory to leave free: $MEMORY_SUBTRACT GB"
THREADS_SUBTRACT=$(yq e "${THREADS_PATH} // $DEFAULT_THREADS_SUBTRACT" "$PIPELINE_YAML")
echo "Threads to leave free: $THREADS_SUBTRACT"

# -------------------------
# Detect free memory (GB)
# -------------------------
if command -v free >/dev/null 2>&1; then
	# Get available memory in GB
	FREE_MEM_GB=$(free -g | awk '/^Mem:/ {print $7}') # Linux: free available column
	if [[ -z "$FREE_MEM_GB" ]]; then
		echo "Warning: could not detect free memory, using default 48G"
		FREE_MEM_GB=48
	fi
else
	echo "Warning: free command not found, using default 48G"
	FREE_MEM_GB=48
fi

# Compute memory for Java
JAVA_MEM=$((FREE_MEM_GB - MEMORY_SUBTRACT))
if ((JAVA_MEM < 1)); then
	echo "Warning: available memory too low, using 4G"
	JAVA_MEM=4
fi

export JAVA_MEM # available to R
echo "✔ JAVA_MEM set to ${JAVA_MEM}G"

# -------------------------
# Detect number of CPU threads
# -------------------------
if command -v nproc >/dev/null 2>&1; then
	TOTAL_CORES=$(nproc)
	OMP_NUM_THREADS=$((TOTAL_CORES - THREADS_SUBTRACT))
	if ((OMP_NUM_THREADS < 1)); then
		OMP_NUM_THREADS=1
	fi
else
	echo "Warning: nproc not found, using 1 thread"
	OMP_NUM_THREADS=1
fi

export OMP_NUM_THREADS
echo "✔ OMP_NUM_THREADS set to $OMP_NUM_THREADS"

# -------------------------
# Show summary
# -------------------------
echo "==== R5 Router Build Settings ===="
echo "JAVA_MEM         = ${JAVA_MEM}G"
echo "OMP_NUM_THREADS  = ${OMP_NUM_THREADS}"
echo "================================="

# -------------------------
# Run R script
# -------------------------
Rscript R/02_build_router.R \
	> >(tee "${BUILD_ROUTER_LOG}.out") \
	2> >(tee "${BUILD_ROUTER_LOG}.err" >&2)
