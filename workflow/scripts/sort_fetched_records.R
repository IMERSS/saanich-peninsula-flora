library(dplyr)
library(stringr)

# Run from this script's directory, as is the script it runs before, by workflow/run_workflow.R
setwd("../..")
source("scripts/utils.R")
source("scripts/project.R")
source("scripts/deduplicate_records.R")
source("scripts/gbif_records.R")
source("scripts/sort_fetched.R")
source("scripts/inaturalist_taxonomy.R")

# Compare the records which scripts/fetch_inaturalist.R and scripts/fetch_gbif.R last fetched with those which the site and the penultimate
# catalogue have, and keep those which are new, or have been identified anew since, for the site:
#   - one with the same identification adds nothing, and is dropped
#   - one whose identification has changed is updated: it goes to the taxon it is now identified as, with its former identification kept in
#     previousIdentifications. A specimen which the reviewers have named otherwise than its source keeps the name they gave it
#   - a new one is added. An observation of a taxon on the checklist is only added once it is of research grade, as in the ultimate catalogue
#   - a name which the site doesn't have goes under review, with its records, by workflow/scripts/gather_unreviewed_names.R, which runs after
# The rules are those of the general framework: see scripts/deduplicate_records.R, scripts/sort_fetched.R and notes/curatorial-rules.md.
#
# Input:  the latest downloads in big_data, named by project$inaturalist and project$gbif in scripts/project.R
# Output: fetchedRecords in bioreportr-prep.yaml, in the columns of the penultimate catalogue, with the terms of Darwin Core for those which have
#         one - see in_darwin_core in scripts/gbif_records.R - and, of each record, iNaturalistTaxonId and scientificName, the site's taxon, former and formerTaxonId, what it was identified as before, if it was, and fetched, the date of the
#         download. It is only ever added to, since it is all that write_one_DwC_file_per_source.R has of them
#         fetched_records_sorted.csv and identification_changes.csv - see scripts/sort_fetched.R
# Without either download it keeps what it wrote before. Run by workflow/run_workflow.R, before write_one_DwC_file_per_source.R

sorted_folder <- "workflow/records/digitized"
date_of <- function (file) str_replace_all(str_extract(file, "\\d{4}_\\d{2}_\\d{2}"), "_", "-")
read_records <- function (file) {
  # By readr, since fread keeps the doubled quotes within a field, which would be doubled again on every pass
  x <- timedReadText(file, trim_ws = FALSE)
  x[] <- lapply(x, function (v) ifelse(v == "NA", "", v))
  x
}
inat_file <- latest_download(project$inaturalist$file, "-assigned")
gbif_file <- latest_download(project$gbif$file)
penultimate_file <- file.path("big_data", config$penultimateCatalogue)
if (length(inat_file) == 0 || length(gbif_file) == 0 || !file.exists(penultimate_file)) {
  message("The downloads are not all here, so ", config$fetchedRecords, " is kept as it was")
  quit(status = 0)
}

# ── What the project has ───────────────────────────────────

# A record is known by its number on iNaturalist, or that of GBIF, or else by its occurrenceID
is_observation <- function (x) str_detect(x$occurrenceID, "inaturalist")
key_of <- function (x) case_when(is_observation(x) ~ paste0("iNaturalist:", str_extract(x$occurrenceID, "\\d+$")), x$gbifID != "" ~ paste0("GBIF:", x$gbifID), TRUE ~ x$occurrenceID)

