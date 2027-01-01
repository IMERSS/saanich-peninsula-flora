library(dplyr)
library(stringr)

# Run from this script's directory, as are those of the other projects, by workflow/run_workflow.R
setwd("../..")
source("scripts/utils.R")
source("scripts/project.R")
source("scripts/deduplicate_records.R")
source("scripts/gbif_records.R")
source("scripts/source_files.R")

# Write one Darwin Core file for each source of the peninsula's plant records, by the rules which every project follows. Here are only this project's
# sources. Its records came to it together, in the catalogues of checklist-catalogue-alignment-workflow, and have since been added to from iNaturalist
# and GBIF by sort_fetched_records.R, so they are gathered from
#   1. the records which the site has, from those catalogues and what was fetched before
#   2. those of the penultimate catalogue, a file of big_data, of a taxon which has since been excluded or put under review
#   3. those fetched since, in place of what there was of the same record
# A record which several sources have is eliminated as redundant from all but one of them, by scripts/deduplicate_records.R, and each goes to the file of
# the source which holds it, by the rules of scripts/gbif_records.R. A record on which there is a decision in workflow/keys/record_decisions.csv is
# kept as its source has it: scripts/consolidate_records.R, which pools these files, applies the decision to it.
# The flora of 1972, a list, has its file from digitize_Szczawinski_Harrison_1972.R.
#
# Output: sourceFiles in bioreportr-prep.yaml, and beside that folder
#         DarwinCore_sources.csv    what each file was made from, and how many records of the source were left out and written
#         duplicate_records.csv     every record eliminated as a repeat of another, and the record it repeats
#         possible_duplicates.csv   records which may repeat another, but are kept
#         records_left_out.csv      each record of the penultimate catalogue, or fetched since, which the site doesn't have, and why - but for the
#                                   observations awaiting identification, which are only counted

digitized <- dirname(config$sourceFiles)
flora <- "Szczawinski_Harrison_1972"
clean <- function (x) ifelse(is.na(x) | str_squish(x) %in% c("NA", "Na", "N/A", "na", ""), "", str_squish(x))
number <- function (x) observation_number(x$occurrenceID)
observation_number <- function (id) str_remove(id, "^https?://www\\.inaturalist\\.org/observations/")

# ---- The records ----

gbif_file <- latest_download(project$gbif$file)
records <- timedReadText(project$obsFile, trim_ws = FALSE)
if (!"previousIdentifications" %in% names(records)) records$previousIdentifications <- ""
decided <- observation_number(timedReadText("workflow/keys/record_decisions.csv")$recordID)
if (length(decided) > 0) {
  as_sourced <- in_catalogue_columns(list.files(config$sourceFiles, "_DwC\\.csv$", full.names = TRUE)) %>% filter(number(.) %in% decided | catalogNumber %in% decided)
  records <- bind_rows(records %>% filter(!(number(.) %in% c(decided, setdiff(number(as_sourced), ""))), !(catalogNumber %in% decided)),
                       as_sourced %>% select(any_of(names(records))))
}
eliminated <- timedReadText(config$duplicateRecords)$recordID

# In the columns of the site's catalogue and the terms of Darwin Core. An observation which iNaturalist obscures has only a randomized point, so none
as_ours <- function (x) {
  x[] <- lapply(x, function (value) coalesce(as.character(value), ""))
  x[x$coordinates_obscured %in% "TRUE", c("decimalLatitude", "decimalLongitude")] <- ""
  in_darwin_core(x, gbif_file) %>% select(any_of(names(records)))
}

# A species merged by error into another, one named as `separated` in bioreportr-prep.yaml, has its records back by the name of their source
for (own in names(config$separated)) {
  merged <- which(records$scientificName == config$separated[[own]] & word(records$verbatimIdentification, 2) == word(own, 2))
  if (length(merged) == 0) next
  records$previousIdentifications[merged] <- add_name(records$previousIdentifications[merged], records$scientificName[merged])
  records$scientificName[merged] <- own
  records$iNaturalistTaxonId[merged] <- with(read_summary(colClasses = "character"), id[match(own, scientificName)])
  message("Gave back ", length(merged), " records to ", own, " from ", config$separated[[own]])
}

fetched <- fetched_records()

