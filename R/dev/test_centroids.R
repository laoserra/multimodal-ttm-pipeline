suppressPackageStartupMessages({
  library(yaml)
  library(here)
  library(sf)
})

source(here("R", "lib", "validations.R"))

# ---- Load contract ----
contract <- yaml::read_yaml(
  here("config", "contracts", "ttm_bike_walk.yaml")
)

cfg <- yaml::read_yaml(here("config", "pipeline.yaml"))

load_centroids <- function(cfg) {

  router_dir <- cfg$pipeline$routing$router_dir
  centroids_fp <- cfg$pipeline$routing$pop_weighted_centroids$file
  id_col <- contract$inputs$centroids$id_column

  if (!file.exists(centroids_fp)) {
    stop("Centroids not found: ", centroids_fp, call. = FALSE)
  }

  # ---- Load centroids ----
  centroids <- st_read(centroids_fp, quiet = TRUE)

  validate_centroids(centroids, id_col)

  # Transform to 4326 CRS
  centroids <- st_transform(centroids, 4326)

  # Rename id column
  centroids <- dplyr::rename(centroids, id = !!id_col)

  return(centroids)
}


# ---- Run test ----
centroids <- load_centroids(cfg)

print(head(centroids))
cat("✔ Centroids loaded and validated successfully\n")
