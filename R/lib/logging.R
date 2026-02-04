# R/lib/logging.R
# --------------------------------------------------
# Lightweight logging utilities (UTC, append-only)
# --------------------------------------------------

#' Generate ISO-8601 UTC run id
#'
#' @return Character string like "2024-03-05T12-40-00Z"
utc_run_id <- function() {
  format(Sys.time(), tz = "UTC", "%Y-%m-%dT%H-%M-%SZ")
}

#' Create an append-only logger
#'
#' @param log_dir Directory where the log file lives
#' @param log_file Log file name or path
#' @param run_id Optional run identifier (string)
#'
#' @return A function log_append(msg, level = "INFO")
make_logger <- function(log_dir, log_file, run_id = NULL) {
  # Ensure directory exists
  dir.create(log_dir, recursive = TRUE, showWarnings = FALSE)

  # If log_file is already a path, don't double-join
  log_path <- if (dirname(log_file) == ".") {
    file.path(log_dir, log_file)
  } else {
    log_file
  }

  force(run_id)

  function(msg, level = "INFO") {
    ts <- format(Sys.time(), "%Y-%m-%d %H:%M:%S", tz = "UTC")
    prefix <- if (!is.null(run_id)) paste0("[", run_id, "] ") else ""
    line <- paste0(ts, " - ", level, " - ", prefix, msg, "\n")

    cat(line, file = log_path, append = TRUE)
    invisible(NULL)
  }
}

#' Write a START banner
log_start <- function(log_append, name, run_id) {
  log_append(paste0("===== START ", name, " RUN ", run_id, " ====="), level = "START")
}

#' Write an END banner
log_end <- function(log_append, name, run_id) {
  log_append(paste0("===== END ", name, " RUN ", run_id, " ====="), level = "END")
}