site <- in_darwin_core(read_records(project$obsFile)) %>% mutate(key = key_of(.))
if (!"previousIdentifications" %in% names(site)) site$previousIdentifications <- ""
site_was <- site  # with what these same downloads gave it, if they have been sorted before, so that sorting them again gives the same
earlier <- if (file.exists(config$fetchedRecords)) in_darwin_core(read_records(config$fetchedRecords)) %>% mutate(key = key_of(.))
# Those of these same downloads are compared again as if they weren't there, so that the step may be run again
if (!is.null(earlier)) {
  these <- earlier %>% filter(fetched == date_of(ifelse(is_observation(.), inat_file, gbif_file)))
  earlier <- earlier %>% filter(!(key %in% these$key))
  site <- site %>% filter(!(key %in% these$key[these$former == ""]))
  changed <- these %>% filter(former != "")
  site <- bind_rows(site %>% filter(!(key %in% changed$key)), # One which wasn't on the site before is as the penultimate catalogue has it
    changed %>% filter(formerTaxonId != "") %>% mutate(verbatimIdentification = former, iNaturalistTaxonId = formerTaxonId, scientificName = "",
    previousIdentifications = str_remove(str_sub(previousIdentifications, 1, -str_length(former) - 1), " \\| $")))
}
# Those of the penultimate catalogue which the site doesn't show, e.g. an observation awaiting a second identification, are known to the project too
penultimate <- in_darwin_core(read_records(penultimate_file))
apart <- penultimate %>% filter(gbifID != "", infraspecificEpithet != "")
below_species <- function (key) coalesce(apart$infraspecificEpithet[match(key, paste0("GBIF:", apart$gbifID))], "")
site$infraspecificEpithet <- below_species(site$key)
site_was$infraspecificEpithet <- below_species(site_was$key)
# What the source of each called it when the catalogue was made, by which its identification is compared: not what the reviewers have named it since
source_name <- with(penultimate, ifelse(verbatimScientificName != "", verbatimScientificName, ifelse(is_observation(penultimate), originalLinkName, "")))
source_name <- source_name[match(site$key, key_of(penultimate))]
# One which that catalogue lacks, e.g. fetched since, has it from the site. Where that catalogue has none, the site's is GBIF's
site$sourceName <- coalesce(source_name, site$verbatimIdentification)
penultimate <- penultimate %>%
  mutate(key = key_of(.), sourceName = ifelse(verbatimScientificName != "" | is_observation(.), "known", ""), verbatimIdentification = ifelse(verbatimScientificName != "", verbatimScientificName, originalLinkName)) %>%
  filter(!(key %in% site$key))
held <- bind_rows(site %>% mutate(shown = TRUE), if (!is.null(earlier)) earlier %>% filter(!(key %in% site$key)) %>% mutate(shown = FALSE),
                  penultimate %>% mutate(shown = FALSE)) %>%
  mutate(across(where(is.character), ~ coalesce(.x, ""))) %>%
  distinct(key, .keep_all = TRUE)
# The name of each, with its subspecies or variety where its source has that apart
name_of <- function (x) {
  said <- if (is.null(x$sourceName)) x$verbatimIdentification else ifelse(x$sourceName %in% c("", "known"), x$verbatimIdentification, x$sourceName)
  reported <- ifelse(said == "", x$scientificName, said)
  name <- without_author(unique(reported))[match(reported, unique(reported))]
  below <- coalesce(x$infraspecificEpithet, "")
  ifelse(below != "" & str_count(name, " ") == 1, paste(name, below), name)
}
held$name <- name_of(held)

# ── The site's taxon of each name ──────────────────────────

rank_of_name <- function (name) case_when(str_detect(name, " s(ub)?sp\\. ") ~ "subspecies", str_detect(name, " var\\. ") ~ "variety", str_detect(name, "× ") ~ "hybrid",
                                          str_count(name, " ") == 2 ~ "subspecies", TRUE ~ "species")
summary <- read_summary(colClasses = "character")
if (!"checklist_status" %in% names(summary)) summary$checklist_status <- ""  # as an update which was interrupted leaves it
taxa <- bind_rows(site %>% filter(iNaturalistTaxonId != "", scientificName != "") %>% transmute(id = iNaturalistTaxonId, name = scientificName) %>% count(id, pick(name), sort = TRUE),
                  summary %>% filter(inSummary %in% "1" | checklist_status %in% c("excluded", "underReview")) %>% transmute(id, name = scientificName)) %>%
  filter(id != "") %>% distinct(id, .keep_all = TRUE)
# The taxon to which the site gives the records of a name already, which has every decision of the reviewers in it, then that of the name's own
# iNaturalist id, or of a synonym of it, or for an infrataxon of which the site has none, its species
given <- site_was %>% filter(verbatimIdentification != "", iNaturalistTaxonId != "") %>% mutate(name = name_of(.)) %>% transmute(name, id = iNaturalistTaxonId) %>% count(pick(name), id, sort = TRUE) %>% distinct(name, .keep_all = TRUE)
taxa$plant <- same_plant(without_author(taxa$name), rank_of_name)
site_taxon <- function (name, taxon_id) {
  asked <- distinct(data.frame(name, taxon_id))
  plant <- same_plant(asked$name, rank_of_name)
  species <- ifelse(str_count(asked$name, " ") >= 2, species_of(asked$name), NA)
  id <- coalesce(given$id[match(asked$name, given$name)], ifelse(asked$taxon_id %in% taxa$id, asked$taxon_id, NA), taxa$id[match(plant, taxa$plant)],
                 given$id[match(species, given$name)], taxa$id[match(species, taxa$name)], "")
  id[!str_detect(asked$name, " ")] <- ""  # a group above species is no taxon of the lists
  id[match(paste(name, taxon_id), paste(asked$name, asked$taxon_id))]
}
fetched_columns <- c(setdiff(names(penultimate), c("key", "sourceName", "verbatimIdentification")), "scientificName", "iNaturalistTaxonId", "verbatimIdentification", "previousIdentifications", "former", "formerTaxonId", "fetched")
listed <- summary$id[summary$inSummary %in% "1"]

