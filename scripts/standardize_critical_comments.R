library(dplyr)
library(stringr)

source("scripts/utils.R")
source("scripts/project.R")

# Rewrite the critical comments of checklist-catalogue-alignment-workflow's lists in a standard form, so that each note
# may be read, and added to, clearly: the notes its reviewers wrote one after another into the one cell, each signed in
# its own way - "(TL)", "TL", "- TL", or not at all - are split as scripts/prepare_curation_history.R splits them, and
# written back into the same cell a note to a line, each closed by the initials of those who signed it in parentheses:
#   Garden escapee? (EM)
#   I've seen it along the side of Interurban Rd... (JM)
# A note signed by no one is written unsigned, rather than credited to anyone by guesswork. Nothing else is changed:
# each note keeps its words, the glosses of abbreviations and the compilers' instructions among them, and every other
# column of the lists is written back as it was. New notes should be added as a line of their own, closed by the
# reviewer's initials in parentheses, the reviewer added to project$curation$reviewers if they are new.
# Rewrites the lists named as list and workingListOrig in bioreportr-prep.yaml in place, and checks that splitting them
# again gives back the same notes. Then run scripts/apply_curatorial_notes.R and scripts/prepare_curation_history.R.

settings <- project$curation
source("scripts/curation_notes.R")
column <- settings$history[[settings$splitField]][1]
reviewed_column <- settings$history[[settings$reviewedBy]][1]

# Read as text by readr, which undoes the doubling of the quotes within a field - see scripts/apply_curatorial_notes.R
read_text <- function (file) {
  as.data.frame(readr::read_csv(file, col_types = readr::cols(.default = readr::col_character()), na = character(),
                                trim_ws = FALSE, progress = FALSE))
}

# Write a list back in the style in which it was written, so that only the cells rewritten differ: that of R's write.csv,
# every field of a column of text quoted and a missing value written NA, if its header is quoted - as the workflow
# writes its ultimate list - or else that of timedWrite, a field quoted only where needed and a blank one left blank,
# with the same ending to the file
write_as_before <- function (rows, path) {
  before <- readBin(path, "raw", file.size(path))
  ends_with_newline <- tail(before, 1) == as.raw(10)
  if (before[1] == as.raw(34)) {
    guessed <- readr::read_csv(path, guess_max = 1e6, progress = FALSE, show_col_types = FALSE)
    bare <- vapply(guessed, function (values) is.numeric(values) || is.logical(values), logical(1))
    quote <- function (values, bare) ifelse(values == "NA", "NA",
      if (bare) values else paste0("\"", gsub("\"", "\"\"", values, fixed = TRUE), "\""))
    lines <- c(paste0("\"", names(rows), "\"", collapse = ","), do.call(paste, c(Map(quote, rows, bare), sep = ",")))
    text <- paste0(paste(lines, collapse = "\n"), if (ends_with_newline) "\n" else "")
  } else {
    rows[] <- lapply(rows, function (values) ifelse(values == "", NA, values))
    temp <- tempfile(fileext = ".csv")
    timedWrite(rows, temp)
    text <- readChar(temp, file.size(temp), useBytes = TRUE)
    if (!ends_with_newline) text <- sub("\r?\n$", "", text)
  }
  writeChar(text, path, eos = NULL, useBytes = TRUE)
  message("Written ", nrow(rows), " rows to ", path)
}

# A cell in the standard form
standardize <- function (text, reviewed) {
  notes <- split_cell(text, reviewed)
  signature <- ifelse(notes$attribution == "signed", paste0(" (", notes$initials, ")"), "")
  paste0(notes$comment, signature, collapse = "\n")
}

# The notes of a cell as compared - their words, and who signed them
signed_notes <- function (text, reviewed) {
  notes <- split_cell(text, reviewed)
  paste(notes$comment, ifelse(notes$attribution == "signed", notes$initials, ""), sep = " | ")
}

for (file in c(config$list, config$workingListOrig)) {
  path <- file.path("tabular_data", file)
  rows <- read_text(path)
  text <- rows[[column]]
  reviewed <- rows[[reviewed_column]]
  todo <- which(str_trim(text) != "")
  standard <- text
  standard[todo] <- vapply(todo, function (i) standardize(text[i], reviewed[i]), character(1))
  # Splitting the standard form again must give back the same notes, signed by the same reviewers
  mismatched <- todo[!vapply(todo, function (i)
    identical(signed_notes(text[i], reviewed[i]), signed_notes(standard[i], reviewed[i])), logical(1))]
  if (length(mismatched)) {
    stop("The standard form of ", length(mismatched), " cells of ", file, " splits differently, e.g. ",
         rows[[settings$nameColumn]][mismatched[1]], ": ", standard[mismatched[1]])
  }
  message(file, ": rewrote ", sum(standard != text), " of ", length(todo), " cells of ", column)
  rows[[column]] <- standard
  write_as_before(rows, path)
}
