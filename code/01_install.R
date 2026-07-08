# 01_install.R
# Install required packages (skips any already present) and snapshot renv.lock.
# Run once before 02_fetch_jhr_crossref.R.
#
# Usage: Rscript 01_install.R

# Activate renv even when R is started with --vanilla (no .Rprofile)
if (file.exists("renv/activate.R")) source("renv/activate.R")

required_pkgs <- c("dotenv", "httr2", "purrr", "dplyr", "writexl","jsonlite")

missing_pkgs <- required_pkgs[
  !vapply(required_pkgs, requireNamespace, logical(1L), quietly = TRUE)
]

if (length(missing_pkgs) == 0L) {
  message("All required packages are already installed.")
} else {
  message(sprintf("Installing missing package(s): %s",
                  paste(missing_pkgs, collapse = ", ")))
  renv::install(missing_pkgs)
}

# Freeze versions into renv.lock
renv::snapshot()

message("Setup complete. Run 02_fetch_jhr_crossref.R to fetch the data.")
