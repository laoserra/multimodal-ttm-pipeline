#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(r5r)
  library(sf)
  library(data.table)
  library(arrow)
  library(yaml)
  library(here)
  library(dplyr)
})

source(here("R", "lib", "logging.R"))
source(here("R", "lib", "validations.R"))

# ---------------------------------------------------------
# AUXILIARY
# ---------------------------------------------------------

load_centroids <- function(cfg, contract) {
  centroids_fp <- cfg$pipeline$routing$pop_weighted_centroids$file
  id_col <- contract$inputs$centroids$id_column

  if (!file.exists(centroids_fp)) {
    stop("Centroids not found: ", centroids_fp)
  }

  centroids <- st_read(centroids_fp, quiet = TRUE)

  validate_centroids(centroids, id_col)

  centroids <- st_transform(centroids, 4326)
  centroids <- dplyr::rename(centroids, id = !!id_col)
  centroids
}

split_batches <- function(centroids, batch_size) {
  split(
    centroids,
    ceiling(seq_len(nrow(centroids)) / batch_size)
  )
}

# ---------------------------------------------------------
# MAIN
# ---------------------------------------------------------

main <- function(cfg, dry_run = FALSE) {
  contract <- yaml::read_yaml(
    here("config", "contracts", "ttm_transit.yaml")
  )

  run_id <- utc_run_id()

  ttm_cfg <- cfg$pipeline$ttm$transit
  router_dir <- cfg$pipeline$routing$router_dir

  validate_router(router_dir, contract$inputs$router)

  centroids <- load_centroids(cfg, contract)

  r5r_network <- build_network(
    data_path = router_dir,
    verbose = FALSE
  )
  on.exit(stop_r5(r5r_network), add = TRUE)

  origin_batches <- split_batches(
    centroids,
    ttm_cfg$batch_size
  )

  out_dir <- ttm_cfg$output$output_dir
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

  routing_params <- ttm_cfg$routing

  routing_params <- lapply(routing_params, function(x) {
    if (is.character(x)) suppressWarnings(as.numeric(x)) else x
  })

  # -----------------------------------------------------
  # LOOP TIMES OF DAY
  # -----------------------------------------------------

  for (tod in names(ttm_cfg$departure_times)) {
    departure_datetime <- as.POSIXct(
      ttm_cfg$departure_times[[tod]],
      format = "%Y-%m-%dT%H:%M:%SZ",
      tz = "UTC"
    )

    message("Processing TOD: ", tod)

    for (i in seq_along(origin_batches)) {
      if (dry_run) {
        message("Dry run: skipping batch ", i)
        next
      }

      base_args <- list(
        r5r_network = r5r_network,
        origins = origin_batches[[i]],
        destinations = centroids,
        mode = c("WALK", "TRANSIT"),
        departure_datetime = departure_datetime
      )

      ttm_args <- c(base_args, routing_params)

      ttm <- tryCatch(
        {
          do.call(travel_time_matrix, ttm_args)
        },
        error = function(e) {
          message("Skipping transit for this batch: ", e$message)
          return(NULL)
        }
      )

      if (is.null(ttm)) next

      validate_ttm(as.data.table(ttm), contract$outputs$ttm)

      ttm$time_of_day <- tod

      out_file <- file.path(
        out_dir,
        sprintf("ttm_transit_%s_batch_%03d.parquet", tod, i)
      )

      write_parquet(
        ttm,
        out_file,
        compression = "zstd",
        compression_level = 9
      )

      rm(ttm)
      gc()
    }
  }

  message("Transit TTM completed.")
}

# ---------------------------------------------------------
# ENTRY POINT
# ---------------------------------------------------------

invisible({
  cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))

  args <- commandArgs(trailingOnly = TRUE)
  dry_flag <- "--dry-run" %in% args

  main(cfg, dry_run = dry_flag)
})
