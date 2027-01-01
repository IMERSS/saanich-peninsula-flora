library(dplyr)
library(stringr)

source("scripts/utils.R")
source("scripts/project.R")

# Gather the names of the penultimate catalogue which never reached the working list of checklist-catalogue-alignment-workflow,
# mostly those scoring low confidence, e.g. from a single unvouchered record, each described by its records - see
# unlisted_names in scripts/utils.R. The catalogue is a file of big_data, which is not checked in: without it, the names
# gathered before are kept. The records fetched since, by workflow/scripts/sort_fetched_records.R, are gathered with it.
# Run from the project's root, by workflow/run_workflow.R

catalogue_file <- file.path("big_data", config$penultimateCatalogue)
if (file.exists(catalogue_file)) {
  checklist <- timedFread(file.path("tabular_data", config$list))
  working <- timedFread(file.path("tabular_data", config$workingListOrig))
  known_ids <- as.character(c(checklist[[project$curation$idColumn]], working[[project$curation$idColumn]]))
  # Those fetched since of a taxon on the checklist are its own, by whatever name
  on_checklist <- read_summary(colClasses = "character") %>% filter(inSummary %in% "1") %>% pull(id)
  catalogue <- with_fetched_records(timedFread(catalogue_file))
  if ("fetched" %in% names(catalogue)) catalogue <- catalogue %>% filter(is.na(fetched) | !(iNaturalistTaxonId %in% on_checklist))
  timedWrite(unlisted_names(catalogue, working, checklist, known_ids), config$unreviewedNames)
} else if (file.exists(config$unreviewedNames)) {
  message("There is no ", catalogue_file, " here, so ", config$unreviewedNames, " is kept as it was")
} else {
  stop("Neither ", catalogue_file, " nor ", config$unreviewedNames, " was found")
}
