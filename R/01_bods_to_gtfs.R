#!/usr/bin/env Rscript

# R/02_bods_to_gtfs.R

# ========================================================
# Transform ONE BODS Bus Timetable GTFS feed
# ========================================================
#
# Usage (run from project root):
#
#   Rscript R/02_bods_to_gtfs.R path/to/bods_file.zip
#
# Example:
#   Rscript R/02_bods_to_gtfs.R data/raw/timetable/bods/bod_2024-03-05_21.00.01_gtfs.zip
#
# Notes:
#   - Configuration is read from config/pipeline.yaml
#   - Output and log directories are created automatically
#   - This script processes exactly ONE BODS file
#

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
# ISO 8601 UTC timestamp
# -------------------------
utc_run_id <- function() {
  format(as.POSIXct(Sys.time(), tz = "UTC"),
         "%Y-%m-%dT%H-%M-%SZ")
}

# -------------------------
# Logging helper
# -------------------------
make_logger <- function(log_dir) {
  dir.create(log_dir, recursive = TRUE, showWarnings = FALSE)

  log_file <- file.path(log_dir, "bods_processing.log")

  function(msg) {
    cat(
      paste0(
        format(as.POSIXct(Sys.time(), tz = "UTC"), "%Y-%m-%dT%H-%M-%SZ"),
        " - ", msg, "\n"
      ),
      file = log_file,
      append = TRUE
    )
  }
}

# -------------------------
# Process a single BODS GTFS file
# -------------------------
process_bods_file <- function(path_in, base_output_dir, log_dir, validator_path) {
  log_append <- make_logger(log_dir)
  feed_name <- basename(path_in)

  message("── Processing BODS file: ", feed_name)

  result <- tryCatch(
    {
      # ---- Run-scoped directories ----
      run_id <- utc_run_id()

      run_dir <- file.path(base_output_dir, run_id)
      gtfs_dir <- file.path(run_dir, "gtfs")
      validation_dir <- file.path(run_dir, "validation")

      dir.create(gtfs_dir, recursive = TRUE, showWarnings = FALSE)
      dir.create(validation_dir, recursive = TRUE, showWarnings = FALSE)

      # ---- Read & transform GTFS ----
      bus <- gtfstools::read_gtfs(path_in)
      bus <- gtfstools::frequencies_to_stop_times(bus)

      # ---- Extract feed date ----
      feed_date <- str_extract(feed_name, "\\d{4}-\\d{2}-\\d{2}")
      if (is.na(feed_date)) {
        stop("Cannot extract date from filename: ", feed_name)
      }

      feed_date_fmt <- gsub("-", "", feed_date)

      out_gtfs <- file.path(
        gtfs_dir,
        paste0("bods_", feed_date_fmt, ".gtfs.zip")
      )

      # ---- Write GTFS (gtfstools dumps here) -----------
      gtfstools::write_gtfs(bus, path = out_gtfs)

      # ---- Validate GTFS (also dumps into gtfs_dir) ----
      validate_gtfs(
        gtfs = out_gtfs,
        output_path = gtfs_dir,
        validator_path = validator_path,
        html_preview = FALSE,
        overwrite = TRUE
      )

      # ---- Move validator artefacts ----
      validator_files <- c(
        "report.html",
        "report.json",
        "system_errors.json",
        "validation_stderr.txt"
      )

      for (f in validator_files) {
        src <- file.path(gtfs_dir, f)
        if (file.exists(src)) {
          ok <- file.rename(src, file.path(validation_dir, f))
          if (!ok) {
            stop("Failed to move validator file: ", f)
          }
        }
      }

      msg <- paste(
        "SUCCESS:",
        feed_name,
        "→",
        file.path(run_id, "gtfs", basename(out_gtfs))
      )

      message("  ✔ ", msg)
      log_append(msg)

      list(
        success = TRUE,
        run_id = run_id,
        gtfs = out_gtfs,
        validation_dir = validation_dir,
        error = NULL
      )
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

# ---------------------------
# Main pipeline (single file)
# ---------------------------
main <- function(cfg, input_file) {
  if (is.null(input_file)) {
    stop(
      "Usage: Rscript R/02_bods_to_gtfs.R <path_to_bods_zip>",
      call. = FALSE
    )
  }

  if (!file.exists(input_file)) {
    stop("Input file does not exist: ", input_file, call. = FALSE)
  }

  if (!grepl("\\.zip$", input_file, ignore.case = TRUE)) {
    stop("Input file must be a .zip BODS GTFS file", call. = FALSE)
  }

  # ---- Load config ----
  bods_cfg <- cfg$pipeline$network$gtfs$bods
  base_output_dir <- here(bods_cfg$output_dir)
  log_dir <- file.path(here(cfg$pipeline$log_dir), "bods")

  # ---- Ensure base directories exist ----
  dir.create(base_output_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(log_dir, recursive = TRUE, showWarnings = FALSE)

  # ---- Download validator once per run ----
  validator_path <- download_validator(base_output_dir)

  # ---- Process exactly one file ----
  process_bods_file(
    path_in = here(input_file),
    base_output_dir = base_output_dir,
    log_dir = log_dir,
    validator_path = validator_path
  )
}

# -------------------------
# Entry point
# -------------------------
invisible({
  args <- commandArgs(trailingOnly = TRUE)

  cfg_file <- here("config", "pipeline.yaml")
  cfg <- yaml::read_yaml(cfg_file)

  main(cfg, args[[1]])
})
