suppressPackageStartupMessages({
  library(yaml)
  library(here)
})

source(here("R", "05_compute_ttm_transit.R"))

cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))

# Override to small test
cfg$pipeline$ttm$transit$batch_size <- 50

# Limit departure times to only AM
cfg$pipeline$ttm$transit$departure_times <- list(
  am = "2024-03-05T07:00:00Z"
)

main(cfg, dry_run = TRUE)

cat("✔ Transit dry run successful\n")