# A record of the project's which has been identified anew: as it was, but for its identification
identified_anew <- function (was, now_name, now_id, now_rank, identified_by, date_identified, as_of) {
  if (nrow(was) == 0) return(was)
  was %>% mutate(former = ifelse(verbatimIdentification == "", scientificName, verbatimIdentification), formerTaxonId = iNaturalistTaxonId,
                 previousIdentifications = add_name(previousIdentifications, former), verbatimIdentification = now_name, verbatimScientificName = ifelse(is_observation(.), "", now_name), originalLinkName = now_name, linkName = now_name,
                 taxonRank = now_rank, linkTaxonID = now_id, identifiedBy = ifelse(identified_by == "", identifiedBy, identified_by),
                 dateIdentified = ifelse(date_identified == "", dateIdentified, date_identified), fetched = as_of)
}

# ── iNaturalist ────────────────────────────────────────────

inat <- read_records(inat_file) %>% filter(scientific_name != "") %>% mutate(currentName = scientific_name, eventDate = ifelse(time_observed_at == "", observed_on, time_observed_at),
                                                                             recordedBy = ifelse(user_name == "", user_login, user_name))
own <- held %>% filter(is_observation(.)) %>% mutate(id = str_remove(key, ".*:"), currentName = name)
at <- match(inat$id, own$id)
inat$plant <- same_plant(inat$currentName, rank_of_name)
inat$taxon <- site_taxon(inat$scientific_name, inat$taxon_id)
own$plant <- same_plant(own$currentName, rank_of_name)
# The site has an observation under the name of its own taxon where it lacks that of iNaturalist: one which now goes to the same taxon hasn't changed
same_taxon <- !is.na(at) & own$verbatimIdentification[at] == "" & own$iNaturalistTaxonId[at] == inat$taxon
own$plant[at[same_taxon]] <- inat$plant[same_taxon]
sorted <- sort_inaturalist(inat, own, date_of(inat_file))
# Those on the site, or awaiting a second identification until now, are shown. A new one is left until it is of research grade, unless its taxon is
# kept off the checklist, whose observations are held of every grade but casual, as the penultimate catalogue holds them
grade <- inat$quality_grade
ready <- grade == "research" | (grade == "needs_id" & !(inat$taxon %in% listed) & !(inat$taxon == "" & !str_detect(inat$currentName, " ")))
status <- sorted$status
# One which had research grade already when the catalogue was made, and was left out of it, stays out
left_out <- !own$shown[at] & own$quality_grade[at] == "research"
now_ready <- status == "already represented" & !own$shown[at] & !left_out & grade == "research" & inat$taxon %in% listed
status[now_ready] <- "now of research grade"
status[status == "new" & !ready] <- "new, not yet of research grade"
status[status == "changed: to review" & !own$shown[at] & (left_out | !ready)] <- "changed, but not on the site"
anew <- which(status == "changed: to review")
changes <- sorted$changes %>% filter(record %in% inat$id[anew])
from_inat <- bind_rows(
  identified_anew(own[at[anew], ], inat$scientific_name[anew], inat$taxon_id[anew], inat$taxon_rank[anew], "", "", date_of(inat_file)) %>%
    mutate(iNaturalistTaxonId = inat$taxon[anew], quality_grade = inat$quality_grade[anew]),
  inat[status %in% c("new", "now of research grade"), ] %>%
    transmute(eventDate, quality_grade, coordinates_obscured = toupper(coordinates_obscured), image_url, coordinateUncertaintyInMeters = positional_accuracy, originalLinkName = scientific_name,
              commonName = common_name, captive = toupper(captive), linkTaxonID = taxon_id, taxonRank = taxon_rank, phylum = "Tracheophyta", decimalLatitude = latitude, decimalLongitude = longitude,
              recordedBy, occurrenceID = paste0("https://www.inaturalist.org/observations/", id), gbifID = "", kingdom = "Plantae", class, order, family,
              institutionCode = "iNaturalist", linkName = scientific_name, iNaturalistTaxonId = taxon, verbatimIdentification = scientific_name, previousIdentifications = "", former = "", formerTaxonId = "",
              fetched = date_of(inat_file)))
