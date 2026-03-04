#!/usr/bin/env Rscript

# ========================================================
# Script: R/03_compute_ttm_bike_walk.R
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ========================================================
#
# Compute travel time matrices (TTM) for:
#   - Walking
#   - Cycling
#
# Description:
#   - Loads existing network.dat
#   - Computes origin-destination travel times
#   - Writes output matrices to configured directory
#
# IMPORTANT:
#   This script must be executed via its bash wrapper:
#
#     bash config/run_03_04_compute_ttm_bike_walk.sh
#
#   The wrapper:
#     - Handles logging
#     - Ensures correct execution environment
#
# Logs:
#   - logs/ttm/
#
# ========================================================

suppressPackageStartupMessages({
  library(r5r)
  library(sf)
  library(data.table)
  library(arrow)
  library(yaml)
  library(here)
  library(dplyr)
})

# -------------------------
# Shared libs
# -------------------------
source(here("R", "lib", "logging.R"))
source(here("R", "lib", "validations.R"))

# ---- Load contract ----
contract <- yaml::read_yaml(
  here("config", "contracts", "ttm_bike_walk.yaml")
)

# -------------------------
# Main
# -------------------------
main <- function(cfg) {
  # ---- Initialize Metadata & Logger ----
  run_id <- utc_run_id()
  ttm_cfg <- cfg$pipeline$ttm

  # Fetch mode from command line
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) == 0) {
    stop("Mode must be provided (e.g. BICYCLE or WALK)")
  }
  mode <- toupper(args[1])

  # Setup log file path
  log_dir <- here(cfg$pipeline$log_dir, ttm_cfg$log_dir)
  log_file <- paste0(ttm_cfg$log_file_base, "_", tolower(mode), ".log")

  log_append <- make_logger(
    log_dir = log_dir,
    log_file = log_file,
    run_id = run_id
  )

  log_start(log_append, paste("TTM", mode), run_id)

  # ---- Paths & Setup ----
  router_dir <- cfg$pipeline$routing$router_dir
  centroids_fp <- cfg$pipeline$routing$pop_weighted_centroids$file
  id_col <- contract$inputs$centroids$id_column

  log_append("Validating router and loading centroids...")
  validate_router(router_dir, contract$inputs$router)

  if (!file.exists(centroids_fp)) {
    stop("Centroids not found: ", centroids_fp, call. = FALSE)
  }

  centroids <- st_read(centroids_fp, quiet = TRUE)
  validate_centroids(centroids, id_col)
  centroids <- st_transform(centroids, 4326)
  centroids <- dplyr::rename(centroids, id = !!id_col)

  # ---- Start R5 once ----
  log_append(paste("Building R5 network for mode:", mode))
  r5r_network <- build_network(
    data_path = router_dir,
    verbose = FALSE
  )
  on.exit(stop_r5(r5r_network), add = TRUE)

  departure_datetime <- as.POSIXct(
    ttm_cfg$departure_datetime,
    format = "%Y-%m-%dT%H:%M:%SZ",
    tz = "UTC"
  )

  origin_batches <- split(
    centroids,
    ceiling(seq_len(nrow(centroids)) / ttm_cfg$batch_size)
  )

  params_routing <- ttm_cfg[[tolower(mode)]]$routing
  params_output <- ttm_cfg[[tolower(mode)]]$output

  params_routing <- lapply(params_routing, function(x) {
    if (is.character(x)) suppressWarnings(as.numeric(x)) else x
  })

  out_dir <- params_output$output_dir
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

  # =====================================================
  # PROCESS MODE
  # =====================================================
  start_time <- Sys.time()

  for (i in seq_along(origin_batches)) {
    batch_start <- Sys.time()

    # Base arguments
    base_args <- list(
      r5r_network = r5r_network,
      origins = origin_batches[[i]],
      destinations = centroids,
      mode = mode,
      departure_datetime = departure_datetime
    )

    ttm_args <- c(base_args, params_routing)

    # Call function with batch error handling
    ttm <- tryCatch({
        do.call(travel_time_matrix, ttm_args)
      },
      error = function(e) {
        log_append(paste("ERROR in batch", i, ":", e$message), level = "ERROR")
        return(NULL)
      }
    )

    if (is.null(ttm)) next

    validate_ttm(as.data.table(ttm), contract$outputs$ttm)

    out_file <- file.path(
      out_dir,
      sprintf("batch_%03d.parquet", i)
    )

    write_parquet(ttm, out_file, compression = "zstd", compression_level = 3)

    # Standardized Batch Logging
    batch_dur <- round(difftime(Sys.time(), batch_start, units = "secs"), 1)
    log_append(paste0(
      "Batch ", sprintf("%03d/%03d", i, length(origin_batches)),
      " | Rows: ", nrow(ttm),
      " | Time: ", batch_dur, "s"
    ))

    rm(ttm)
    gc()
  }

  total_min <- round(difftime(Sys.time(), start_time, units = "mins"), 2)
  log_append(paste(mode, "TTM completed in", total_min, "min"))
  log_end(log_append, paste("TTM", mode), run_id)
}

# -------------------------
# Entry point
# -------------------------
invisible({
  cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))
  main(cfg)
})
