library(dplyr)

source("scripts/utils.R")
source("scripts/project.R")
source("scripts/review_key.R")

# Check that the site's present data follow the working list, taxon by taxon: the checklist against the prepared summary, and
# the names excluded, under review and never reviewed against excludedTaxa. They differ once a decision has changed, until the
# scripts which prepare the site's data are run again - see README.md. Changes nothing.
# Run from the project's root: Rscript workflow/scripts/check_site.R

working <- check_working_list(read_text(config$commonWorkingList))
summary <- read_summary(colClasses = "character")
excluded <- read_text(file.path("tabular_data", config$excludedTaxa))

agree <- function (what, now, site) {
  message(what, ": ", length(now), " in the working list, ", length(site), " on the site")
  if (length(setdiff(now, site))) message("  only in the working list: ", paste(setdiff(now, site), collapse = ", "))
  if (length(setdiff(site, now))) message("  only on the site: ", paste(setdiff(site, now), collapse = ", "))
  setequal(now, site)
}
of <- function (list, never = FALSE) working$scientificName[working$goes_to == list & (working$review_status == "never reviewed") == never]
group <- function (name) excluded$scientificName[excluded$group == name]
agreed <- c(agree("Checklist", of("checklist"), summary$scientificName[summary$inSummary == "1"]),
            agree("Excluded", of("excluded"), group("excluded")),
            agree("Under review", of("under review"), group("underReview")),
            agree("Never reviewed", of("under review", TRUE), group("unlisted")))
if (!all(agreed)) {
  stop("The site's data don't follow the working list: prepare them again")
}
