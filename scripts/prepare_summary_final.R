library(dplyr)
library(stringr)
library(sf)

source("scripts/utils.R")
source("scripts/project.R")

assignedTaxa <-    timedFread(file.path("tabular_data", config$summaryAssignedTaxa))
assignedSummary <- timedFread(file.path("tabular_data", config$summaryAssigned))
assignedSummary$inSummary = 1

# The taxa which have left the checklist since the summary was assigned are left out, with any parents only they had, so that
# assignBNames.js, which looks every name up on iNaturalist afresh, need be run again only when a taxon is added or renamed
orig <- timedFread(file.path("tabular_data", config$summaryOrig))
unassigned <- setdiff(orig$scientificName, assignedSummary$scientificName)
if (length(unassigned) > 0) {
  stop("Run assignBNames.js again, as scripts/prepare_summary.R says, to assign: ", paste(unassigned, collapse = ", "))
}
left <- !(assignedSummary$scientificName %in% orig$scientificName)
if (any(left)) {
  cat("Left out, being no longer on the checklist:", paste(assignedSummary$scientificName[left], collapse = ", "), "\n")
  # The ids given together with all their ancestors
  lineage <- function (ids) {
    repeat {
      parents <- setdiff(assignedTaxa$parentId[assignedTaxa$id %in% ids], c(ids, NA))
      if (length(parents) == 0) return(ids)
      ids <- c(ids, parents)
    }
  }
  gone <- setdiff(lineage(assignedSummary$iNaturalistTaxonId[left]), lineage(assignedSummary$iNaturalistTaxonId[!left]))
  assignedTaxa <- assignedTaxa %>% filter(!(id %in% gone))
  assignedSummary <- assignedSummary[!left, ]
}

assignedSummaryDupes <- assignedSummary %>%
  group_by(iNaturalistTaxonId) %>%
  filter(n() > 1)

if (nrow(assignedSummaryDupes > 0)) {
  cat("Warning, there were ", nrow(assignedSummaryDupes), "duplicate entries found in the summary")
  assignedSummaryDupes$scientificName
  timedWrite(assignedSummaryDupes, file.path("tabular_data", config$summaryAssignedDupes))
  
  toRemove <- assignedSummaryDupes %>%
    filter(link_taxon_id == "")
  
  assignedSummary <- assignedSummary %>%
    anti_join(toRemove %>% select(scientificName, iNaturalistTaxonId), 
              by = c("scientificName", "iNaturalistTaxonId"))
}

merged <- assignedTaxa %>%
  full_join(assignedSummary %>% select(-c("iNaturalistTaxonName")), by = c("id" = "iNaturalistTaxonId"))

merged <- merged %>% select(-c("kingdom", "phylum", "class", "order", "infraorder", "superfamily", "subfamily", "genus", "family",
                               "subphylum", "subclass", "superorder", "link_name", "link_taxon_id", "tribe"))

merged$provenance_status <- ifelse(
  merged$provenance_status %in% c("voucher", "no_voucher"),
  merged$provenance_status,
  "unknown"
)

timedWrite(merged, project$summaryFile)
