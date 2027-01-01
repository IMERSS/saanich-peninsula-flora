library(dplyr)
library(stringr)

source("scripts/utils.R")
source("scripts/project.R")
source("scripts/review_list.R")
source("scripts/curatorial_rules.R")

# Pool the decisions and notes of the curators of the Saanich Peninsula's vascular plants into one common review key, one row
# for each - see scripts/review_key.R for its columns. None of the files it is made from is changed, and a decision is to be
# changed in the file which keptIn names. Those files are named in bioreportr.yaml and bioreportr-prep.yaml:
#   list               the ultimate checklist of checklist-catalogue-alignment-workflow - each taxon an acceptance
#   workingListOrig    its working list as the workflow wrote it - the flags and review of each name, and the names under which
#                      each was reported, which are its synonyms
#   curatorialNotes    the verdicts of curators reviewing outside the workflow, a later overriding an earlier, and either the
#                      working list's, which is kept as superseded
#                      The reviewers' critical notes of the working list are split into one row each, with its author, by
#                      scripts/curation_notes.R. The naturalists' accounts beside them stay in the curation history, being
#                      accounts of a plant rather than notes on its review
#   unreviewedNames    the names of the penultimate catalogue which never reached the working list
#   recordAnnotations  the records annotated, e.g. as planted, by scripts/apply_record_annotations.R. It is the one file here
#                      which follows from the site's data, and bears on single records alone, never on what is on the checklist
#   record_decisions   the decisions on single records, in workflow/keys, which scripts/consolidate_records.R applies
#   scripts/taxon_names.csv and taxon_id_corrections.csv   the decisions on names which every project follows
#   taxon-swaps.csv    the names given to iNaturalist's taxonomy in place of the checklist's - notes, since each taxon keeps its name
#   static/curation    the community's notes
#   reviewAnswers      the reviewers' answers, collected from the review list, once there are any. Each stands in place of any
#                      decision above on its name
# A name which E-Flora BC lists as not established in the province, in workflow/keys/BC_non_established_plants.csv, is a question for the
# reviewers unless a verdict has answered it: a taxon of the checklist stays there until it is. Give the reviewers' reason for
# keeping one in the column Kept.On.Checklist of that file, and it isn't asked again
# Writes workflow/keys/common_review_key.csv. Run from the project's root, by workflow/run_workflow.R

settings <- project$curation
flags <- names(settings$flags)
data_file <- function (name) file.path("tabular_data", config[[name]])

checklist <- read_text(data_file("list"))
working <- read_text(data_file("workingListOrig"))
unreviewed <- read_text(config$unreviewedNames)

# The names of reviewers given by their initials, e.g. "TL, Automatic (EM)"
reviewers <- c(settings$reviewers, setNames(settings$reviewers[settings$automatic], names(settings$automatic)))
signed_by <- function (initials) {
  vapply(str_split(initials, ",\\s*"), function (each) {
    each <- each[each != ""]
    paste(unique(ifelse(each %in% names(reviewers), reviewers[each], each)), collapse = " | ")
  }, character(1))
}

# The action which a row's flags amount to, and those flags by their labels, e.g. "doubtful; planted". A name both planted and
# doubtful is planted, whatever else is doubted of it
action_of <- function (rows) {
  raised <- function (flag) rows[[flag]] == "yes"
  case_when(raised("is_planted") ~ "planted", raised("is_persisting_or_waif") ~ "not established", raised("is_doubtful") ~ "reject", TRUE ~ "")
}
labels_of <- function (rows) {
  labels <- lapply(flags, function (flag) ifelse(rows[[flag]] == "yes", paste0("; ", settings$flags[[flag]]), ""))
  str_remove(do.call(paste0, labels), "^; ")
}

# Every taxon of the checklist is an acceptance
at <- match(checklist$taxon_name, working$taxon_name)
doubted <- coalesce(labels_of(working)[at], "")
from_checklist <- tibble(name = checklist$taxon_name, taxonID = checklist$link_taxon_id, action = "accept",
                         decidedBy = signed_by(checklist$reviewed_by), step = "checklist",
                         status = ifelse(doubted == "", "standing", "open"),
                         question = ifelse(doubted == "", "", paste0("on the checklist, but flagged ", doubted, " in the working list: still accepted?")),
                         keptIn = config$list)

