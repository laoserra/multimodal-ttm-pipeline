#!/usr/bin/env Rscript

# ========================================================
# Script: R/02_build_router.R
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ========================================================
#
# Build multimodal R5 routing network
#
# Description:
#   - Reads OSM and GTFS inputs as defined in config/pipeline.yaml
#   - Builds the R5 router network
#   - Writes network.dat to the configured data directory
#
# IMPORTANT:
#   This script must be executed via its bash wrapper:
#
#     bash config/run_02_build_router.sh
#
#   The wrapper:
#     - Creates log directories
#     - Captures logs
#
# Do NOT run directly with Rscript unless debugging.
#
# Configuration:
#   - config/pipeline.yaml
#
# Logs:
#   - Written to logs/router/gb_r5/
#
# ========================================================

suppressPackageStartupMessages({
  library(r5r)
  library(yaml)
  library(here)
  library(digest)
})

source(here("R", "lib", "logging.R"))

main <- function(cfg, dry_run = FALSE) {
  routing_cfg <- cfg$pipeline$routing
  run_id <- utc_run_id()

  # ---- Setup Logger ----
  log_dir <- here(cfg$pipeline$log_dir, routing_cfg$log_dir)
  log_file <- paste0(routing_cfg$log_file_base, ".log")
  log_append <- make_logger(log_dir = log_dir, log_file = log_file, run_id = run_id)

  if (dry_run) log_append("!!! DRY RUN MODE ACTIVE !!!", level = "WARN")

  log_start(log_append, "ROUTER BUILD", run_id)

  router_dir <- here(routing_cfg$router_dir)
  osm_file <- here(routing_cfg$osm$file)
  gtfs_dirs <- list(here(routing_cfg$gtfs$bods_dir), here(routing_cfg$gtfs$atoc_dir))

  if (!dry_run) dir.create(router_dir, recursive = TRUE, showWarnings = FALSE)

  # ---- Sanity checks ----
  if (!file.exists(osm_file)) {
    log_append(paste("OSM PBF not found:", osm_file), level = "ERROR")
    stop("Missing OSM")
  }

  log_append(paste("Router Dir:", router_dir))

  # ---- Prepare router inputs (symlinks) ----
  osm_link <- file.path(router_dir, basename(osm_file))
  if (!file.exists(osm_link)) {
    if (!dry_run) file.symlink(osm_file, osm_link)
    log_append(paste("Symlink needed for OSM:", basename(osm_file)))
  }

  for (d in gtfs_dirs) {
    zip_files <- list.files(d, pattern = "\\.zip$", full.names = TRUE)
    for (z in zip_files) {
      link <- file.path(router_dir, basename(z))
      if (!file.exists(link)) {
        if (!dry_run) file.symlink(z, link)
        log_append(paste("Symlink needed for GTFS:", basename(z)))
      }
    }
  }

  # ---- Input hash calculation ----
  input_files <- sort(c(
    osm_file,
    unlist(lapply(gtfs_dirs, list.files, "\\.zip$", full.names = TRUE))
  ))

  file_hashes <- vapply(input_files, digest::digest, character(1), file = TRUE, algo = "sha1")
  inputs_hash <- digest::digest(file_hashes, algo = "sha1")

  version_file <- file.path(router_dir, "router_version.yaml")
  network_file <- file.path(router_dir, "network.dat")

  # ---- Smart Rebuild Logic ----
  rebuild <- TRUE

  if (file.exists(network_file)) {
    if (file.exists(version_file)) {
      prev <- yaml::read_yaml(version_file)
      if (!is.null(prev$router_version$hash) && prev$router_version$hash == inputs_hash) {
        log_append("Existing network.dat found and matches input data. No build required.")
        rebuild = FALSE
      } else {
        log_append("Existing network.dat found but inputs have changed. Build required.")
      }
    } else {
      log_append("Existing network.dat found but version metadata is missing. Build required.")
    }
  } else {
    log_append("No network.dat found. Build required.")
  }

  # ---- Build Logic ----
  if (rebuild) {
    if (dry_run) {
      log_append("Dry run: Skipping actual build_network call and metadata write.")
    } else {
      log_append("Building R5 routing network... this may take several minutes.")
      tryCatch({
          build_network(data_path = router_dir, verbose = FALSE)

          # Write metadata only on success
          yaml::write_yaml(
            list(
              router_version = list(
                created_at = format(Sys.time(), tz = "UTC", "%Y-%m-%dT%H:%M:%SZ"),
                r5r_version = as.character(packageVersion("r5r")),
                hash = inputs_hash
              )
            ),
            version_file
          )
          log_append("✔ network.dat and version metadata successfully created.")
        },
        error = function(e) {
          log_append(paste("CRITICAL ERROR during build_network:", e$message), level = "ERROR")
          stop(e)
        }
      )
    }
  }

  log_end(log_append, "ROUTER BUILD", run_id)
}

# -------------------------
# Entry point
# -------------------------
invisible({
  cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))

  # Check for dry-run flag
  args <- commandArgs(trailingOnly = TRUE)
  dry_flag <- "--dry-run" %in% args

  main(cfg, dry_run = dry_flag)
})
