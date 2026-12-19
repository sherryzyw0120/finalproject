# Helpers shared by the BST260 analyses.
number_or_na <- function(x) {
  y <- suppressWarnings(as.numeric(gsub(",", "", as.character(x))))
  if (length(y) == 0L) NA_real_ else y[1]
}

field <- function(record, key) {
  if (!is.list(record) || is.null(record[[key]]) || length(record[[key]]) == 0L)
    return(NA_character_)
  as.character(record[[key]][1])
}

extract_outbreaks <- function(records) {
  keys <- c("year", "state", "primary_mode", "illnesses", "hospitalizations",
            "etiology", "setting")
  out <- as.data.frame(lapply(keys, function(k) {
    vapply(records, field, character(1), key = k)
  }), stringsAsFactors = FALSE)
  names(out) <- keys
  for (k in c("year", "illnesses", "hospitalizations"))
    out[[k]] <- suppressWarnings(as.numeric(gsub(",", "", out[[k]])))
  out
}

summarize_mode <- function(d) {
  groups <- split(d, d$mode)
  do.call(rbind, lapply(names(groups), function(k) {
    z <- groups[[k]]
    data.frame(mode = k, outbreaks = nrow(z), illnesses = sum(z$illnesses),
               hospitalizations = sum(z$hospitalizations),
               hospitalization_pct = 100 * sum(z$hospitalizations) / sum(z$illnesses))
  }))
}
