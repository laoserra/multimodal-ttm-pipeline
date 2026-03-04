#!/usr/bin/env bash

# ==========================================================
# Script: config/prepare_osm.sh
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ==========================================================
#
# Download and prepare OpenStreetMap data for routing.
#
# Description:
#   - Reads OSM configuration from config/pipeline.yaml
#   - Downloads the raw PBF extract if missing
#   - Filters relevant transport features using osmosis
#   - Produces a routing-ready filtered PBF
#
# Data Source:
#   - OpenStreetMap extract (e.g., Geofabrik Great Britain)
#   - Reference: https://docs.conveyal.com/prepare-inputs
#
# Usage (run from project root):
#
#   bash config/prepare_osm.sh
#
# Configuration:
#   - config/pipeline.yaml
#     Keys required under:
#       pipeline.network.osm
#
# Requirements:
#   - yq
#   - wget
#   - osmosis
#
# Output:
#   - Raw PBF:      pipeline.network.osm.input_file
#   - Filtered PBF: pipeline.network.osm.output_file
#
# Notes:
#   - Must be executed from the project root
#   - Safe to re-run (skips existing files)
#   - Stops immediately on error (set -euo pipefail)
#
# ==========================================================

set -euo pipefail

# --------------------------
# Ensure script is run from project root
# --------------------------
if [ ! -f "config/pipeline.yaml" ]; then
  echo "This script must be run from the project root."
  echo "Expected to find: config/pipeline.yaml"
  exit 1
fi

# --------------------------
# YAML file
# --------------------------
YAML_FILE="config/pipeline.yaml"

# --------------------------
# Extract URLs and paths from YAML
# --------------------------
INPUT_PBF_URL=$(yq -r '.pipeline.network.osm.url' "$YAML_FILE")
INPUT_PBF=$(yq -r '.pipeline.network.osm.input_file' "$YAML_FILE")
OUTPUT_PBF=$(yq -r '.pipeline.network.osm.output_file' "$YAML_FILE")

# --------------------------
# Sanity check
# --------------------------
if [[ -z "$INPUT_PBF_URL" || -z "$INPUT_PBF" || -z "$OUTPUT_PBF" ]]; then
  echo "Failed to read OSM configuration from $YAML_FILE"
  echo "Check keys under: pipeline.network.osm"
  exit 1
fi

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
    osmosis \
      --read-pbf "$INPUT_PBF" \
      --tf accept-ways highway=* public_transport=platform railway=platform park_ride=* \
      --tf accept-relations type=restriction \
      --used-node \
      --write-pbf "$OUTPUT_PBF"
	echo "Filtered OSM saved to $OUTPUT_PBF"
else
	echo "Found existing filtered OSM extract: $OUTPUT_PBF"
fi
