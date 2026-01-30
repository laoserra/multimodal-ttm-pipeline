#!/usr/bin/env bash
# ============================================
# normalize_merge_gb_small_areas_centroids.sh
# --------------------------------------------
# Normalizes England & Wales LSOA centroids and
# Scottish Data Zone centroids, then merges them
# into a single GeoPackage.
# ============================================

set -e
set -o pipefail

# -----------------------------
# Paths
# -----------------------------
RAW_DIR="data/raw/uk_dataservice"
INTERIM_DIR="data/interim/uk_dataservice"
PROCESSED_DIR="data/processed/uk_dataservice"
LOG_DIR="logs/uk_dataservice"

mkdir -p "$INTERIM_DIR"
mkdir -p "$PROCESSED_DIR"
mkdir -p "$LOG_DIR"

LOG_FILE="$LOG_DIR/normalize_merge_centroids.log"
echo "==== Starting centroid normalization: $(date) ====" | tee -a "$LOG_FILE"

# -----------------------------
# England & Wales LSOA centroids
# -----------------------------
EW_ZIP="$RAW_DIR/Ew_lsoa_2021_pwc.zip"
EW_SHAPE="ew_lsoa_2021_pwc.shp"
EW_LAYER="${EW_SHAPE%.shp}"
EW_OUTPUT="$INTERIM_DIR/ew_lsoa_2021_centroids_norm.gpkg"

echo "[INFO] Normalizing England & Wales LSOA centroids..." | tee -a "$LOG_FILE"
ogr2ogr \
	-f GPKG -nlt POINT "$EW_OUTPUT" \
	"/vsizip/$EW_ZIP/$EW_SHAPE" \
	-sql "
    SELECT
      lsoa21cd AS zone_code,
      lsoa21nm AS zone_name,
      'LSOA'   AS zone_type,
      SUBSTR(lsoa21cd,1,1) AS country,
      2021     AS year
    FROM $EW_LAYER
  " 2>&1 | tee -a "$LOG_FILE"

# -----------------------------
# Scotland Data Zone centroids
# -----------------------------
SCOT_ZIP="$RAW_DIR/SG_DataZoneCent_2022.zip"
SCOT_SHAPE="SG_DataZone_Cent_2022.shp"
SCOT_LAYER="${SCOT_SHAPE%.shp}"
SCOT_OUTPUT="$INTERIM_DIR/scot_dz_2022_centroids_norm.gpkg"

echo "[INFO] Normalizing Scottish Data Zone centroids..." | tee -a "$LOG_FILE"
ogr2ogr \
	-f GPKG -nlt POINT "$SCOT_OUTPUT" \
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
MERGED_OUTPUT="$PROCESSED_DIR/gb_small_area_centroids_2021_2022.gpkg"

echo "[INFO] Merging centroid layers into single GeoPackage..." | tee -a "$LOG_FILE"
ogrmerge.py \
	-single \
	-o "$MERGED_OUTPUT" \
	-f GPKG \
	"$EW_OUTPUT" \
	"$SCOT_OUTPUT" 2>&1 | tee -a "$LOG_FILE"

echo "[INFO] Done. Merged centroid file: $MERGED_OUTPUT" | tee -a "$LOG_FILE"
echo "==== Finished centroid normalization: $(date) ====" | tee -a "$LOG_FILE"
