#!/usr/bin/env Rscript

# ========================================================
# Script: R/04_adjust_ttm_bike.R
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ========================================================
#
# Adjust cycling travel time matrix
#
# Description:
#   - Applies correction factors to bike TTM (e.g. +5 minutes, for mount/dismount)
#   - Adjusts speeds or slope penalties as configured
#   - Writes corrected TTM output
#
# IMPORTANT:
#   Must be executed via:
#
#     bash config/run_03_04_compute_ttm_bike_walk.sh
#
#   This ensures:
#     - Logging is captured
#     - Dependencies are validated
#
# Input:
#   - Bike TTM from previous step
#
# Output:
#   - Adjusted bike TTM
#
# ========================================================

suppressPackageStartupMessages({
  library(yaml)
  library(here)
  library(data.table)
  library(arrow)
})

# -------------------------
# Shared logging
# -------------------------
source(here("R", "lib", "logging.R"))

# -------------------------
# Main
# -------------------------
main <- function(cfg, dry_run = FALSE, output_override = NULL) {
  ttm_cfg <- cfg$pipeline$ttm$bicycle

  run_id <- utc_run_id()

  # ---- Logging ----
  log_main_dir <- cfg$pipeline$log_dir
  log_ttm_dir <- cfg$pipeline$ttm$log_dir
  log_file_base <- cfg$pipeline$ttm$log_file_base

  log_file <- file.path(
    log_main_dir,
    log_ttm_dir,
    paste0(log_file_base, "_bike_adjust.log")
  )

  dir.create(dirname(log_file), recursive = TRUE, showWarnings = FALSE)

  log_append <- make_logger(
    log_dir = dirname(log_file),
    log_file = basename(log_file),
    run_id = run_id
  )

  log_start(log_append, "TTM BIKE ADJUSTMENT", run_id)

  # ---- Config ----
  mount_adjustment <- ttm_cfg$adjustments$mount_adjustment

  ttm_dir <- if (!is.null(output_override)) {
    output_override
  } else {
    here(ttm_cfg$output$output_dir)
  }
  dir.create(ttm_dir, recursive = TRUE, showWarnings = FALSE)

  if (is.null(mount_adjustment)) {
    stop("mount_adjustment not defined in pipeline.ttm.bicycle")
  }

  if (!dir.exists(ttm_dir)) {
    stop("TTM bike directory not found: ", ttm_dir)
  }

  log_append(paste("TTM directory:", ttm_dir))
  log_append(paste("Mount/dismount adjustment (min):", mount_adjustment))

  files <- list.files(
    ttm_dir,
    pattern = "\\.parquet$",
    full.names = TRUE
  )

  if (length(files) == 0) {
    stop("No parquet files found in ", ttm_dir)
  }

  # ---- Adjustment ----
  for (f in files) {
    dt <- as.data.table(read_parquet(f))

    if (!"travel_time_p50" %in% names(dt)) {
      stop("Missing travel_time_p50 in ", f)
    }

    dt[, travel_time_adj := travel_time_p50 + mount_adjustment]

    if (!dry_run) {
      write_parquet(dt, f)
    }
    log_append(paste("Adjusted:", basename(f)))
  }

  log_append(paste("✔ Adjusted", length(files), "files"))

  log_end(log_append, "TTM BIKE ADJUSTMENT", run_id)
}

# -------------------------
# Entry point
# -------------------------
invisible({
  cfg_file <- here("config", "pipeline.yaml")
  cfg <- yaml::read_yaml(cfg_file)

  main(cfg)
})
