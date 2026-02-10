#!/usr/bin/env Rscript

# ========================================================
# 03_compute_ttm_active.R
# --------------------------------------------------------
# Compute travel time matrices for active modes
# (BICYCLE or WALK) using an existing R5 network.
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
})

# -------------------------
# Shared libs
# -------------------------
source(here("R", "lib", "logging.R"))
source(here("R", "lib", "validations.R"))

# -------------------------
# Main
# -------------------------
main <- function(cfg) {

  ttm_cfg   <- cfg$ttm
  paths_cfg <- cfg$pipeline$paths

  mode <- ttm_cfg$mode  # "BICYCLE" or "WALK"

  run_id <- utc_run_id()

  # ---- Logging ----
  log_file <- file.path(
    cfg$pipeline$log_dir,
    cfg$pipeline$routing$log_dir,
    paste0("ttm_", tolower(mode), ".log")
  )

  dir.create(dirname(log_file), recursive = TRUE, showWarnings = FALSE)

  log_append <- make_logger(
    log_dir = dirname(log_file),
    log_file = basename(log_file),
    run_id = run_id
  )

  log_start(log_append, paste("TTM", mode), run_id)

  # ---- Load contracts ----
  contract <- yaml::read_yaml(
    here("config", "contracts", "ttm_bike.yaml")
  )

  # ---- Paths ----
  router_dir    <- here(paths_cfg$router)
  centroids_fp  <- here(paths_cfg$centroids)
  out_dir       <- here(paths_cfg$output_ttm_active[[tolower(mode)]])

  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

  # ---- I/O validation ----
  validate_router(router_dir, contract$inputs$router)

  if (!file.exists(centroids_fp)) {
    stop("Centroids not found: ", centroids_fp, call. = FALSE)
  }

  # ---- Load centroids ----
  centroids <- st_read(centroids_fp, quiet = TRUE) |>
    st_transform(4326)

  validate_centroids(
    centroids,
    contract$inputs$centroids
  )

  # ---- Start R5 (network already built) ----
  log_append("Starting R5")
  r5r_core <- build_network(
    data_path = router_dir,
    verbose = FALSE
  )

  # ---- Batch origins ----
  batch_size <- ttm_cfg$batch_size

  origin_batches <- split(
    centroids,
    ceiling(seq_len(nrow(centroids)) / batch_size)
  )

  log_append(paste("Batches:", length(origin_batches)))

  # ---- Routing parameters ----
  departure_datetime <- as.POSIXct(
    ttm_cfg$departure_datetime,
    format = "%Y-%m-%dT%H:%M:%SZ",
    tz = "UTC"
  )

  params <- ttm_cfg[[tolower(mode)]]

  start_time <- Sys.time()

  # ---- Compute TTM ----
  for (i in seq_along(origin_batches)) {

    batch_start <- Sys.time()
    log_append(paste("Batch", i, "of", length(origin_batches)))

    ttm <- travel_time_matrix(
      r5r_core = r5r_core,
      origins = origin_batches[[i]],
      destinations = centroids,
      mode = mode,
      departure_datetime = departure_datetime,
      max_trip_duration = params$max_trip_duration,
      walk_speed = params$walk_speed,
      bike_speed = params$bike_speed,
      max_lts = params$max_lts,
      max_walk_time = params$max_walk_time
    )

    validate_ttm(
      as.data.table(ttm),
      contract$outputs$ttm
    )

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

  stop_r5()
  log_end(log_append, paste("TTM", mode), run_id)
}

# -------------------------
# Entry point
# -------------------------
invisible({
  cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))
  main(cfg)
})