# Any other row of the working list is excluded if flagged, accepted if reviewed and unflagged, or else still to be decided
others <- working %>% filter(!taxon_name %in% checklist$taxon_name)
flagged <- action_of(others)
from_review <- others %>% transmute(
  name = taxon_name, taxonID = link_taxon_id,
  action = case_when(flagged != "" ~ flagged, review_status == "complete" ~ "accept", TRUE ~ "undecided"),
  reason = labels_of(others),
  decidedBy = ifelse(action == "undecided", "", signed_by(reviewed_by)), step = "review",
  status = ifelse(action == "undecided", "open", "standing"),
  question = ifelse(action == "undecided", paste0("review ", review_status, ": accept, exclude, or another name?"), ""),
  keptIn = config$workingListOrig)

# The verdicts made outside the workflow, each with the flags it raises added to those raised already
# A taxon which the working list lacks, being merged there into another, is known by the ultimate list
latest <- bind_rows(working, checklist %>% filter(!taxon_name %in% working$taxon_name)) %>% select(taxon_name, link_taxon_id, all_of(flags)) %>%
  mutate(across(everything(), blank_text))
verdicts <- list()
for (file in config$curatorialNotes) {
  notes <- read_text(file.path("tabular_data", file))
  row <- match(notes$taxon_name, latest$taxon_name)
  stopifnot("A taxon of the curatorial notes is not on the working list" = !is.na(row))
  excluding <- !notes$verdict %in% c("include", "undecided")
  for (flag in flags) {
    latest[[flag]][row] <- ifelse(notes$verdict == "include", "", ifelse(excluding & notes[[flag]] == "yes", "yes", latest[[flag]][row]))
  }
  verdicts[[file]] <- notes %>% transmute(
    name = taxon_name, taxonID = coalesce(checklist$link_taxon_id[match(taxon_name, checklist$taxon_name)], latest$link_taxon_id[row]),
    action = case_when(verdict == "include" ~ "accept", verdict == "undecided" ~ "note", TRUE ~ action_of(latest[row, ])),
    # A verdict without a comment carries out what the reviewers found, for the reasons they flagged
    reason = ifelse(comment == "", labels_of(latest[row, ]), comment), decidedBy = signed_by(reviewed_by), date = recorded_on, step = "review", keptIn = file)
  stopifnot("A verdict excludes a taxon, but no flag says why" = verdicts[[file]]$action != "")
}
verdicts <- bind_rows(verdicts) %>% group_by(name) %>%
  mutate(status = ifelse(action != "note" & row_number() < max(c(0, which(action != "note"))), "superseded", "standing")) %>% ungroup()
settled <- verdicts$name[verdicts$action != "note"]
# The question which E-Flora BC's list raises of each name accepted or undecided, after any it has already
ask_if_established <- function (rows) {
  listed <- ifelse(rows$action %in% c("accept", "undecided"), not_established_in_bc("workflow/keys/BC_non_established_plants.csv", rows$name), "")
  rows %>% mutate(question = case_when(listed == "" ~ question, action == "undecided" ~ paste0(question, " ", listed, "."),
                                       TRUE ~ str_remove(paste0(question, "; ", listed, ": keep it on the checklist, or exclude it?"), "^; ")),
                  status = ifelse(listed == "", status, "open"))
}
supersede <- function (rows) {
  rows %>% mutate(superseded = name %in% settled, status = ifelse(superseded, "superseded", status),
                  question = ifelse(superseded, "", question)) %>% select(-superseded)
}
from_checklist <- supersede(ask_if_established(from_checklist))
from_review <- supersede(ask_if_established(from_review))

# The names which were never reviewed
from_catalogue <- unreviewed %>% transmute(name = scientificName, taxonID = id, action = "undecided", step = "consolidation", status = "open",
  question = paste0("never reviewed (", n_records, ifelse(n_records == "1", " record", " records"), "): accept, exclude, or another name?"),
  keptIn = config$penultimateCatalogue) %>% ask_if_established()