# Of those kept off the checklist, every one was asked for again: any which didn't come has been deleted, or is no longer of a vascular plant
asked_again <- own$key[own$shown & !(own$iNaturalistTaxonId %in% listed)]
gone <- sum(!str_remove(asked_again, ".*:") %in% inat$id)
counts <- data.frame(route = "iNaturalist", dataset = "iNaturalist", status = c(status, rep("no longer there", gone)))

# ── GBIF ───────────────────────────────────────────────────

raw <- read_records(gbif_file)
gbif <- read_gbif_records(gbif_file, "scripts/gbif_sources.csv", project$gbif$elsewhere)
stopifnot(nrow(raw) == nrow(gbif))
others <- held %>% filter(!is_observation(.))
# One which the project has by its number on GBIF, or its occurrenceID, is the same record
gbif_key <- paste0("GBIF:", raw$gbifID)
by_id <- others$key[match(raw$occurrenceID, ifelse(others$occurrenceID == "", NA, others$occurrenceID))]
gbif_key <- ifelse(gbif_key %in% others$key, gbif_key, coalesce(by_id, gbif_key))
specimens <- catalogue_specimens(others)
rest <- others[-specimens$at, ] %>% mutate(at = setdiff(seq_len(nrow(others)), specimens$at), source = "GBIF", datasetName = "", eventDate = str_sub(eventDate, 1, 10))
fields <- c("source", "datasetName", "institutionCode", "catalogNumber", "recordNumber", "basisOfRecord", "eventDate", "recordedBy", "locality", "decimalLatitude",
            "decimalLongitude", "identifiedBy", "verbatimIdentification")
ours <- bind_rows(specimens[c(fields, "at", "iNaturalistTaxonId")], rest[c(fields, "at", "iNaturalistTaxonId")])
records <- bind_rows(ours %>% mutate(occurrenceID = others$key[at], currentName = others$name[at], taxon = iNaturalistTaxonId) %>% select(all_of(fields), occurrenceID, currentName, taxon),
                     gbif %>% transmute(across(all_of(setdiff(fields, "source"))), source = "GBIF now", occurrenceID = gbif_key, currentName = scientificName))
places <- nrow(ours) + seq_len(nrow(gbif))
gbif$currentName <- gbif$scientificName
gbif$taxon <- site_taxon(gbif$currentName, "")
# A synonym which iNaturalist doesn't have is of the taxon which GBIF accepts it as
accepted <- without_author(raw$acceptedScientificName)
gbif$taxon <- ifelse(gbif$taxon == "" & str_detect(gbif$currentName, " ") & accepted != "", site_taxon(accepted, ""), gbif$taxon)
records$taxon[places] <- gbif$taxon
records$plant <- same_plant(records$currentName, rank_of_name)
records$known <- records$taxon != ""
# The reviewers have named a specimen otherwise than its source where the site has it under another taxon than its other records of that name
records$settled <- FALSE
records$settled[seq_len(nrow(ours))] <- others$shown[ours$at] & others$iNaturalistTaxonId[ours$at] != "" & others$verbatimIdentification[ours$at] != "" &
  others$iNaturalistTaxonId[ours$at] != site_taxon(others$name[ours$at], "")
found <- deduplicate(records, timedReadText(config$sourcePrecedence), timedReadText(config$duplicateDecisions))
sorted <- sort_gbif(gbif, places, records, found, date_of(gbif_file))

