#!/usr/bin/env bash
# ============================================
# normalize_merge_gb_small_areas.sh
# --------------------------------------------
# Normalizes England & Wales LSOAs and Scottish Data Zones,
# merges them into a single GeoPackage.
# Logs progress.
# ============================================

set -e  # Exit on first error
set -o pipefail

# -----------------------------
# Paths (adjust as needed)
# -----------------------------
RAW_DIR="data/raw/uk_dataservice"
PROCESSED_DIR="data/processed/uk_dataservice"
LOG_DIR="logs"

mkdir -p "$PROCESSED_DIR"
mkdir -p "$LOG_DIR"

LOG_FILE="$LOG_DIR/normalize_merge.log"
echo "==== Starting normalization: $(date) ====" | tee -a "$LOG_FILE"

# -----------------------------
# England & Wales LSOAs
# -----------------------------
# Paths
EW_ZIP="$RAW_DIR/Ew_lsoa_2021_bgc.zip"
EW_SHAPE="ew_lsoa_2021_bgc.shp"        # <-- variable for shapefile name
EW_LAYER="${EW_SHAPE%.shp}"            # remove .shp to get layer name
EW_OUTPUT="$PROCESSED_DIR/ew_lsoa_norm.gpkg"

echo "[INFO] Normalizing England & Wales LSOAs..." | tee -a "$LOG_FILE"
ogr2ogr \
  -f GPKG -nlt MULTIPOLYGON "$EW_OUTPUT" \
  "/vsizip/$EW_ZIP/$EW_SHAPE" \
  -sql "
    SELECT
      lsoa21cd AS zone_code,
      lsoa21nm   AS zone_name,
      'LSOA'   AS zone_type,
      SUBSTR(lsoa21cd,1,1) AS country,
      2021     AS year
    FROM $EW_LAYER
  " 2>&1 | tee -a "$LOG_FILE"

# -----------------------------
# Scotland Data Zones
# -----------------------------
# Paths
SCOT_ZIP="$RAW_DIR/Scotland_dz_2022_mhw.zip"
SCOT_SHAPE="scotland_dz_2022_mhw.shp"   # <-- variable for shapefile name
SCOT_LAYER="${SCOT_SHAPE%.shp}"         # remove .shp to get layer name
SCOT_OUTPUT="$PROCESSED_DIR/scot_dz_norm.gpkg"

echo "[INFO] Normalizing Scottish Data Zones..." | tee -a "$LOG_FILE"
ogr2ogr \
  -f GPKG -nlt MULTIPOLYGON "$SCOT_OUTPUT" \
  "/vsizip/$SCOT_ZIP/$SCOT_SHAPE" \
  -sql "
    SELECT
      dzcode  AS zone_code,
      dzname  AS zone_name,
      'DZ'    AS zone_type,
      'S'     AS country,
      2022    AS year
    FROM $SCOT_LAYER
  " 2>&1 | tee -a "$LOG_FILE"

# -----------------------------
# Merge into single GeoPackage
# -----------------------------
MERGED_OUTPUT="$PROCESSED_DIR/gb_small_area_zones_2021_2022.gpkg"

echo "[INFO] Merging normalized layers into single GeoPackage..." | tee -a "$LOG_FILE"
ogrmerge.py \
  -single \
  -o "$MERGED_OUTPUT" \
  -f GPKG \
  "$EW_OUTPUT" \
  "$SCOT_OUTPUT" 2>&1 | tee -a "$LOG_FILE"

echo "[INFO] Done. Merged file: $MERGED_OUTPUT" | tee -a "$LOG_FILE"
echo "==== Finished normalization: $(date) ====" | tee -a "$LOG_FILE"
