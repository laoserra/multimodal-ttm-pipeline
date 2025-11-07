#!/usr/bin/env bash
# 00_prepare_osm.sh
# Download and prepare Great Britain OSM using osmfilter + osmconvert

# Reference:
# https://docs.conveyal.com/prepare-inputs

set -euo pipefail

# --------------------------
# YAML file
# --------------------------
YAML_FILE="workflow.yaml"

# --------------------------
# Extract URLs and paths from YAML
# --------------------------
INPUT_PBF_URL=$(yq '.workflow.network.osm[0].url' "$YAML_FILE")
INPUT_PBF=$(yq '.workflow.network.osm[0].input' "$YAML_FILE")
OUTPUT_PBF=$(yq '.workflow.network.osm[0].output' "$YAML_FILE")

# --------------------------
# Create folders if they don't exist
# --------------------------
mkdir -p "$(dirname "$INPUT_PBF")"
mkdir -p "$(dirname "$OUTPUT_PBF")"

# --------------------------
# Download OSM PBF if it doesn't exist
# --------------------------
if [ ! -f "$INPUT_PBF" ]; then
	echo "Downloading Great Britain OSM PBF from $INPUT_PBF_URL..."
	wget -O "${INPUT_PBF}.part" "$INPUT_PBF_URL" || {
		echo "Download failed"
		exit 1
	}

	#  move file if part fully written
	mv "${INPUT_PBF}.part" "$INPUT_PBF"
	echo "Download complete: $INPUT_PBF"
else
	echo "PBF already exists: $INPUT_PBF, skipping download."
fi

# --------------------------
# Filter and convert OSM
# --------------------------
if [ ! -f "$OUTPUT_PBF" ]; then
	echo "Filtering OSM data to $OUTPUT_PBF..."
	osmium tags-filter "$INPUT_PBF" \
		w/highway w/public_transport=platform w/railway=platform w/park_ride r/type=restriction \
		-o "$OUTPUT_PBF"
	echo "Filtered OSM saved to $OUTPUT_PBF"
else
	echo "Found existing filtered OSM extract: $OUTPUT_PBF"
fi
