#!/usr/bin/env Rscript

# ========================================================
# Script: R/lib/generate_summary.R
# ========================================================

library(dplyr)
library(readr)
library(stringr)

args <- commandArgs(trailingOnly = TRUE)
output_file <- args[1]
input_files <- args[-1]

parse_validation <- function(file_path) {
  lines <- readLines(file_path)

  # Extract values using regex
  get_val <- function(key) {
    line <- lines[str_detect(lines, key)]
    str_trim(str_split_fixed(line, ":", 2)[, 2])
  }

  # Determine Mode/TOD from the file path
  path_clean <- normalizePath(file_path)

  if (str_detect(path_clean, "transit")) {
    # Extract 'am' or 'pm'
    tod_found <- str_extract(basename(file_path), "am|pm")
    # Combine into a clean label like "transit_am"
    mode_label <- paste0("transit_", tod_found)
  } else {
    # For active modes, take the directory name (e.g., "walk")
    mode_label <- basename(dirname(file_path))
  }

  tibble(
    mode = mode_label,
    date = get_val("validation_date"),
    total_rows = as.numeric(get_val("total_rows")),
    coverage_pct = as.numeric(get_val("coverage_pct"))
  )
}

# Combine all files and save
all_stats <- lapply(input_files, parse_validation) %>% bind_rows()

write_csv(all_stats, output_file)
cat(sprintf("\nSummary report generated at: %s\n", output_file))