# A plant kept off the checklist to which the reviewers' list gives several ids has the records of each, e.g. those which iNaturalist has as Ulmus minor are
# of the Ulmus procera which the reviewers found to be planted
working <- timedReadText(file.path("tabular_data", config$workingList))
several <- working %>% filter(str_detect(link_taxon_id, ";"), !taxon_name %in% timedReadText(file.path("tabular_data", config$list))$taxon_name)
ids <- str_split(several$link_taxon_id, ";\\s*")
several <- data.frame(id = unlist(ids), scientificName = rep(several$taxon_name, lengths(ids))) %>% filter(!id %in% working$link_taxon_id)
named_by_id <- function (x) mutate(x, scientificName = coalesce(several$scientificName[match(iNaturalistTaxonId, several$id)], scientificName))
records <- named_by_id(records)

# The taxa kept off the checklist, and the names under which each may be catalogued: its own, and the working list's link name and synonyms, separated
# by ";" in its verbatim names
catalogue_file <- file.path("big_data", config$penultimateCatalogue)
if (file.exists(catalogue_file)) {
  summary <- read_summary(colClasses = "character")
  off <- bind_rows(summary %>% filter(checklist_status %in% c("excluded", "underReview"), !id %in% several$id), several)
  names_of <- function (name) {
    row <- working[working[[project$curation$nameColumn]] == name, ]
    names <- str_trim(c(name, if (nrow(row) > 0) c(row$link_name[1], str_split(row$verbatim_taxon_name[1], ";")[[1]])))
    unique(names[!is.na(names) & names != ""])
  }
  name_index <- bind_rows(lapply(seq_len(nrow(off)), function (i) tibble(name = names_of(off$scientificName[i]), id = off$id[i]))) %>%
    group_by(name) %>% filter(n_distinct(id) == 1) %>% ungroup() %>% distinct()
  catalogue <- timedFread(catalogue_file, colClasses = "character")
  taxon <- coalesce(off$id[match(clean(catalogue$linkTaxonID), off$id)], name_index$id[match(catalogue$linkName, name_index$name)], name_index$id[match(catalogue$originalLinkName, name_index$name)])
  more <- catalogue[!is.na(taxon), ] %>%
    mutate(iNaturalistTaxonId = taxon[!is.na(taxon)], scientificName = with(off, ifelse(acceptedName %in% c("", NA), scientificName, acceptedName))[match(iNaturalistTaxonId, off$id)],
           verbatimIdentification = coalesce(na_if(clean(verbatimScientificName), ""), originalLinkName), previousIdentifications = "",
           coordinateUncertaintyInMeters = ifelse(clean(coordinateUncertaintyInMeters) == "", coordinateUncertaintyInMetres, coordinateUncertaintyInMeters))
  if (!is.null(fetched)) more <- more[!among_records(more, fetched), ]
  # One without an ID is known by its name, collector and date
  as_described <- function (x) paste(x$scientificName, x$recordedBy, str_sub(x$eventDate, 1, 10))
  more <- more[!among_records(more, records) & !(number(more) %in% c("", NA) & as_described(more) %in% as_described(records)) & !(number(more) %in% eliminated) & !(more$catalogNumber %in% setdiff(eliminated, "")), ]
  if (nrow(more) > 0) {
    message(nrow(more), " records of the penultimate catalogue are of taxa put aside since: ", paste(unique(more$scientificName), collapse = ", "))
    records <- bind_rows(records, as_ours(more) %>% mutate(checklist = "off"))
  }
}

if (!is.null(fetched)) {
  before <- nrow(records)
  # One on which there is a decision is as its source now has it all the same
  records <- records %>% filter(!among_records(records, fetched))
  message(nrow(fetched), " records fetched since, in place of ", before - nrow(records), " there were")
  records <- bind_rows(records, named_by_id(as_ours(fetched)) %>% mutate(checklist = ifelse(iNaturalistTaxonId %in% records$iNaturalistTaxonId[records$checklist == "listed"], "listed", "off")))
}
records[] <- lapply(records, function (value) coalesce(value, ""))


