suppressPackageStartupMessages({
  library(sf)
  library(data.table)
})

# ----------------------------
# Input validations
# ----------------------------
validate_centroids <- function(centroids, id_column) {
  # 1. Must be sf
  if (!inherits(centroids, "sf")) {
    stop("Centroids must be an sf object.", call. = FALSE)
  }

  # 2. Must have geometry column
  if (is.null(sf::st_geometry(centroids))) {
    stop("Centroids have no geometry column.", call. = FALSE)
  }

  # 3. Original id column must come from yaml
  if (is.null(id_column)) {
    stop("id_column must be defined in YAML.", call. = FALSE)
  }

  # 4. Original id column must exist
  if (!id_column %in% names(centroids)) {
    stop(sprintf("Column '%s' not found in centroids.", id_column),
      call. = FALSE
    )
  }

  # 5. CRS must exist before transforming
  current_epsg <- sf::st_crs(centroids)$epsg
  if (is.na(current_epsg)) {
    stop("Centroids have undefined CRS (EPSG missing).",
      call. = FALSE
    )
  }

  # 6. No empty dataset
  if (nrow(centroids) == 0) {
    stop("Centroids dataset is empty.", call. = FALSE)
  }

  # 7. ID must be non-NA and unique
  id_values <- centroids[[id_column]]

  if (any(is.na(id_values))) {
    stop("Centroid IDs contain NA values.", call. = FALSE)
  }

  if (anyDuplicated(id_values)) {
    stop("Centroid IDs are not unique.", call. = FALSE)
  }

  invisible(TRUE)
}

# ----------------------------
# Validate Router
# ----------------------------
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
  # 1. Check Required Columns
  missing <- setdiff(spec$required_columns, names(dt))
  if (length(missing) > 0) {
    stop("TTM missing columns: ", paste(missing, collapse = ", "))
  }

  # 2. Check Minimum Rows (Only if defined in YAML)
  if (!is.null(spec$min_rows)) {
    if (nrow(dt) < spec$min_rows) {
      stop("TTM output has fewer than ", spec$min_rows, " rows.")
    }
  }

  # 3. Check Non-Negative Values (Only if defined in YAML)
  if (!is.null(spec$non_negative_columns)) {
    for (col in spec$non_negative_columns) {
      if (col %in% names(dt)) {
        if (any(dt[[col]] < 0, na.rm = TRUE)) {
          stop("Negative values detected in column: ", col)
        }
      }
    }
  }

  # 4. Check Reasonableness (Only if column and spec exist)
  if (!is.null(spec$max_reasonable_minutes) && "travel_time_p50" %in% names(dt)) {
    max_val <- max(dt$travel_time_p50, na.rm = TRUE)
    if (is.finite(max_val) && max_val > spec$max_reasonable_minutes) {
      warning("Unusually large travel times detected: ", max_val, " mins")
    }
  }

  return(TRUE)
}
