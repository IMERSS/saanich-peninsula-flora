library(dplyr)
library(stringr)
library(sf)

source("scripts/utils.R")
source("scripts/project.R")
source("scripts/deduplicate_records.R")
source("scripts/gbif_records.R")

# Reduce columns in obs data for visualisation

rawObs <- timedFread(file.path("big_data", config$ultimateCatalogue))

# The columns the site reads, in the fields of Darwin Core, as many as the catalogue has - catalogues from different fusions differ in their other
# columns, e.g. commonName, coordinateUncertaintyInMeters, or the grouping columns leaked into those of before 2026-11
# by get_unique_obs() in checklist-catalogue-alignment-workflow
keep <- c("scientificName", "eventDate", "occurrenceID", "gbifID", "basisOfRecord", "recordedBy", "decimalLatitude",
          "decimalLongitude", "coordinateUncertaintyInMeters", "verbatimElevation", "locality", "individualCount", "institutionCode",
          "datasetName", "collectionCode", "catalogNumber", "recordNumber", "identifiedBy", "dateIdentified", "license", "rightsHolder",
          "typeStatus", "establishmentMeans")

# The name by which its source has each record, whatever name it is given
blank_name <- function (x) is.na(x) | x %in% c("", "NA")
rawObs$verbatimIdentification <- ifelse(blank_name(rawObs$verbatimScientificName), rawObs$originalLinkName, rawObs$verbatimScientificName)
rawObs <- in_darwin_core(rawObs, latest_download(project$gbif$file))

filtered <- rawObs %>% select(any_of(c(keep, "verbatimIdentification", "coordinates_obscured")))

# Obscured records carry only iNaturalist's randomised point - the fusion uses the true coordinates wherever the export
# gave them, and in the 2026-10 export it gave none for these
filtered$decimalLatitude[filtered$coordinates_obscured %in% "TRUE"] <- NA
filtered$decimalLongitude[filtered$coordinates_obscured %in% "TRUE"] <- NA

filtered <- filtered %>% select(-c(coordinates_obscured))

rawAssigned <- timedFread(file.path("tabular_data", config$summaryAssigned))

assigned <- rawAssigned %>% select(c(scientificName, iNaturalistTaxonId))

withId <- merge(filtered, assigned, by = "scientificName")

withId <- withId %>% filter(!is.na(iNaturalistTaxonId) & iNaturalistTaxonId != 0)

timedWrite(withId, project$obsFile)



