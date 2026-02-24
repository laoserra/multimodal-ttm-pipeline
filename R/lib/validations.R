suppressPackageStartupMessages({
  library(sf)
  library(data.table)
})

# ----------------------------
# Input validations
# ----------------------------
validate_centroids <- function(sf_obj, spec) {

  # Must be sf if geometry required
  if (!inherits(sf_obj, "sf")) {
    stop("Centroids must be an sf object")
  }

  # Required attribute columns
  missing <- setdiff(spec$required_columns, names(sf_obj))
  if (length(missing) > 0) {
    stop("Centroids missing columns: ",
         paste(missing, collapse = ", "))
  }

  # ----------------------------
  # Geometry validation
  # ----------------------------
  if (!is.null(spec$geometry) && spec$geometry$required) {

    # Geometry exists
    if (is.null(sf::st_geometry(sf_obj))) {
      stop("Centroids have no geometry column")
    }

    # Geometry type
    if (!is.null(spec$geometry$type)) {
      geom_types <- unique(sf::st_geometry_type(sf_obj))
      if (!all(geom_types %in% spec$geometry$type)) {
        stop("Centroids geometry must be type: ",
             spec$geometry$type)
      }
    }

    # CRS check
    if (!is.null(spec$geometry$crs_epsg)) {
      if (sf::st_crs(sf_obj)$epsg != spec$geometry$crs_epsg) {
        stop("Centroids CRS must be EPSG:",
             spec$geometry$crs_epsg)
      }
    }

    # NA geometry
    if (!is.null(spec$geometry$allow_na) &&
        !spec$geometry$allow_na &&
        any(is.na(sf::st_geometry(sf_obj)))) {
      stop("Centroids contain NA geometries")
    }
  }

  # ----------------------------
  # Unique ID
  # ----------------------------
  if (!is.null(spec$unique_id) &&
      spec$unique_id &&
      anyDuplicated(sf_obj$id)) {
    stop("Centroid IDs are not unique")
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
