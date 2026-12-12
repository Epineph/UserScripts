# -----------------------------------------------------------------------------
# RStudio context IPC listener
# Usage (in the RStudio console, not Rscript):
#   source("~/.local/share/rstudio-context-ipc/rstudio-context-listener.R")
#   rstudio_context_ipc$start()
#   rstudio_context_ipc$stop()
# Dependencies: rstudioapi, later; Linux mktemp; XDG_RUNTIME_DIR.
# -----------------------------------------------------------------------------

rstudio_context_ipc <- local({
  session <- NULL
  cancel <- NULL
  active <- FALSE
  pref <- NULL
  interval <- 0.25

  # Select the modern preference if supported; otherwise use the legacy name.
  # A non-boolean result is treated as unknown, not as disabled.
  read_pref <- function(key) {
    rstudioapi::readRStudioPreference(key, "__missing__")
  }

  choose_pref <- function() {
    for (key in c("assistant_indexing_enabled", "copilot_indexing_enabled")) {
      value <- tryCatch(read_pref(key), error = function(e) NULL)
      if (identical(value, TRUE) || identical(value, FALSE)) return(key)
    }
    stop("No supported boolean indexing preference found.")
  }

  # Only the fixed commands below can be executed. Never evaluate file contents.
  handle <- function(request) {
    incoming <- file.path(request, "request")
    claimed <- file.path(request, "claimed")
    if (!file.exists(incoming)) return(invisible(NULL))
    if (!suppressWarnings(file.rename(incoming, claimed))) {
      return(invisible(NULL))
    }

    reply <- tryCatch({
      lines <- readLines(claimed, n = 3L, warn = FALSE)
      if (length(lines) != 2L || !grepl("^[0-9]{1,12}$", lines[2])) {
        stop("Malformed request")
      }
      cmd <- lines[1]
      if (!cmd %in% c("status", "on", "off", "toggle")) {
        stop("Unknown command")
      }
      if (as.numeric(Sys.time()) >= as.numeric(lines[2])) {
        stop("Request expired; no preference changed")
      }
      current <- read_pref(pref)
      if (!identical(current, TRUE) && !identical(current, FALSE)) {
        stop("Indexing preference is not boolean")
      }
      if (cmd != "status") {
        target <- switch(cmd, on = TRUE, off = FALSE, toggle = !current)
        # Recheck the deadline immediately before the preference write.
        if (as.numeric(Sys.time()) >= as.numeric(lines[2])) {
          stop("Request expired; no preference changed")
        }
        rstudioapi::writeRStudioPreference(pref, target)
        current <- read_pref(pref)
        if (!identical(current, target)) stop("Preference read-back mismatch")
      }
      paste("OK", if (current) "ON" else "OFF", pref)
    }, error = function(e) {
      paste("ERR", gsub("[\r\n]", " ", conditionMessage(e)))
    })

    # Publish a complete reply atomically; the controller reads only reply.
    tmp <- file.path(request, "reply.tmp")
    writeLines(reply, tmp, useBytes = TRUE)
    if (!file.rename(tmp, file.path(request, "reply"))) {
      warning("Failed to publish IPC reply")
    }
    invisible(NULL)
  }

  tick <- function() {
    if (!active) return(invisible(NULL))
    on.exit({
      if (active) cancel <<- later::later(tick, delay = interval)
    }, add = TRUE)
    requests <- list.dirs(session, full.names = TRUE, recursive = FALSE)
    requests <- requests[grepl("^req-[A-Za-z0-9]+$", basename(requests))]
    for (request in requests) {
      tryCatch(handle(request), error = function(e) {
        message("RStudio IPC: ", conditionMessage(e))
      })
      # Remove abandoned mailboxes after 5 minutes (no request can be fresh).
      age <- as.numeric(difftime(Sys.time(), file.info(request)$mtime,
                                units = "secs"))
      if (is.finite(age) && age > 300) unlink(request, recursive = TRUE)
    }
    invisible(NULL)
  }

  start <- function() {
    if (active) return(invisible(session))
    if (!requireNamespace("rstudioapi", quietly = TRUE) ||
        !requireNamespace("later", quietly = TRUE)) {
      stop("Install rstudioapi and later first.")
    }
    if (!rstudioapi::isAvailable()) stop("Run inside RStudio Desktop.")
    pref <<- choose_pref()
    runtime <- Sys.getenv("XDG_RUNTIME_DIR")
    if (!nzchar(runtime) || !dir.exists(runtime)) {
      stop("XDG_RUNTIME_DIR is not available.")
    }
    root <- file.path(runtime, "rstudio-context-ipc")
    if (!dir.exists(root)) dir.create(root, mode = "0700")
    info <- file.info(root)
    if (!isTRUE(info$isdir) || !identical(as.integer(info$mode), 448L) ||
        !isTRUE(info$uid == file.info(runtime)$uid) ||
        !identical(Sys.readlink(root), "")) {
      stop("IPC directory must be a private, non-symlink directory (0700).")
    }
    template <- file.path(root, paste0("session-", Sys.getpid(), "-XXXXXXXX"))
    # mktemp uses OS randomness, not R's statistical random-number generator.
    path <- system2("mktemp", c("-d", shQuote(template)), stdout = TRUE)
    if (length(path) != 1L || !dir.exists(path)) stop("mktemp failed.")
    session <<- path
    active <<- TRUE
    cancel <<- later::later(tick, delay = interval)
    if (!file.create(file.path(session, "ready"))) {
      stop_listener()
      stop("Cannot publish listener readiness.")
    }
    message("RStudio IPC listening: PID ", Sys.getpid(), "; key: ", pref)
    invisible(session)
  }

  stop_listener <- function() {
    active <<- FALSE
    if (is.function(cancel)) cancel()
    if (!is.null(session)) unlink(session, recursive = TRUE)
    session <<- NULL
    cancel <<- NULL
    message("RStudio IPC listener stopped.")
    invisible(NULL)
  }

  list(start = start, stop = stop_listener)
})
