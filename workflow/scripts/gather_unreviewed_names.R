library(dplyr)
library(stringr)

source("scripts/utils.R")
source("scripts/project.R")

# Gather the names of the penultimate catalogue which never reached the working list of checklist-catalogue-alignment-workflow,
# mostly those scoring low confidence, e.g. from a single unvouchered record, each described by its records - see
# unlisted_names in scripts/utils.R. The catalogue is a file of big_data, which is not checked in: without it, the names
# gathered before are kept.
# Run from the project's root, by workflow/run_workflow.R

catalogue_file <- file.path("big_data", config$penultimateCatalogue)
if (file.exists(catalogue_file)) {
  checklist <- timedFread(file.path("tabular_data", config$list))
  working <- timedFread(file.path("tabular_data", config$workingListOrig))
  known_ids <- as.character(c(checklist[[project$curation$idColumn]], working[[project$curation$idColumn]]))
  timedWrite(unlisted_names(timedFread(catalogue_file), working, checklist, known_ids), config$unreviewedNames)
} else if (file.exists(config$unreviewedNames)) {
  message("There is no ", catalogue_file, " here, so ", config$unreviewedNames, " is kept as it was")
} else {
  stop("Neither ", catalogue_file, " nor ", config$unreviewedNames, " was found")
}
