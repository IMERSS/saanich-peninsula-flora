library(dplyr)
library(stringr)

source("scripts/utils.R")
source("scripts/project.R")
source("scripts/review_key.R")

# Write the Darwin Core dataset of Szczawinski & Harrison's Flora of the Saanich Peninsula (1972): one record for each entry
# of the flora, with the name and the account of it which were published.
#
# Input:  original_comment of the working list, which holds the published accounts as a member of the working group assigned
#         them on revisiting every annotation. It is the text of the notes of every entry it identifies.
#         Harvey Janszen's own annotations update the published ones, and are in other fields, which are not read here
#         records/raw/Copy_of_OldSaanichFlora.csv, a transcription of the flora of 2019, before it was revised. It gives the
#         name printed at the head of each entry and its English name, and the end of an account cut short in original_comment
#         records/digitized/Szczawinski_Harrison_1972_added.csv, the entries of that transcription which original_comment
#         doesn't identify, each with its current name and the reason for it. Their notes are the transcription's
#         records/digitized/source_name_corrections.csv, the faults of scanning in that transcription, by its entry's ID
#         records/digitized/Szczawinski_Harrison_1972_matches.csv, the entries matched to a taxon by hand
# Output: records/digitized/DarwinCore/Szczawinski_Harrison_1972_DwC.csv
#         records/digitized/DarwinCore_sources.csv
# Run from the project's root.

source_name <- "Szczawinski_Harrison_1972"
digitized <- "workflow/records/digitized"
citation <- paste("Szczawinski AF, Harrison AS (1972) Flora of the Saanich Peninsula: Annotated List of Vascular Plants.",
                  "Occasional Papers of the British Columbia Provincial Museum No. 16.",
                  "British Columbia Provincial Museum, Victoria, British Columbia. 114 pp.")

read_squished <- function (file) read_text(file) %>% mutate(across(everything(), str_squish))
# A text by its letters and digits alone, by which to compare two copies of it
letters_of <- function (text) str_to_lower(str_remove_all(text, "[^\\p{L}0-9]"))
stem <- function (word) str_sub(word, 1, 5)

## The two transcriptions

corrections <- read_squished(file.path(digitized, "source_name_corrections.csv")) %>% filter(source == source_name)
entries <- read_squished("workflow/records/raw/Copy_of_OldSaanichFlora.csv") %>%
  filter(OldGenusSpeciesAuth != "") %>%
  transmute(entry = as.integer(ID), family = OldFamily, name = OldGenusSpeciesAuth, commonName = OldSpeciesCommonName, account = OldComment)
for (i in seq_len(nrow(corrections))) {
  fix <- corrections[i, ]
  row <- which(entries$entry == as.integer(fix$entry))
  if (length(row) != 1 || !str_detect(entries[[fix$field]][row], fixed(fix$misspelled))) {
    stop("The correction of ", fix$misspelled, " finds nothing to correct in entry ", fix$entry)
  }
  entries[[fix$field]][row] <- str_replace(entries[[fix$field]][row], fixed(fix$misspelled), fix$corrected)
}
taxa <- read_squished(file.path("tabular_data", config$workingList)) %>% filter(original_comment != "")

## Which taxon each entry is

# An account is the same if one copy of it begins with the other, or both begin with the same 60 characters. Some taxa hold
# the accounts of several entries, one after another, and some entries share the same few words: there the name must agree too
entry_text <- letters_of(entries$account)
taxon_text <- letters_of(taxa$original_comment)
agrees <- function (entry, rows) {
  name <- str_match(entries$name[entry], "^\\*?([A-Z][a-z]+)\\s+(?:x )?([a-z-]+)")
  accounts <- str_c(name[2], " ", entries$account[entry])
  vapply(taxa$taxon_name[rows], function (taxon) {
    words <- str_extract_all(taxon, "[A-Za-z-]+")[[1]]
    epithets <- setdiff(words[-1], c("ssp", "var", "x"))
    stem(name[3]) %in% stem(epithets) || words[1] != name[2] && any(str_detect(accounts, fixed(stem(epithets))))
  }, TRUE, USE.NAMES = FALSE)
}
shared <- entry_text %in% entry_text[duplicated(entry_text)]
candidates <- lapply(seq_len(nrow(entries)), function (i) {
  text <- entry_text[i]
  if (nchar(text) < 15) return(integer())
  same <- which(taxon_text == text | str_sub(taxon_text, 1, 60) == str_sub(text, 1, 60) & nchar(text) > 60)
  within <- setdiff(which(str_detect(taxon_text, fixed(text))), same)
  same <- if (shared[i] || length(same) > 1) same[agrees(i, same)] else same
  c(same, within[agrees(i, within)])
})
matches <- read_squished(file.path(digitized, paste0(source_name, "_matches.csv")))
by_hand <- match(entries$entry, as.integer(matches$entry))
entries$taxon <- case_when(!is.na(by_hand) ~ matches$taxon_name[by_hand],
                           lengths(candidates) == 1 ~ taxa$taxon_name[vapply(candidates, function (rows) c(rows, NA)[1], 1L)],
                           TRUE ~ "")
