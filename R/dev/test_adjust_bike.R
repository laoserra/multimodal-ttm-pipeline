suppressPackageStartupMessages({
  library(yaml)
  library(here)
})

source(here("R", "04_adjust_ttm_bike.R"))

cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))

# Temporary output folder
temp_dir <- here("data", "processed", "ttm_test_output")

main(
  cfg,
  dry_run = FALSE, # Set to TRUE to Run in dry mode
  output_override = temp_dir # set to NULL to run in dry mode
)

cat("✔ Test adjustment completed in temporary folder\n")
#cat("✔ Dry run completed successfully\n")
