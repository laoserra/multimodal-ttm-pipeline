#!/usr/bin/env Rscript

# ========================================================
# Script: R/012_bods_to_gtfs.R
# Project: multimodal-ttm-pipeline
# Author: Luis Serra
# Created: 2026-03-04
# ========================================================
#
# Transform ONE BODS Bus Open Data Service GTFS feed
#
# Description:
#   - Reads a single BODS GTFS .zip file
#   - Applies required cleaning / restructuring
#   - Writes processed GTFS output to the directory defined in config/pipeline.yaml
#   - Creates output and log directories if they do not exist
#
# Usage (run from project root):
#
#   Rscript R/012_bods_to_gtfs.R path/to/bods_file.zip
#
# Example:
#
#   Rscript R/012_bods_to_gtfs.R \
#     data/raw/timetable/busopendata/bod_2024-03-05_21.00.01_gtfs.zip
#
# Configuration:
#   - config/pipeline.yaml
#
# Notes:
#   - This script processes exactly ONE BODS file
#   - Designed for use within the multimodal pipeline
#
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
# ISO 8601 UTC timestamp
# -------------------------
utc_run_id <- function() {
  format(
    as.POSIXct(Sys.time(), tz = "UTC"),
    "%Y-%m-%dT%H-%M-%SZ"
  )
}

# -------------------------
# Logging helper
# -------------------------
make_logger <- function(log_dir, log_file, run_id = NULL) {
  dir.create(log_dir, recursive = TRUE, showWarnings = FALSE)
  log_path <- file.path(log_dir, log_file)

  function(msg) {
    ts <- format(
      as.POSIXct(Sys.time(), tz = "UTC"),
      "%Y-%m-%dT%H:%M:%SZ"
    )

    prefix <- if (!is.null(run_id)) {
      paste0("[", run_id, "] ")
    } else {
      ""
    }

    cat(
      paste0(ts, " - ", prefix, msg, "\n"),
      file = log_path,
      append = TRUE
    )
  }
}

# -------------------------
# Process a single BODS GTFS file
# -------------------------
process_bods_file <- function(
  path_in,
  base_output_dir,
  log_dir,
  log_file,
  validator_path,
  run_id
) {
  log_append <- make_logger(log_dir, log_file, run_id)
  feed_name <- basename(path_in)

  message("── Processing BODS file: ", feed_name)

  result <- tryCatch(
    {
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
        stop(
          paste0("Cannot extract date from filename: ", feed_name),
          call. = FALSE
        )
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
            stop(
              paste0("Failed to move validator file: ", f),
              call. = FALSE
            )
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
    stop(paste0("Input file does not exist: ", input_file), call. = FALSE)
  }

  if (!grepl("\\.zip$", input_file, ignore.case = TRUE)) {
    stop("Input file must be a .zip BODS GTFS file", call. = FALSE)
  }

  # ---- Load config ----
  bods_cfg <- cfg$pipeline$network$gtfs$bods
  base_output_dir <- here(bods_cfg$output_dir)
  log_file <- bods_cfg$log_file # just "bods_processing.log"
  log_dir <- file.path(
    here(cfg$pipeline$log_dir),
    "bods"
  ) # absolute

  # ---- Ensure base directories exist ----
  dir.create(base_output_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(log_dir, recursive = TRUE, showWarnings = FALSE)

  run_id <- utc_run_id()
  log_append <- make_logger(log_dir, log_file, run_id)

  log_append(paste0("==== START BODS RUN ", run_id, " ===="))

  # ---- Load GTFS validator ----
  validator_tool <- cfg$pipeline$tools$gtfs_validator

  validator_jar <- here(validator_tool$tools_file)
  validator_version <- validator_tool$version
  validator_mode <- if (!is.null(validator_tool$mode)) {
    validator_tool$mode
  } else {
    "offline"
  }


  if (!file.exists(validator_jar)) {
    stop(
      "GTFS Validator not found: ", validator_jar, "\n",
      "Expected version: ", validator_version, "\n",
      "Please download the validator jar and place it at the configured location.",
      call. = FALSE
    )
  }

  log_append(
    sprintf(
      "GTFS Validator: v%s (cached, %s mode – newer versions not checked)",
      validator_version,
      validator_mode
    )
  )

  validator_path <- validator_jar

  # ---- Process exactly one file ----
  process_bods_file(
    path_in = here(input_file),
    base_output_dir = base_output_dir,
    log_dir = log_dir,
    log_file = log_file,
    validator_path = validator_path,
    run_id = run_id
  )

  log_append(paste0("==== END BODS RUN ", run_id, " ===="))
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
