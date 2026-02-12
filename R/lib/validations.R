suppressPackageStartupMessages({
  library(sf)
  library(data.table)
})

# ----------------------------
# Input validations
# ----------------------------
validate_centroids <- function(sf_obj, spec) {

  missing <- setdiff(spec$required_columns, names(sf_obj))
  if (length(missing) > 0) {
    stop("Centroids missing columns: ", paste(missing, collapse = ", "))
  }

  if (sf::st_crs(sf_obj)$epsg != spec$crs_epsg) {
    stop("Centroids CRS must be EPSG:", spec$crs_epsg)
  }

  if (spec$unique_id && anyDuplicated(sf_obj$id)) {
    stop("Centroid IDs are not unique")
  }

  if (!spec$allow_na_geometry && any(is.na(sf::st_geometry(sf_obj)))) {
    stop("Centroids contain NA geometries")
  }
}

validate_router <- function(router_path, spec) {
  for (f in spec$required_files) {
    if (!file.exists(file.path(router_path, f))) {
      stop("Missing router file: ", f)
    }
  }
}

# ----------------------------
# Output validations
# ----------------------------
validate_ttm <- function(dt, spec) {

  missing <- setdiff(spec$required_columns, names(dt))
  if (length(missing) > 0) {
    stop("TTM missing columns: ", paste(missing, collapse = ", "))
  }

  if (nrow(dt) < spec$min_rows) {
    stop("TTM output is empty")
  }

  for (col in spec$non_negative_columns) {
    if (any(dt[[col]] < 0, na.rm = TRUE)) {
      stop("Negative values detected in ", col)
    }
  }

  if (max(dt$travel_time_p50, na.rm = TRUE) > spec$max_reasonable_minutes) {
    warning("Unusually large travel times detected")
  }
}