# The plants which the reviewers cite from the flora with a collector and year are gatherings, apart from the entries of its list
source_name <- function (x) {
  named <- source_of(x$datasetName, x$institutionCode, "scripts/gbif_sources.csv")$source
  case_when(x$institutionCode == "FSP" | str_detect(x$datasetName, "^Flora of the Sann?ich") ~ paste0(flora, "_gatherings"),
            x$institutionCode == "Pl@ntNet" ~ "PlantNet", x$institutionCode == "BBM/UBC" ~ "UBC", x$institutionCode == "CNWPH" ~ "CPNWH",
            x$institutionCode == "Royal British Columbia Museum" ~ "RBCM", str_detect(x$institutionCode, "^Universit. Laval$") ~ "QFA",
            named == "" | str_detect(named, "^[0-9a-f]{8}_") ~ "Unattributed", TRUE ~ named)
}
# A specimen counts once. The copies which other sources give of one a herbarium publishes are eliminated by scripts/deduplicate_records.R, by the
# project's order of precedence, where their ID or number is the same, whatever their date or name. The copy cited on the reviewers' list has the
# name which they chose, which the herbarium's record then takes, keeping its own in previousIdentifications - unless only the herbarium's is on
# the checklist. Those matched by their collector and day alone, or whose collector and year both differ, are kept, and listed as possible
eliminate_repeats <- function (all) {
  x <- catalogue_specimens(all)
  at <- x$at
  found <- deduplicate(x, timedReadText(config$sourcePrecedence), timedReadText(config$duplicateDecisions))

  repeats <- found$redundant
  kept <- match(paste(repeats$keptSource, repeats$keptRecordID), paste(x$source, record_id(x)))
  who <- function (rows) str_sub(surname(x$recordedBy[rows]), 1, 4)
  year <- function (rows) str_sub(x$eventDate[rows], 1, 4)
  sure <- repeats$rule == "decision" | (repeats$rule != "gathering" & !(who(found$rows) != who(kept) & year(found$rows) != year(kept)))
  repeats <- repeats %>% mutate(taxon = x$scientificName[found$rows], keptTaxon = x$scientificName[kept], collector = x$recordedBy[found$rows], keptCollector = x$recordedBy[kept],
                                sameTaxon = taxon == keptTaxon, sameDate = eventDate == keptEventDate) %>%
    select(source, recordID, rule, keptSource, keptRecordID, taxon, keptTaxon, sameTaxon, eventDate, keptEventDate, sameDate, collector, keptCollector, metresApart)
  out <- at[found$rows][sure]
  into <- at[kept][sure]
  stopifnot(!anyNA(into), !into %in% out)

  gain <- found$completed[found$completed$row %in% kept[sure], ]
  for (i in seq_len(nrow(gain))) all[[gain$field[i]]][at[gain$row[i]]] <- gain$value[i]
  # The list may cite a copy by its own ID, as the first or last record of a plant. Where it cites the herbarium's record too, each for a plant of
  # its own, only one can keep the specimen: it stays under the herbarium's name, for the curators to decide
  list <- timedReadText(file.path("tabular_data", config$list))
  citations <- data.frame(id = c(list$first_record_id, list$last_record_id), name = rep(list$taxon_name, 2)) %>% filter(id != "")
  cites <- function (rows) x$occurrenceID[rows] %in% citations$id | (x$catalogNumber[rows] != "" & x$catalogNumber[rows] %in% citations$id)
  cited_copy <- cites(found$rows[sure]) & !cites(kept[sure]) &
    !(paste(x$occurrenceID[found$rows[sure]], x$scientificName[kept[sure]]) %in% paste(citations$id, citations$name))
  named <- (repeats$source[sure] == "list" | cited_copy) & all$iNaturalistTaxonId[out] != all$iNaturalistTaxonId[into] & !(all$checklist[into] == "listed" & all$checklist[out] != "listed")
  if (!"previousIdentifications" %in% names(all)) all$previousIdentifications <- ""
  all$previousIdentifications[into[named]] <- add_name(coalesce(all$previousIdentifications[into[named]], ""), all$scientificName[into[named]])
  for (column in c("scientificName", "iNaturalistTaxonId", "checklist")) all[[column]][into[named]] <- all[[column]][out[named]]

  # Those eliminated from the list's own records before are no longer in the catalogue, so the account of them is only ever added to, and keeps the
  # names and dates by which each was first eliminated
  before <- if (file.exists(config$duplicateRecords)) timedReadText(config$duplicateRecords)
  eliminated <- repeats[sure, ] %>% mutate(across(everything(), ~ coalesce(as.character(.x), "")))
  timedWrite(bind_rows(before, eliminated) %>% distinct(source, recordID, .keep_all = TRUE) %>% arrange(taxon, recordID), config$duplicateRecords)
  possible <- bind_rows(repeats[!sure, ] %>% transmute(source, recordID, rule, keptSource, keptRecordID, name = taxon, keptName = keptTaxon, eventDate, keptEventDate, metresApart),
                        found$possible %>% select(source, recordID, rule, keptSource, keptRecordID, name, keptName, eventDate, keptEventDate, metresApart)) %>%
    distinct(source, recordID, .keep_all = TRUE)
  timedWrite(possible, config$possibleDuplicates)
  message("Eliminated ", length(out), " repeats of a specimen: ", paste(names(table(repeats$source[sure])), table(repeats$source[sure]), collapse = ", "), "; ", sum(named),
          " took the name on the list; ", nrow(possible), " possible repeats kept")
  if (length(out)) all[-out, ] else all
}
records <- eliminate_repeats(records)