unknown <- setdiff(entries$taxon, c("", taxa$taxon_name))
if (length(unknown)) stop("Matched to taxa with no original_comment: ", paste(unknown, collapse = ", "))
unsettled <- which(lengths(candidates) > 1 & is.na(by_hand))
if (length(unsettled)) {
  stop("Match these by hand:\n", paste0(entries$entry[unsettled], " ", entries$name[unsettled], ": ",
       vapply(candidates[unsettled], function (rows) paste(taxa$taxon_name[rows], collapse = "; "), ""), collapse = "\n"))
}

## The account of each entry

# Orobanche uniflora's account is held twice by its taxon
several_accounts <- 871
identified <- entries %>% filter(taxon != "") %>%
  mutate(original = taxa$original_comment[match(taxon, taxa$taxon_name)],
         # A remark on Fragaria vesca since added to its account
         original = str_remove(original, "; assigning to subspecies californica$"),
         several = taxon %in% taxon[duplicated(taxon)],
         text = letters_of(account), original_text = letters_of(original),
         # The transcription has the text of an entry whose taxon holds several, and of one cut short in original_comment.
         # Otherwise original_comment has it
         cut_short = nchar(text) > nchar(original_text) + 15 | nchar(text) > nchar(original_text) & str_starts(text, fixed(original_text)),
         notesFrom = case_when(text == original_text ~ "original_comment", text == "" ~ "original_comment, missing from the transcription",
                               several | entry %in% several_accounts ~ "transcription, the taxon holding several accounts",
                               cut_short ~ "transcription, original_comment being cut short",
                               TRUE ~ "original_comment, differing in detail"),
         notes = ifelse(str_starts(notesFrom, "original"), original, account))

# The entries which the transcription misses, a page of the Cruciferae, known by original_comment alone. Their printed names
# are not in either
covered <- c(identified$taxon, matches$also)
missed <- taxa %>% filter(!taxon_name %in% unlist(str_split(covered, "; "))) %>% arrange(taxon_name) %>%
  transmute(entry = max(entries$entry) + row_number(), name = "", commonName = "", taxon = taxon_name, notes = original_comment, notesFrom = "original_comment, missing from the transcription")

# The entries which original_comment doesn't identify, with the account of the transcription
added_names <- read_squished(file.path(digitized, paste0(source_name, "_added.csv"))) %>% mutate(entry = as.integer(entry))
unidentified <- entries$entry[entries$taxon == ""]
if (!setequal(unidentified, added_names$entry)) {
  stop("original_comment doesn't identify entries ", paste(setdiff(unidentified, added_names$entry), collapse = ", "),
       ", or does identify these of the added: ", paste(setdiff(added_names$entry, unidentified), collapse = ", "))
}
added <- entries %>% select(-taxon) %>% inner_join(added_names, by = "entry") %>%
  transmute(entry, name, commonName, taxon = scientificName, notes = account, notesFrom = "transcription, not in original_comment",
            own_id = taxonID, own_family = family.y)

## The taxonomy of the taxa

working <- read_squished(config$commonWorkingList)
unlisted <- added %>% filter(own_id == "" & !taxon %in% working$scientificName)
if (nrow(unlisted)) stop("Neither in the working list nor given an id: ", paste(unlisted$taxon, collapse = ", "))
# The id is that which the site uses, from the assignments of its taxa to the iNaturalist taxonomy. The working list's can be
# the id of the species for one of its subspecies, or several ids, so is used only for a species which has one
assigned <- bind_rows(lapply(c(config$summaryAssigned, config$setAsideAssigned), function (file)
  read_squished(file.path("tabular_data", file)) %>% select(taxon = scientificName, id = iNaturalistTaxonId))) %>%
  # Two which the working list gives another species' id beside their own
  bind_rows(data.frame(taxon = c("Carex aurea", "Gamochaeta ustulata"), id = c("76017", "77224"))) %>%
  filter(str_detect(id, "^[0-9]+$")) %>% distinct(taxon, .keep_all = TRUE)
