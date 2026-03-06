#!/usr/bin/env Rscript

# ========================================================
# Script: R/lib/validate_pipeline_outputs.R
# ========================================================

suppressPackageStartupMessages({
  library(arrow)
  library(sf)
  library(yaml)
  library(here)
})

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2) {
  stop("Usage: Rscript validate_pipeline_outputs.R <ttm_folder> <centroids_path>")
}

ttm_folder <- args[1]
centroids_path <- args[2]

# 1. Calculate Expected Rows
# We read only the geometry/attributes to get the count (fast)
if (!file.exists(centroids_path)) {
  stop(paste("Centroids file not found at:", centroids_path))
}

centroids <- sf::read_sf(centroids_path, quiet = TRUE)
n_centroids <- nrow(centroids)
expected_total <- as.numeric(n_centroids) * as.numeric(n_centroids)

# 2. Count Actual Rows in Parquet Dataset
if (!dir.exists(ttm_folder)) {
  stop(paste("TTM folder not found:", ttm_folder))
}

ds <- arrow::open_dataset(ttm_folder)
actual_rows <- nrow(ds)

# 3. Calculate Coverage
# Some rows are often missing in R5 if points can't snap to the network.
coverage <- (actual_rows / expected_total) * 100

# 4. Logging & Decision
cat("\n==========================================\n")
cat(sprintf("VALIDATION REPORT: %s\n", basename(ttm_folder)))
cat("------------------------------------------\n")
cat(sprintf("Source Centroids: %d\n", n_centroids))
cat(sprintf("Expected Rows:    %s\n", format(expected_total, scientific = FALSE)))
cat(sprintf("Actual Rows:      %s\n", format(actual_rows, scientific = FALSE)))
cat(sprintf("Network Coverage: %.2f%%\n", coverage))
cat("==========================================\n\n")

# Threshold check: If coverage is < 50%, something went seriously wrong.
if (coverage < 50) {
  stop("CRITICAL FAILURE: Coverage is too low. Check R5 logs for connectivity issues.")
}

# Create sentinel file for Snakemake
writeLines(
  text = c(
    paste("validation_date:", Sys.time()),
    paste("total_rows:", actual_rows),
    paste("coverage_pct:", round(coverage, 2))
  ),
  con = file.path(ttm_folder, "validation_passed.txt")
)
