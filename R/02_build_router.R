#!/usr/bin/env Rscript

# ========================================================
# 02_build_router.R
# --------------------------------------------------------
# Build R5 routing network (network.dat) from processed
# OSM + GTFS inputs.
# ========================================================

suppressPackageStartupMessages({
  library(r5r)
  library(yaml)
  library(here)
  library(digest)
})

# -------------------------
# Shared logging
# -------------------------
source(here("R", "lib", "logging.R"))

# -------------------------
# Main
# -------------------------
main <- function(cfg) {
  routing_cfg <- cfg$routing

  run_id <- utc_run_id()

  log_dir <- cfg$pipeline$log_dir
  log_file <- file.path(log_dir, "router", "build_router.log")

  dir.create(dirname(log_file), recursive = TRUE, showWarnings = FALSE)

  log_append <- make_logger(
    log_dir = dirname(log_file),
    log_file = basename(log_file),
    run_id = run_id
  )

  log_append("===== START ROUTER BUILD =====")

  router_dir <- here(routing_cfg$router_dir)
  osm_file <- here(routing_cfg$osm$file)

  gtfs_dirs <- list(
    here(routing_cfg$gtfs$bods_dir),
    here(routing_cfg$gtfs$atoc_dir)
  )

  dir.create(router_dir, recursive = TRUE, showWarnings = FALSE)

  # ---- Sanity checks ----
  if (!file.exists(osm_file)) {
    stop("OSM PBF not found: ", osm_file, call. = FALSE)
  }

  for (d in gtfs_dirs) {
    if (!dir.exists(d)) {
      stop("GTFS directory not found: ", d, call. = FALSE)
    }
  }

  log_append(paste("Router directory:", router_dir))
  log_append(paste("OSM input:", osm_file))
  log_append(paste("GTFS dirs:", paste(gtfs_dirs, collapse = ", ")))

  # ---- Prepare router inputs (symlinks) ----
  osm_link <- file.path(router_dir, basename(osm_file))
  if (!file.exists(osm_link)) {
    file.symlink(osm_file, osm_link)
    log_append(paste("Symlinked OSM:", basename(osm_file)))
  }

  for (d in gtfs_dirs) {
    zip_files <- list.files(d, pattern = "\\.zip$", full.names = TRUE)
    for (z in zip_files) {
      link <- file.path(router_dir, basename(z))
      if (!file.exists(link)) {
        file.symlink(z, link)
        log_append(paste("Symlinked GTFS:", basename(z)))
      }
    }
  }

  # ---- Inputs hash ----
  input_files <- sort(c(
    osm_file,
    unlist(lapply(gtfs_dirs, list.files, "\\.zip$", full.names = TRUE))
  ))
  inputs_hash <- digest::digest(file = input_files, algo = "sha1")

  version_file <- file.path(router_dir, "router_version.yaml")
  network_file <- file.path(router_dir, "network.dat")

  # ---- Rebuild guard ----
  rebuild <- TRUE
  if (file.exists(network_file) && file.exists(version_file)) {
    prev <- yaml::read_yaml(version_file)
    if (!is.null(prev$router_version$hash) &&
      prev$router_version$hash == inputs_hash) {
      log_append("Router up-to-date — skipping build")
      rebuild <- FALSE
    }
  }

  # ---- Build if needed ----
  if (rebuild) {
    log_append("Building R5 routing network (build_network)")
    build_network(data_path = router_dir, verbose = TRUE)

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

    log_append("✔ network.dat created")
  }

  log_append("===== END ROUTER BUILD =====")
}

# -------------------------
# Entry point
# -------------------------
invisible({
  cfg_file <- here("config", "pipeline.yaml")
  cfg <- yaml::read_yaml(cfg_file)

  main(cfg)
})