# ---- Their files ----

# The grade of each observation when it was last fetched, or else, for a taxon of the checklist, research grade, as the list takes no other, or else as the
# penultimate catalogue has it
graded <- function (x) if (is.null(x)) character() else setNames(coalesce(x$quality_grade, ""), number(x))
since <- graded(fetched)
before <- if (file.exists(catalogue_file)) graded(catalogue) else character()
records$identificationVerificationStatus <- ifelse(records$institutionCode != "iNaturalist", "",
  coalesce(unname(since[number(records)]), ifelse(records$checklist == "listed", "research", NA), unname(before[number(records)]), ""))

written <- write_source_files(records, source_name(records), config$sourceFiles)

# ---- What was left out ----

left_file <- file.path(digitized, "records_left_out.csv")
index_file <- file.path(digitized, "DarwinCore_sources.csv")
catalogue_file <- file.path("big_data", config$penultimateCatalogue)
if (file.exists(catalogue_file)) {
  ids <- function (x) ifelse(str_detect(x$occurrenceID, "inaturalist.*/observations/"), str_extract(x$occurrenceID, "\\d+$"), x$occurrenceID)
  known <- c(ids(records), timedReadText(config$duplicateRecords)$recordID)
  rest <- in_darwin_core(with_fetched_records(timedReadText(catalogue_file)), latest_download(project$gbif$file))
  rest[] <- lapply(rest, function (value) coalesce(value, ""))
  rest <- rest[!(ids(rest) %in% setdiff(known, "")) & !(rest$gbifID %in% setdiff(records$gbifID, "")), ]
  rest$source <- source_name(rest)
  on_site <- rest$linkTaxonID %in% records$iNaturalistTaxonId
  rest$reason <- case_when(rest$quality_grade %in% c("needs_id", "casual") ~ "an observation which is not of research grade",
                           !on_site ~ "of a taxon which the site does not have by that name",
                           TRUE ~ "in the penultimate catalogue, but not in the ultimate one")
  left <- rest %>% filter(!(quality_grade %in% c("needs_id", "casual"))) %>%
    transmute(source, record = ifelse(occurrenceID == "", gbifID, occurrenceID), name = ifelse(verbatimScientificName == "", linkName, verbatimScientificName),
              eventDate, recordedBy, locality, reason) %>% arrange(source, name, record)
  timedWrite(left, left_file)
  reasons <- rest %>% count(source, reason) %>% group_by(source) %>% summarize(rowsLeftOut = sum(n), reasonLeftOut = paste(n, reason, collapse = "; "))
} else {
  message("There is no ", catalogue_file, " here, so what was left out is kept as it was")
  reasons <- timedReadText(index_file) %>% transmute(source, rowsLeftOut = as.integer(coalesce(na_if(rowsLeftOut, ""), "0")), reasonLeftOut)
}

# The row of the flora is that which its own script wrote
index <- written %>% left_join(reasons, by = "source") %>%
  mutate(rowsLeftOut = coalesce(rowsLeftOut, 0L), reasonLeftOut = coalesce(reasonLeftOut, ""), rowsRead = recordsWritten + rowsLeftOut, vascularPlants = recordsWritten,
         madeFrom = case_when(source == "iNaturalist" ~ "the catalogues of checklist-catalogue-alignment-workflow, and iNaturalist as fetched since",
                              TRUE ~ "the catalogues of checklist-catalogue-alignment-workflow, and GBIF as fetched since")) %>%
  mutate(across(everything(), as.character))
index <- bind_rows(timedReadText(index_file) %>% filter(source == flora), index) %>%
  select(source, file, rowsRead, rowsLeftOut, reasonLeftOut, recordsWritten, vascularPlants, madeFrom) %>% arrange(source)
# The files of sources which no longer have a record
unlink(file.path(config$sourceFiles, setdiff(list.files(config$sourceFiles, "_DwC\\.csv$"), index$file)))
timedWrite(index, index_file)
message(nrow(records), " records of ", nrow(written), " sources, beside the ", index$recordsWritten[index$source == flora], " entries of the flora of 1972; ",
        sum(reasons$rowsLeftOut), " left out")
