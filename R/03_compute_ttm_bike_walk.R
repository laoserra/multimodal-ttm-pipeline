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

# ---- Load contract ----
contract <- yaml::read_yaml(
  here("config", "contracts", "ttm_bike_walk.yaml")
)

# -------------------------
# Main
# -------------------------
main <- function(cfg) {

  ttm_cfg <- cfg$pipeline$ttm
  modes   <- ttm_cfg$modes

  missing_modes <- modes[!tolower(modes) %in% names(ttm_cfg)]
  if (length(missing_modes) > 0)
    stop("Missing config block for mode(s): ", paste(missing_modes, collapse = ", "))

  run_id <- utc_run_id()

  # ---- Paths ----
  router_dir   <- here(cfg$routing$router_dir)
  centroids_fp <- here(cfg$routing$pop_weighted_centroids$file)

  validate_router(router_dir, contract$inputs$router)

  if (!file.exists(centroids_fp)) {
    stop("Centroids not found: ", centroids_fp, call. = FALSE)
  }

  # ---- Load centroids ----
  centroids <- st_read(centroids_fp, quiet = TRUE) |>
    st_transform(4326)

  validate_centroids(centroids, contract$inputs$centroids)

  # ---- Start R5 once ----
  r5r_core <- build_network(
    data_path = router_dir,
    verbose = FALSE
  )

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

  # =====================================================
  # LOOP OVER MODES
  # =====================================================
  for (mode in modes) {

    params <- ttm_cfg[[tolower(mode)]]

    # ---- Logging ----
    log_file <- file.path(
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

  stop_r5()
}

# -------------------------
# Entry point
# -------------------------
invisible({
  cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))
  main(cfg)
})
