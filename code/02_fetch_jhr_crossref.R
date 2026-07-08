# 02_fetch_jhr_crossref.R
# Pull all Journal of Human Resources publications from the Crossref API.
# Outputs: data/jhr_publications.rds, data/jhr_publications.xlsx
#
# Before running:
#   1. Edit .env and set CROSSREF_EMAIL=your@email.com
#   2. Rscript 01_install.R   # install packages and snapshot renv.lock

# Activate renv even when R is started with --vanilla (no .Rprofile)
if (file.exists("renv/activate.R")) source("renv/activate.R")

library(dotenv)   # load .env
library(httr2)    # HTTP requests
library(purrr)    # map helpers
library(dplyr)    # bind_rows
library(writexl)  # Excel export (no Java required)

# ── Configuration ──────────────────────────────────────────────────────────────

load_dot_env(".env")
email <- Sys.getenv("CROSSREF_EMAIL")
if (nchar(email) == 0 || email == "your@email.com") {
  stop("Set CROSSREF_EMAIL in .env before running (used for Crossref polite pool).")
}

issn     <- "0022-166X"   # Journal of Human Resources (print ISSN)
page_sz  <- 1000L          # Crossref maximum per request
base_url <- paste0("https://api.crossref.org/journals/", issn, "/works")

# Fields to retrieve (Crossref select syntax)
select_fields <- paste(
  c("DOI", "title", "author", "issued", "volume", "issue", "page", "abstract", "URL"),
  collapse = ","
)

# ── Offset-based pagination ───────────────────────────────────────────────────
# The journals/{issn}/works endpoint does not reliably advance its cursor past
# 2000 results; offset pagination (max 10 000) is the correct approach here.

message("Starting fetch from Crossref...")
all_items <- list()
offset    <- 0L
total     <- Inf   # updated after the first response
page      <- 1L

repeat {
  if (offset >= total) break

  resp <- request(base_url) |>
    req_url_query(
      rows   = page_sz,
      offset = offset,
      select = select_fields,
      mailto = email
    ) |>
    req_retry(max_tries = 3L, backoff = ~ 5) |>
    req_perform() |>
    resp_body_json()

  total <- resp$message[["total-results"]]
  items <- resp$message$items
  if (length(items) == 0L) break

  all_items <- c(all_items, items)
  offset    <- offset + length(items)
  message(sprintf("  Page %d: %d items fetched (running total: %d / %d)",
                  page, length(items), length(all_items), total))

  page <- page + 1L
  Sys.sleep(1)   # polite rate limiting between pages
}

message(sprintf("Fetch complete: %d total records across %d page(s).",
                length(all_items), page - 1L))

# ── Parse items into a flat data frame ────────────────────────────────────────

parse_item <- function(item) {
  # title: Crossref returns an array; take first element
  title <- if (length(item$title) > 0L) item$title[[1L]] else NA_character_

  # year: from issued.date-parts[[1]][1]; drop issued afterwards to keep output clean
  year <- tryCatch({
    dp <- item$issued[["date-parts"]][[1L]]
    if (length(dp) > 0L) as.integer(dp[[1L]]) else NA_integer_
  }, error = function(e) NA_integer_)
  item$issued <- NULL

  # authors: "Family Given; ..." (family may be absent for orgs / single names)
  authors <- if (length(item$author) > 0L) {
    parts <- vapply(item$author, function(a) {
      fam <- if (!is.null(a$family)) trimws(a$family) else ""
      giv <- if (!is.null(a$given))  trimws(a$given)  else ""
      trimws(paste(fam, giv))
    }, character(1L))
    paste(parts[nchar(parts) > 0L], collapse = "; ")
  } else {
    NA_character_
  }

  data.frame(
    doi      = if (!is.null(item$DOI))      item$DOI            else NA_character_,
    title    = title,
    year     = year,
    volume   = if (!is.null(item$volume))   item$volume         else NA_character_,
    issue    = if (!is.null(item$issue))    item$issue          else NA_character_,
    page     = if (!is.null(item$page))     item$page           else NA_character_,
    authors  = authors,
    abstract = if (!is.null(item$abstract)) item$abstract       else NA_character_,
    url      = if (!is.null(item$URL))      item$URL            else NA_character_,
    stringsAsFactors = FALSE
  )
}

publications <- map(all_items, parse_item) |>
  bind_rows() |>
  arrange(year, volume, issue)

message(sprintf("Parsed %d publications.", nrow(publications)))

# ── Save outputs ──────────────────────────────────────────────────────────────

dir.create("data", showWarnings = FALSE)

saveRDS(publications, "data/jhr_publications.rds")
message("Saved: data/jhr_publications.rds")

write_xlsx(publications, "data/jhr_publications.xlsx")
message("Saved: data/jhr_publications.xlsx")

message("Done.")
