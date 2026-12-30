library(dplyr)
library(stringr)

source("scripts/utils.R")
source("scripts/project.R")

# Apply the verdicts of curators who review taxa outside checklist-catalogue-alignment-workflow - e.g. Frank Lomer's,
# sent by email - to the workflow's working list, as its own curators record theirs, so that every later step reads them
# from the working list as it reads any other review: scripts/prepare_excluded_taxa.R, prepare_set_aside_taxa.R and
# prepare_set_aside.R, which restore to the checklist a taxon reviewed "complete" and unflagged (see working_list_restored
# in scripts/utils.R), scripts/prepare_curation_history.R and scripts/list_inclusion_candidates.R.
# The working list as the workflow wrote it is named as workingListOrig in bioreportr-prep.yaml, and the files of notes as
# curatorialNotes, each kept by hand, one row per taxon, with the columns:
#   taxon_name   - the taxon's name as the working list spells it (its nameColumn in scripts/project.R)
#   verdict      - one of the verdicts below
#   is_doubtful, is_persisting_or_waif, is_planted - "yes" for each flag the verdict raises, as project$curation$flags names them
#   comment      - the curator's note, verbatim - blank for a verdict which only carries out what the reviewers found, whose
#                  reasons are in the working list already
#   reviewed_by  - the curator's initials, as project$curation$reviewers names them, or those of each who reached the verdict,
#                  e.g. "TL, AM"
# Each verdict is recorded on the taxon's row of the working list:
#   include                  - review_status "complete", its flags cleared, so that it is carried to the checklist
#   exclude, exclude for now,
#   waif                     - review_status "complete", the flags the note raises added to any already raised, so that
#                              it is excluded
#   undecided                - its review left as it was, still awaiting review
# and with each, the comment is appended to the row's critical_comments as a line of its own, signed with the curator's
# initials in parentheses, e.g. "(FL)", in the standard form of scripts/standardize_critical_comments.R, which
# scripts/prepare_curation_history.R spells out, and the initials added to its
# reviewed_by. Notes are applied in the order the files are named, so that a later verdict on a taxon overrides an
# earlier. The curated working list is written as workingList, read by every later step. It is rewritten afresh from
# workingListOrig each run, so the notes are never applied twice.
# Run before scripts/prepare_excluded_taxa.R. This script is written against the columns of the lists of
# checklist-catalogue-alignment-workflow

settings <- project$curation
name_column <- settings$nameColumn
flag_columns <- names(settings$flags)
verdicts <- c("include", "exclude", "exclude for now", "waif", "undecided")

if (is.null(config$workingListOrig) || is.null(config$curatorialNotes)) {
  stop("Name the workflow's working list as workingListOrig, and the files of curatorial notes as curatorialNotes, in bioreportr-prep.yaml")
}

# Read as text by readr, which undoes the doubling of the quotes within a field, so that the rows are written back exactly
# as they were - data.table's fread keeps the doubled quotes, so that each pass through it and fwrite would double them
# again, as in scripts/prepare_set_aside.R
read_text <- function (file) {
  frame <- readr::read_csv(file, col_types = readr::cols(.default = readr::col_character()), na = character(),
                           trim_ws = FALSE, progress = FALSE)
  message("Read ", nrow(frame), " rows from ", file)
  as.data.frame(frame)
}

working <- read_text(file.path("tabular_data", config$workingListOrig))

blank <- function (x) is.na(x) | str_trim(x) == ""

# The text of a field with another note appended, as a line of its own, as scripts/standardize_critical_comments.R writes
# the notes of the field
append_clause <- function (text, clause) {
  ifelse(blank(text), clause, paste0(str_trim(text), "\n", clause))
}

# A list of initials, e.g. "TL, EM", with more added, each once
add_initials <- function (list, initials) {
  existing <- str_trim(str_split(ifelse(blank(list), "", list), ",")[[1]])
  paste(unique(c(existing[existing != ""], initials)), collapse = ", ")
}

applied <- list()
for (notes_file in config$curatorialNotes) {
  notes <- read_text(file.path("tabular_data", notes_file))
  unknown <- setdiff(notes$verdict, verdicts)
  if (length(unknown)) {
    stop("Unknown verdicts in ", notes_file, ": ", paste(unknown, collapse = ", "), " - expected one of ",
         paste(verdicts, collapse = ", "))
  }
  missing <- setdiff(notes$taxon_name, working[[name_column]])
  if (length(missing)) {
    stop("Taxa of ", notes_file, " not on the working list: ", paste(missing, collapse = ", "))
  }
  for (i in seq_len(nrow(notes))) {
    note <- notes[i, ]
    row <- which(working[[name_column]] == note$taxon_name)
    initials <- str_trim(str_split(note$reviewed_by, ",")[[1]])
    unnamed <- setdiff(initials, names(settings$reviewers))
    if (length(unnamed)) {
      stop("The reviewer ", paste(unnamed, collapse = ", "), " of ", notes_file, " is not among project$curation$reviewers in scripts/project.R")
    }
    if (note$verdict == "include") {
      working$review_status[row] <- "complete"
      working$TO_REVIEW[row] <- "no"
      for (flag in flag_columns) working[[flag]][row] <- ""
    } else if (note$verdict != "undecided") {
      working$review_status[row] <- "complete"
      working$TO_REVIEW[row] <- "no"
      for (flag in flag_columns) {
        if (!blank(note[[flag]]) && note[[flag]] == "yes") working[[flag]][row] <- "yes"
      }
    }
    if (!blank(note$comment)) {
      working$critical_comments[row] <- append_clause(working$critical_comments[row],
                                                      paste0(str_trim(note$comment), " (", paste(initials, collapse = ", "), ")"))
    }
    working$reviewed_by[row] <- vapply(working$reviewed_by[row], add_initials, character(1), initials = initials)
    applied[[length(applied) + 1]] <- tibble(taxon_name = note$taxon_name, verdict = note$verdict, file = notes_file)
  }
}

applied <- bind_rows(applied)
message("Applied ", nrow(applied), " curatorial notes: ",
        paste(names(table(applied$verdict)), table(applied$verdict), collapse = ", "))
# Blank fields written blank, as the workflow writes them, rather than as "", so that the curated list differs from the
# workflow's in its curated fields alone
working[] <- lapply(working, function (column) ifelse(column == "", NA, column))
timedWrite(working, file.path("tabular_data", config$workingList))
cat("Next: Rscript scripts/prepare_excluded_taxa.R, then scripts/prepare_set_aside_taxa.R and scripts/prepare_set_aside.R\n")