lower_rank <- "\\b(ssp|var|f)\\.\\s+([a-z-]+)"
records <- bind_rows(identified, missed, added) %>% arrange(entry) %>%
  mutate(listed_id = working$taxonID[match(taxon, working$scientificName)],
         id = coalesce(na_if(own_id, ""), assigned$id[match(taxon, assigned$taxon)],
                       ifelse(str_detect(listed_id, "^[0-9]+$") & !str_detect(taxon, lower_rank), listed_id, NA), ""),
         taxon_family = coalesce(na_if(own_family, ""), working$family[match(taxon, working$scientificName)], taxa$family[match(taxon, taxa$taxon_name)]),
         taxon_rank = coalesce(taxa$taxon_rank[match(taxon, taxa$taxon_name)], ""))

## Darwin Core

# The families absent from the checklist, whose higher taxa its summary doesn't give
other_families <- data.frame(family = c("Woodsiaceae", "Resedaceae", "Linaceae", "Verbenaceae"),
                             class = c("Polypodiopsida", rep("Magnoliopsida", 3)), order = c("Polypodiales", "Brassicales", "Malpighiales", "Lamiales"))
higher <- timedFread(file.path("tabular_data", config$summaryAssigned)) %>% filter(order != "") %>%
  distinct(family, class, order) %>% group_by(family) %>% filter(n() == 1) %>% ungroup() %>% bind_rows(other_families)
infrataxon <- str_match(records$taxon, lower_rank)
dwc <- records %>% transmute(
  datasetName = "Flora of the Saanich Peninsula (1972)",
  basisOfRecord = "MaterialCitation",
  bibliographicCitation = citation,
  catalogNumber = paste0("SZCZAWINSKIHARRISON1972:", entry),
  recordedBy = "Adam F. Szczawinski | Antony S. Harrison",
  occurrenceStatus = "present",
  # An asterisk marks the introduced plants
  establishmentMeans = ifelse(str_starts(name, fixed("*")), "introduced", ""),
  associatedReferences = citation,
  occurrenceRemarks = notes,
  locality = "Saanich Peninsula",
  island = "Vancouver Island",
  country = "Canada",
  countryCode = "CA",
  stateProvince = "British Columbia",
  georeferenceVerificationStatus = "unable to georeference",
  verbatimIdentification = name,
  identificationQualifier = ifelse(str_detect(name, "s\\. ?lat\\."), "s. lat.", ""),
  identificationRemarks = ifelse(name == "", "the name as printed is not in the transcription of the flora; the account is given under its current name",
                                 ifelse(str_detect(notesFrom, "not in original_comment"), "account from the transcription of the flora; not in the working list's original_comment", "")),
  taxonID = id,
  scientificName = taxon,
  scientificNameAuthorship = "",
  kingdom = "Plantae",
  phylum = "Tracheophyta",
  class = higher$class[match(taxon_family, higher$family)],
  order = higher$order[match(taxon_family, higher$family)],
  family = taxon_family,
  genus = word(taxon, 1),
  specificEpithet = str_match(taxon, "^\\S+ (?:[x\u00d7] )?([a-z-]+)")[, 2],
  infraspecificEpithet = coalesce(infrataxon[, 3], ""),
  taxonRank = case_when(taxon_rank != "" ~ taxon_rank, str_detect(taxon, " complex$") ~ "complex", infrataxon[, 2] == "ssp" ~ "subspecies",
                        infrataxon[, 2] == "var" ~ "variety", TRUE ~ "species"),
  vernacularName = ifelse(commonName == "NCN", "", commonName)) # NCN: no common name

stopifnot(!anyDuplicated(dwc$catalogNumber), all(dwc$occurrenceRemarks != ""), !anyNA(dwc$class), !anyNA(dwc$specificEpithet))
dir.create(file.path(digitized, "DarwinCore"), showWarnings = FALSE)
timedWrite(dwc, file.path(digitized, "DarwinCore", paste0(source_name, "_DwC.csv")))
timedWrite(data.frame(source = source_name, file = paste0(source_name, "_DwC.csv"), rowsRead = nrow(records), rowsLeftOut = 0, reasonLeftOut = "",
                      identicalRowsMerged = 0, recordsWritten = nrow(dwc), vascularPlants = nrow(dwc),
                      madeFrom = paste0(config$workingList, "; raw/Copy_of_OldSaanichFlora.csv"), replaces = ""),
           file.path(digitized, "DarwinCore_sources.csv"))
message(nrow(dwc), " entries of the flora, of ", n_distinct(dwc$scientificName), " taxa; ", nrow(added), " of them not identified by original_comment")
print(table(records$notesFrom))
