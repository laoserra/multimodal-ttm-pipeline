#!/usr/bin/env Rscript

# R/01_atoc_to_gtfs.R


# ========================================================
# Transform ATOC Rail Schedules to GTFS (pipeline-ready)
# ========================================================

# Load packages ------------------------------------------------------------
suppressPackageStartupMessages({
  library(UK2GTFS)
  library(dplyr)
  library(purrr)
  library(sf)
  library(yaml)
  library(here)
})

# -------------------------
# Null-coalescing operator
# -------------------------
`%||%` <- function(a, b) if (!is.null(a)) a else b

# -------------------------
# Helper Functions
# -------------------------

# Load extra stops as sf
read_extra_stops <- function(extra_stops_list) {
  map_dfr(extra_stops_list, function(stop) {
    tibble(
      stop_id = stop$id,
      stop_code = stop$code,
      stop_name = stop$name,
      stop_lon = stop$lon,
      stop_lat = stop$lat
    )
  }) %>%
    st_as_sf(coords = c("stop_lon", "stop_lat"), crs = 4326)
}

# Generate GTFS output filename from input file
make_gtfs_filename <- function(path_in) {
  paste0(tools::file_path_sans_ext(basename(path_in)), ".gtfs")
}

# Process a single ATOC file
process_atoc_file <- function(path_in, locations_sf, shapes = TRUE, n_cores = 1,
                              output_dir, log_dir) {
  message("── Processing ATOC file: ", basename(path_in))

  # Prepare output base name (no .zip)
  out_base <- make_gtfs_filename(path_in)

  # ----- LOG DIRECTORY -----
  if (!dir.exists(log_dir)) dir.create(log_dir, recursive = TRUE)

  log_file <- file.path(log_dir, "atoc_processing.log")

  log_append <- function(msg) {
    cat(paste0(Sys.time(), " - ", msg, "\n"), file = log_file, append = TRUE)
  }

  # ---- Main processing block ----
  result <- tryCatch({

    # Convert to GTFS (catch warnings)
    ttis_gtfs <- withCallingHandlers(
      UK2GTFS::atoc2gtfs(
        path_in   = path_in,
        shapes    = shapes,
        locations = locations_sf,
        ncores    = n_cores
      ),
      warning = function(w) {
        msg <- paste("Warning in", basename(path_in), ":", conditionMessage(w))
        message("  WARNING: ", msg)
        log_append(msg)
        invokeRestart("muffleWarning")
      }
    )

    # Validate and repair GTFS
    UK2GTFS::gtfs_validate_internal(ttis_gtfs)
    ttis_gtfs <- UK2GTFS::gtfs_force_valid(ttis_gtfs)

    # Write GTFS — `.zip` added automatically
    UK2GTFS::gtfs_write(
      ttis_gtfs,
      folder = output_dir,
      name   = out_base
    )

    out_zip <- paste0(out_base, ".zip")
    message("  ✔ Finished: ", file.path(output_dir, out_zip))
    log_append(paste("SUCCESS:", basename(path_in), "→", out_zip))

    list(success = TRUE, file = out_zip, error = NULL)

  }, error = function(e) {

    msg <- paste("ERROR in", basename(path_in), ":", conditionMessage(e))
    message(" ERROR: ", msg)
    log_append(msg)

    list(success = FALSE, file = NULL, error = conditionMessage(e))
  })

  invisible(result)
}

# -------------------------
# Main Pipeline
# -------------------------

main <- function(cfg) {
  # Navigate into workflow YAML
  atoc_cfg <- cfg$pipeline$network$gtfs$atoc

  # --- Validate folder paths ---
  input_dir <- here(atoc_cfg$input_dir)
  output_dir <- here(atoc_cfg$output_dir)
  log_dir <- here(cfg$pipeline$log_dir)

  if (!dir.exists(input_dir)) {
    stop("Input directory does not exist: ", input_dir)
  }

  if (!dir.exists(output_dir)) {
    dir.create(output_dir, recursive = TRUE)
  }

  # Extra stops
  extra_stops_list <- atoc_cfg$extra_stops_file
  extra_stops_sf <- if (!is.null(extra_stops_list)) {
    extra_stops_list <- yaml::read_yaml(here(extra_stops_list))
    read_extra_stops(extra_stops_list)
  } else {
    sf::st_sf(
      tibble(
        stop_id = character(),
        stop_code = character(),
        stop_name = character(),
        stop_lon = double(),
        stop_lat = double()
      )
    )
  }

  # Merge with tiplocs if provided
  tiplocs_file <- atoc_cfg$tiplocs_file
  tiplocs_extra <- if (!is.null(tiplocs_file)) {
    tiplocs <- readRDS(here(tiplocs_file)) # assume pre-loaded RDS of tiplocs
    bind_rows(tiplocs, extra_stops_sf)
  } else {
    extra_stops_sf
  }

  # Determine number of cores (use all but one core if n_cores not set)
  n_cores <- atoc_cfg$n_cores %||% (parallel::detectCores() - 1)

  # --- Find all ATOC zip files in input_dir ---
  atoc_files <- list.files(
    input_dir,
    pattern = "\\.zip$",
    full.names = TRUE
  )

  if (length(atoc_files) == 0) {
    stop("No ATOC .zip files found in input directory: ", input_dir)
  }

  message("Found ", length(atoc_files), " ATOC file(s).")

  # Process all ATOC files (side-effect only)
  walk(
    atoc_files,
    ~ process_atoc_file(
      path_in      = .x,
      locations_sf = tiplocs_extra,
      shapes       = atoc_cfg$shapes %||% TRUE,
      n_cores      = n_cores,
      output_dir   = output_dir,
      log_dir      = log_dir
    )
  )

  message("✅ All ATOC files processed successfully.")
}

# -------------------------
# Run
# -------------------------

# Load config and execute main
invisible({
  cfg_file <- here("config", "pipeline.yaml")
  cfg <- yaml::read_yaml(cfg_file)
  main(cfg)
})