# One of a record which was left out of the catalogue stays out, whatever it is named now
kept_off <- function (row) !others$shown[ours$at[ifelse(row <= nrow(ours), row, NA)]] %in% c(TRUE, NA)
anew <- found$identified %>% filter(repeats %in% places, row <= nrow(ours), !kept_off(row))
off <- kept_off(found$keptRows[match(places, found$rows)]) & sorted$status == "changed: to review"
sorted$status[off] <- "changed, but not on the site"
# One whose source's name was never kept can't be told to have changed by its name, which is the reviewers', but only by the date of its identification
unsaid <- function (row) others$sourceName[ours$at[ifelse(row <= nrow(ours), row, NA)]] %in% ""
catalogued <- str_extract(penultimate_file, "\\d{4}-\\d{2}-\\d{2}")
stopifnot(!is.na(catalogued))
as_before <- function (row, at) unsaid(row) & !(str_sub(gbif$dateIdentified[at], 1, 10) > catalogued)
same <- as_before(found$keptRows[match(places, found$rows)], seq_along(places)) & sorted$status == "changed: to review"
sorted$status[same] <- "already represented"
anew <- anew %>% filter(!as_before(row, repeats - nrow(ours)))
sorted$changes <- sorted$changes %>% filter(!link %in% gbif$associatedReferences[off | same])
counts <- bind_rows(counts, data.frame(route = "GBIF", dataset = gbif$datasetName, status = sorted$status))
new <- which(sorted$status == "new")
taxon_ids <- inaturalist_taxa(gbif$scientificName, rank_of_name(gbif$scientificName))
new_id <- ifelse(taxon_ids$exact | how[taxon_ids$method] %in% "a synonym, by the Catalogue of Life", coalesce(taxon_ids$id, ""), "")
# One whose new name nobody has, e.g. a misspelling, stays with its taxon, and is only listed as changed
unknown <- gbif$taxon == "" & new_id == "" & str_detect(gbif$scientificName, " ")
sorted$changes$done[sorted$changes$link %in% gbif$associatedReferences[unknown]] <- "changed since: a name which iNaturalist doesn't have, so the record stays with its taxon, to be reviewed"
changes <- bind_rows(changes, sorted$changes)
anew <- anew %>% filter(!unknown[repeats - nrow(ours)])
now <- gbif[anew$repeats - nrow(ours), ]
from_gbif <- bind_rows(
  identified_anew(others[ours$at[anew$row], ], now$verbatimIdentification, coalesce(new_id[anew$repeats - nrow(ours)], ""), rank_of_name(now$scientificName), now$identifiedBy, now$dateIdentified,
                  date_of(gbif_file)) %>% mutate(iNaturalistTaxonId = now$taxon, linkName = now$scientificName, originalLinkName = now$scientificName),
  raw[new, intersect(names(raw), setdiff(fetched_columns, "verbatimIdentification"))] %>%
    mutate(verbatimIdentification = gbif$verbatimIdentification[new], institutionCode = gbif$institutionCode[new], locality = gbif$locality[new], recordedBy = gbif$recordedBy[new],
           originalLinkName = gbif$scientificName[new], linkName = gbif$scientificName[new], linkTaxonID = coalesce(new_id[new], ""),
           # By the name, since GBIF ranks one which it doesn't know, e.g. a hybrid, as the genus, which would keep it from review
           taxonRank = ifelse(str_detect(gbif$scientificName[new], "[A-Za-zë-] "), rank_of_name(gbif$scientificName[new]), str_to_lower(taxonRank)),
           # The herbaria's own datasets are known in the penultimate catalogue by their rights holders
           across(c(decimalLatitude, decimalLongitude, coordinateUncertaintyInMeters), ~ gbif[[cur_column()]][new]),
           rightsHolder = ifelse(gbif$basisOfRecord[new] == "PreservedSpecimen", gbif$datasetName[new], ""), basisOfRecord = gbif$basisOfRecord[new], verbatimElevation = gbif$verbatimElevation[new], quality_grade = "", coordinates_obscured = "FALSE",
           iNaturalistTaxonId = gbif$taxon[new], previousIdentifications = "", former = "", formerTaxonId = "", fetched = date_of(gbif_file)))

# ── What the site takes ────────────────────────────────────

fetched <- bind_rows(from_inat, from_gbif, earlier)
for (column in setdiff(fetched_columns, names(fetched))) fetched[[column]] <- ""
fetched <- fetched[fetched_columns] %>%
  mutate(across(everything(), ~ coalesce(as.character(.x), "")),
         # A taxon which the site doesn't have is one to review, by its own id, or by its name if iNaturalist doesn't have it
         iNaturalistTaxonId = ifelse(iNaturalistTaxonId == "" & str_detect(linkName, " "), ifelse(linkTaxonID == "", paste0("name:", linkName), linkTaxonID), iNaturalistTaxonId),
         scientificName = coalesce(taxa$name[match(iNaturalistTaxonId, taxa$id)], linkName),
         # One of a taxon which the lists have goes by their name for it, whatever synonym its source has, which stays in verbatimIdentification
         linkName = coalesce(summary$scientificName[match(iNaturalistTaxonId, ifelse(summary$id %in% taxa$id, summary$id, NA))], linkName),
         linkTaxonID = ifelse(iNaturalistTaxonId == "", linkTaxonID, iNaturalistTaxonId), key = key_of(.)) %>%
  distinct(key, .keep_all = TRUE) %>% select(-key)
stopifnot("A record identified anew has lost its former identification" = all(fetched$former == "" | fetched$previousIdentifications != ""))
invisible(write_sorted(counts, changes, sorted_folder))
timedWrite(fetched, config$fetchedRecords)
message(sum(fetched$former == ""), " records new to the site and ", sum(fetched$former != ""), " identified anew; ",
        n_distinct(fetched$linkName[!(fetched$iNaturalistTaxonId %in% taxa$id) & str_detect(fetched$linkName, " ")]), " names which it doesn't have")
