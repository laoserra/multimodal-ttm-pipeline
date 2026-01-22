#!/usr/bin/env Rscript

# R/02_bods_to_gtfs.R

# ========================================================
# Refactor BODS Bus Timetable Feeds (GTFS)
# ========================================================

suppressPackageStartupMessages({
  library(gtfstools)
  library(sf)
  library(yaml)
  library(here)
  library(furrr)
  library(stringr)
})

# -------------------------
# Null-coalescing operator
# -------------------------
`%||%` <- function(a, b) if (!is.null(a)) a else b

# -------------------------
# Logging helper
# -------------------------
make_logger <- function(log_dir) {
  if (!dir.exists(log_dir)) dir.create(log_dir, recursive = TRUE)
  log_file <- file.path(log_dir, "bods_processing.log")

  function(msg) {
    cat(paste0(Sys.time(), " - ", msg, "\n"),
      file = log_file, append = TRUE
    )
  }
}

# -------------------------
# Process a single BODS GTFS file
# -------------------------
process_bods_file <- function(path_in, output_dir, log_dir, validator_path) {
  log_append <- make_logger(log_dir)
  feed_name <- basename(path_in)
  message("── Processing BODS file: ", feed_name)

  result <- tryCatch(
    {
      # Read GTFS feed
      bus <- gtfstools::read_gtfs(path_in)

      # Transform frequencies to stop_times
      bus <- gtfstools::frequencies_to_stop_times(bus)

      # Determine output folder (by feed date)
      feed_date <- str_extract(feed_name, "\\d{4}-\\d{2}-\\d{2}")
      if (is.na(feed_date)) stop("Cannot extract date from filename: ", feed_name)
      feed_date_fmt <- gsub("-", "", feed_date)

      # Construct full output path (directory already pre-created)
      out_file <- file.path(
        output_dir, feed_date_fmt, paste0("bods_", feed_date_fmt, ".gtfs.zip")
      )

      # Write GTFS feed
      gtfstools::write_gtfs(bus, path = out_file)

      # Validate feed
      validate_gtfs(
        gtfs = out_file,
        output_path = file.path(output_dir, feed_date_fmt),
        validator_path = validator_path,
        html_preview = FALSE,
        overwrite = TRUE
      )

      msg <- paste("SUCCESS:", feed_name, "→", basename(out_file))
      message("  ✔ ", msg)
      log_append(msg)

      list(success = TRUE, file = out_file, error = NULL)
    },
    error = function(e) {
      msg <- paste("ERROR in", feed_name, ":", conditionMessage(e))
      message("  ✖ ", msg)
      log_append(msg)
      list(success = FALSE, file = NULL, error = conditionMessage(e))
    }
  )

  invisible(result)
}

# -------------------------
# Main pipeline
# -------------------------
main <- function(cfg) {
  # Load BODS config
  bods_cfg <- cfg$pipeline$network$gtfs$bods
  input_dir <- here(bods_cfg$input_dir)
  output_dir <- here(bods_cfg$output_dir)
  log_dir <- here(cfg$pipeline$log_dir)
  n_cores <- bods_cfg$n_cores %||% (parallel::detectCores() - 1)

  # Ensure log directory exists
  if (!dir.exists(log_dir)) dir.create(log_dir, recursive = TRUE)

  # Ensure output directory exists before validator download
  if (!dir.exists(output_dir)) dir.create(output_dir, recursive = TRUE)

  # Download validator once
  validator_path <- download_validator(output_dir)

  # Find all BODS GTFS files
  bods_files <- list.files(input_dir, pattern = "\\.zip$", full.names = TRUE)
  if (length(bods_files) == 0) {
    stop("No BODS .zip files found in input directory: ", input_dir)
  }

  message("Found ", length(bods_files), " BODS file(s).")

  # --- Pre-create output directories by feed date ---
  feed_dates <- str_extract(bods_files, "\\d{4}-\\d{2}-\\d{2}")
  if (any(is.na(feed_dates))) {
    stop("Failed to extract feed date from some filenames.")
  }

  feed_dirs <- file.path(output_dir, gsub("-", "", feed_dates))
  for (d in unique(feed_dirs)) {
    if (!dir.exists(d)) dir.create(d, recursive = TRUE)
  }

  # --- Parallel processing ---
  plan(multisession, workers = n_cores)
  results <- future_map(
    bods_files,
    ~ process_bods_file(
      path_in = .x,
      output_dir = output_dir,
      log_dir = log_dir,
      validator_path = validator_path
    ),
    .options = furrr_options(seed = TRUE)
  )
  plan(sequential)

  message("✅ All BODS files processed.")
  invisible(results)
}

# -------------------------
# Run
# -------------------------
invisible({
  cfg_file <- here("config", "pipeline.yaml")
  cfg <- yaml::read_yaml(cfg_file)
  main(cfg)
})
