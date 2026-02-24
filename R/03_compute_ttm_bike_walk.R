#!/usr/bin/env Rscript

# ========================================================
# 03_compute_ttm_active.R
# --------------------------------------------------------
# Compute travel time matrices for active modes
# using an existing R5 network.
# ========================================================

# ---- Java memory (set by wrapper) ----
options(
  java.parameters = paste0("-Xmx", Sys.getenv("JAVA_MEM", unset = "2"), "G")
)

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
  ttm_cfg <- cfg$pipeline$ttm

  run_id <- utc_run_id()

  # ---- Paths ----
  router_dir <- here(cfg$pipeline$routing$router_dir)
  centroids_fp <- here(cfg$pipeline$routing$pop_weighted_centroids$file)

  validate_router(router_dir, contract$inputs$router)

  if (!file.exists(centroids_fp)) {
    stop("Centroids not found: ", centroids_fp, call. = FALSE)
  }

  # ---- Load centroids ----
  centroids <- st_read(centroids_fp, quiet = TRUE)

  # CRS
  centroids <- st_transform(centroids, 4326)

  # Ensure id column
  if (!"id" %in% names(centroids)) {
    candidate_id <- c("geo_code", "zone_code", "lsoa_code", "dz_code")
    match_id <- intersect(candidate_id, names(centroids))

    if (length(match_id) == 1) {
      centroids <- dplyr::rename(centroids, id = !!match_id)
    } else {
      stop("Could not infer 'id' column in centroids.")
    }
  }

  validate_centroids(centroids, contract$inputs$centroids)

  # ---- Start R5 once ----
  r5r_core <- build_network(
    data_path = router_dir,
    verbose = FALSE
  )

  on.exit(stop_r5(r5r_core), add = TRUE)

  departure_datetime <- as.POSIXct(
    ttm_cfg$departure_datetime,
    format = "%Y-%m-%dT%H:%M:%SZ",
    tz = "UTC"
  )

  batch_size <- ttm_cfg$batch_size

  origin_batches <- split(
    centroids,
    ceiling(seq_len(nrow(centroids)) / batch_size)
  )

  # ---- Load modes ----
  args <- commandArgs(trailingOnly = TRUE)

  if (length(args) == 0) {
    stop("Mode must be provided (e.g. BICYCLE or WALK)")
  }

  mode <- toupper(args[1])

  if (!tolower(mode) %in% ttm_cfg$modes) {
    stop("Mode not declared in ttm$modes: ", mode)
  }

  params <- ttm_cfg[[tolower(mode)]]

  # =====================================================
  # PROCESS MODE
  # =====================================================

  # ---- Logging ----
  log_file <- here(
    cfg$pipeline$log_dir,
    ttm_cfg$log_dir,
    paste0(ttm_cfg$log_file_base, "_", tolower(mode), ".log")
  )

  dir.create(dirname(log_file), recursive = TRUE, showWarnings = FALSE)

  log_append <- make_logger(
    log_dir  = dirname(log_file),
    log_file = basename(log_file),
    run_id   = run_id
  )

  log_start(log_append, paste("TTM", mode), run_id)

  out_dir <- here(params$output_dir)
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

  start_time <- Sys.time()

  for (i in seq_along(origin_batches)) {
    batch_start <- Sys.time()
    log_append(paste("Batch", i, "of", length(origin_batches)))

    # Base arguments
    base_args <- list(
      r5r_core = r5r_core,
      origins = origin_batches[[i]],
      destinations = centroids,
      mode = mode,
      departure_datetime = departure_datetime
    )

    # Remove non-routing parameters
    non_routing <- c("output_dir", "mount_adjustment")
    routing_params <- params[setdiff(names(params), non_routing)]

    # Combine
    ttm_args <- c(base_args, routing_params)

    # Call function dynamically
    ttm <- do.call(travel_time_matrix, ttm_args)

    validate_ttm(as.data.table(ttm), contract$outputs$ttm)

    out_file <- file.path(
      out_dir,
      sprintf("batch_%03d.parquet", i)
    )

    write_parquet(ttm, out_file)

    log_append(paste(
      "Rows:", nrow(ttm),
      "| Time:",
      round(difftime(Sys.time(), batch_start, units = "secs"), 1),
      "sec"
    ))

    rm(ttm)
    gc()
  }

  log_append(paste(
    "Total runtime:",
    round(difftime(Sys.time(), start_time, units = "mins"), 2),
    "min"
  ))

  log_end(log_append, paste("TTM", mode), run_id)
}

# -------------------------
# Entry point
# -------------------------
invisible({
  cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))
  main(cfg)
})
