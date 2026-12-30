library(dplyr)
library(stringr)

source("scripts/utils.R")
source("scripts/project.R")
source("scripts/review_key.R")
source("scripts/curatorial_rules.R")

# Write the working list of the Saanich Peninsula's vascular plants: every name reported, with the decision on it from the
# common review key, workflow/keys/common_review_key.csv - see scripts/review_key.R for its columns. It is written afresh
# each run, so never edit it: change the decision where the key says it is kept.
# The counts and dates of each name's records are those which checklist-catalogue-alignment-workflow gave its working list, or
# for a name never reviewed, those of unreviewedNames. So are its scores of confidence, those of the names never reviewed being worked out
# in the same way - see weigh_evidence in scripts/curatorial_rules.R, and notes/curatorial-rules.md. The workflow keeps no count of a name's sources, or of its cultivated
# records or those set aside, so these are left blank.
# The scripts which prepare the site's data read it for which taxa are on the checklist, excluded or under review - see
# common_working_list in scripts/utils.R.
# Run from the project's root, by workflow/run_workflow.R

read_key <- function () check_review_key(read_text("workflow/keys/common_review_key.csv"))
key <- read_key()
checklist <- read_text(file.path("tabular_data", config$list))
source_list <- read_text(file.path("tabular_data", config$workingListOrig))
unreviewed <- read_text(config$unreviewedNames)

listed <- function (values, sep = "; ") paste(unique(values[values != ""]), collapse = sep)

# The decision standing on each name, for every source and record
decisions <- key %>% filter(recordID == "", source == "", status != "superseded", !is.na(review_key_actions[action]))
stopifnot("A name has more than one decision" = !duplicated(decisions$name))
of_names <- function (rows, column, sep) rows %>% group_by(Taxon = name) %>% summarise("{column}" := listed(reason, sep), .groups = "drop")
notes <- key %>% filter(action == "note", recordID == "", status != "superseded") %>% of_names("Notes", " | ")
on_records <- key %>% filter(recordID != "", action != "note", status == "standing") %>%
  mutate(reason = paste0(recordID, " ", action, ": ", reason)) %>% of_names("record_decisions", " | ")
known_as <- key %>% filter(action == "rename", recordID == "", status != "superseded") %>% mutate(reason = name, name = newName) %>%
  of_names("verbatim_taxon_name", "; ")

# The description of each name: from the working list, or for a taxon missing from it, the checklist, or for one never reviewed, unreviewedNames
described <- c("common_name", "family", "introduction_status", "confidence", "regionally_confirmed", "per_needs_id", "n_total", "n_research_grade", "first_record_date",
               "last_record_date")
description <- bind_rows(
  source_list %>% select(Taxon = taxon_name, all_of(described), n_specimens = n_preserved_specimen),
  checklist %>% select(Taxon = taxon_name, all_of(described), n_specimens = n_preserved_specimen),
  unreviewed %>% select(Taxon = scientificName, common_name = commonName, family, n_total = n_records,
                      n_research_grade, n_specimens, n_need_id, first_record_date, last_record_date)
) %>% distinct(Taxon, .keep_all = TRUE)

# The flags which the curators raised on each name kept off the list, for which the site gives them as its reasons
curated <- read_text(file.path("tabular_data", config$workingList))
flags <- curated %>% transmute(Taxon = taxon_name, is_doubtful, is_persisting_or_waif, is_planted, was = review_status)

working <- decisions %>% transmute(Taxon = name, ID = taxonID, decision = unname(review_key_actions[action]),
                                   goes_to = unname(working_list_goes_to[decision]), reason, decided_by = decidedBy, decided_on = date, question) %>%
  left_join(description, by = "Taxon") %>% left_join(flags, by = "Taxon") %>% left_join(known_as, by = "Taxon") %>%
  left_join(notes, by = "Taxon") %>% left_join(on_records, by = "Taxon") %>%
  mutate(review_status = ifelse(decision == "undecided", coalesce(was, "never reviewed"), "complete"), n_sources = "", n_cultivated = "", n_set_aside = "",
         across(everything(), blank_text),
         n_need_id = ifelse(n_need_id != "", n_need_id, as.numeric(coalesce(na_if(per_needs_id, ""), "0")) / 100 * as.numeric(coalesce(na_if(n_total, ""), "0")))) %>%
  weigh_evidence(read_bc_ranks(file.path("big_data", config$conservationRanks)), .$n_need_id,
                 held = with(timedFread("scripts/taxon_questions.csv"), name[held == "name, origin and status"])) %>%
  select(all_of(working_list_columns)) %>%
  # Those to be reviewed come first within each list, on the least evidence last
  arrange(match(goes_to, unique(working_list_goes_to)), match(to_review, c("yes", "maybe", "no")), match(confidence, c("high", "medium-high", "medium-low", "low")), Taxon)
check_working_list(working)

message(paste(names(table(working$goes_to)), table(working$goes_to), collapse = ", "), "; of those under review, ",
        sum(working$review_status == "never reviewed"), " never reviewed")

timedWrite(working, config$commonWorkingList)