# The other names under which each taxon was reported. One which has a row of its own is left to the decision on that
named <- bind_rows(checklist["taxon_name"] %>% mutate(reported = checklist$verbatim_taxon_name),
                   others["taxon_name"] %>% mutate(reported = others$verbatim_taxon_name))
reported <- str_split(named$reported, ";")
from_synonyms <- tibble(name = str_squish(unlist(reported)), newName = rep(named$taxon_name, lengths(reported))) %>%
  filter(!name %in% c("", working$taxon_name, checklist$taxon_name)) %>% distinct() %>%
  add_count(name, name = "targets") %>%
  mutate(action = "rename", step = "consolidation", status = ifelse(targets > 1, "open", "standing"),
         question = ifelse(targets > 1, "given to more than one taxon: which is meant?", ""), keptIn = config$workingListOrig) %>% select(-targets)

swaps <- read_text("tabular_data/taxon-swaps.csv")
from_swaps <- tibble(name = swaps[["Supplied name"]], action = "note", topic = "name",
                     reason = paste0("matched to iNaturalist's taxonomy as ", swaps[["Preferred name"]]), step = "consolidation", keptIn = "taxon-swaps.csv")

# The reviewers' critical notes, which they add one after another to a single cell. The glosses of abbreviations and
# fragments among them are not notes on the plant. They are read from the working list, where the reviewers write them, since the
# ultimate list lacks some made on its taxa - e.g. that doubting Lepidium densiflorum - and from the ultimate list only for a
# taxon which the working list lacks
source("scripts/curation_notes.R")
cells <- bind_rows(working, checklist %>% filter(!taxon_name %in% working$taxon_name)) %>%
  select(taxon_name, critical_comments, reviewed_by) %>%
  mutate(across(everything(), ~ str_trim(blank_text(.x)))) %>% filter(critical_comments != "")
notes <- bind_rows(lapply(seq_len(nrow(cells)), function (i)
  split_cell(cells$critical_comments[i], cells$reviewed_by[i]) %>% mutate(name = cells$taxon_name[i], reviewed = cells$reviewed_by[i])))
# A note no known reviewer signed is credited to the taxon's one reviewer - but not where someone whose initials
# project$curation$reviewers doesn't name reviewed it too, who may be its author
unnamed <- vapply(str_split(notes$reviewed, ",\\s*"), function (each) length(setdiff(each, c("", names(reviewers)))) > 0, logical(1))
notes$author[notes$attribution == "inferred" & unnamed] <- settings$unattributed
from_notes <- notes %>% mutate(comment = strip_instruction(comment)) %>% filter(kind_of(comment) %in% c("assessment", "working")) %>%
  transmute(name, action = "note", reason = comment, decidedBy = ifelse(author == settings$unattributed, "", str_replace_all(author, ", ", " | ")),
            step = "review", keptIn = ifelse(name %in% working$taxon_name, config$workingListOrig, config$list))

annotations <- if (file.exists(data_file("recordAnnotations"))) read_text(data_file("recordAnnotations")) else
  tibble(scientificName = character(), occurrenceID = character(), annotation = character(), note = character())
site <- read_text("tabular_data/record-annotations.csv")
stopifnot("Annotations of one taxon are by different curators" = !duplicated(site$scientificName))
by <- match(annotations$scientificName, site$scientificName)
from_records <- annotations %>% transmute(name = scientificName, recordID = observation_number(occurrenceID), action = annotation, reason = note,
  decidedBy = site$annotated_by[by], date = site$annotated_on[by], step = "record", keptIn = "record-annotations.csv")

key <- bind_rows(from_checklist, from_review, verdicts, from_catalogue, from_synonyms, from_swaps, from_notes, from_records,
                 decided_names(checklist$taxon_name, checklist$link_taxon_id), record_decision_rows(),
                 community_notes(decided_records = read_text("workflow/keys/record_decisions_applied.csv") %>% filter(action != "note") %>% pull(recordID))) %>%
  apply_review_answers(config$reviewAnswers) %>% finish_review_key()
timedWrite(key, "workflow/keys/common_review_key.csv")
print(table(key$action, key$status))
