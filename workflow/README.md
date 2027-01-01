# The vascular plant workflow

From the sources of the Saanich Peninsula's vascular plant records to the list of every name reported, with the decision on it. The steps are those of the
general framework, the same in every project, and `run_workflow.R` says what each does. The sources, the keys, the decisions and the settings are this
project's own, and no other project reads them.

Run it from the project's root:

```bash
Rscript workflow/run_workflow.R
```

| File | What it holds |
|---|---|
| `scripts/sort_fetched_records.R` | Step 1: compares the records last fetched from iNaturalist and GBIF with those which the project has - see below |
| `scripts/write_one_DwC_file_per_source.R` | Step 1: writes the Darwin Core file of each source - see below |
| `../scripts/consolidate_records.R` | Step 2, shared: pools those files, and applies the decisions on single records |
| `../scripts/apply_curatorial_notes.R` | Step 3: applies the verdicts of curators reviewing outside the workflow to the working list they were given |
| `scripts/gather_unreviewed_names.R` | Step 3: gathers the names of the penultimate catalogue, and of the records fetched since, which were never reviewed. Without that catalogue, a file of `big_data` which is not checked in, it keeps those gathered before |
| `scripts/pool_review_decisions.R` | Step 3: pools the decisions. Its head says which files they come from |
| `../scripts/write_working_list.R` | Step 4, shared: writes the working list from the key and the pooled records |
| `scripts/check_site.R` | Run once the site's data are prepared: checks that they follow the working list |
| `keys/record_decisions.csv` | Kept by hand: decisions on single records, by their ID: rename, reject, planted, not planted, move, redate, questionable or note |
| `keys/record_decisions_applied.csv` | Written by the workflow: what each of those changed, or why it was not applied |
| `synthesized/` | Written by the workflow: the pooled records, in two files, those of taxa on the checklist and all others. Not checked in, being too large for GitHub. **The site's records are taken from them** |
| `keys/common_review_key.csv` | Written by the workflow: every decision and note, one row each. `keptIn` names the file in which to change it |
| `working_list/Saanich_Tracheophyta_working_list.csv` | Written by the workflow: every name, its decision, and where it goes. **The site takes from it which taxa are on the checklist, excluded or under review** |
| `working_list/Saanich_Tracheophyta_unreviewed_names.csv` | Written by the workflow: the names never reviewed, each described by its records |
| `keys/BC_non_established_plants.csv` | E-Flora BC's list of the plants not established in the province. Any on the checklist or under review is asked of. To keep one, give the reason in `Kept.On.Checklist` |
| `scripts/digitize_Szczawinski_Harrison_1972.R` | Run separately: writes the Darwin Core dataset of the flora of 1972 - see below |
| `records/raw/` | The sources as received |
| `records/digitized/DarwinCore/` | The records of each source, as Darwin Core, one file for each, in the format of the general framework. |
| `records/digitized/DarwinCore_sources.csv` | Written by the workflow: what each of those was made from, and how many rows were read and left out |
| `records/digitized/records_left_out.csv` | Written by the workflow: each record of the penultimate catalogue, or fetched since, which the site doesn't have, and why, but for the observations not of research grade, which are only counted |
| `records/digitized/source_name_corrections.csv` | Kept by hand: the faults of scanning in a transcription, by its entry, and what was printed |
| `keys/source_precedence.csv` | Kept by hand: which source keeps a specimen that several have, the lowest rank first |
| `keys/duplicate_decisions.csv` | Kept by hand: the curators' decisions on whether two records are of one specimen, which come before every rule |
| `records/digitized/duplicate_records.csv` | Written by `scripts/write_one_DwC_file_per_source.R`: every copy eliminated, and the record kept |
| `records/digitized/possible_duplicates.csv` | Written by the same: records which look alike, but are kept |

No file written by the workflow is to be edited by hand.

## The sources

Every source of records has a file of its own in `records/digitized/DarwinCore/`, as in every project of the general framework, whatever route its
records came by: the specimens of a herbarium are all in that herbarium's file, whether from GBIF, a consortium or the reviewers' list. The records came to this
project together, in the catalogues of `checklist-catalogue-alignment-workflow`. `scripts/write_one_DwC_file_per_source.R` takes the records which the site has, those of the
penultimate catalogue of any taxon put aside since, and those fetched since, and divides them among their sources. The site's records are then taken from what
`../scripts/consolidate_records.R` pools of them, by `../scripts/prepare_set_aside.R`.

The flora of 1972 is one of the sources. It is a list, so its entries are not sightings, and are not among the site's records: it is named in `sourceLists` of
`../bioreportr-prep.yaml`. The gatherings which the reviewers cite from it, each with a collector and year, are, and are in
`Szczawinski_Harrison_1972_gatherings_DwC.csv`.

## Duplicates

A specimen counts once. `scripts/write_one_DwC_file_per_source.R` eliminates the copies of it by the rules of `../scripts/deduplicate_records.R`,
part of the general framework. The record which the herbarium itself publishes on GBIF is kept, before a DNA barcode's copy, that of
the Consortium of Pacific Northwest Herbaria, and the first and last records cited on the reviewers' list. Records are matched by ID, or by the number
of the specimen with the same genus or year, even where the date or name differs. Those alike in collector and day alone, or of the same number but
another collector and year, are kept, and listed as possible duplicates.

The herbarium's record keeps its own date, if it has one. Its name gives way to the one on the reviewers' list where that cites the copy, unless only the
herbarium's is on the checklist, or the list cites both, and stays in `previousIdentifications`. Where `sameTaxon` or `sameDate` is FALSE in `duplicate_records.csv`, the copies
disagreed.

The copies are removed from the files of their sources, so a decision that one is `different` made afterwards needs those files from before, in git.

The rules by which names, origins and conservation statuses are settled, and the evidence for a name scored, are the same in every project: see
`notes/curatorial-rules.md`. The working list's `confidence`, `regionally_confirmed` and `to_review` follow them.

## Bringing the records up to date

`Rscript scripts/update_records.R`, run from the project's root, does it all: it fetches the records into `big_data/`, which is not checked in, runs this workflow, prepares and builds
the site, and ends with a report of what there is to look at. The steps which prepare the site are listed, in order, in `update` in `../scripts/project.R`. The workflow takes the latest download there, and sorts every record fetched into those already represented, those identified anew since, which are updated, and those which are new,
by the rules of `../notes/curatorial-rules.md`, 22 to 26. `records/digitized/fetched_records_sorted.csv` counts them, and `records/digitized/identification_changes.csv`
lists each identification which changed. Names never decided on go under review. Here the catalogue itself is made elsewhere,
so `scripts/sort_fetched_records.R` keeps what is new or changed in a file beside it, `fetchedRecords` in `../bioreportr-prep.yaml`, which `scripts/write_one_DwC_file_per_source.R` divides among the
sources. Keep a copy of that file: it is not checked in, and it is only ever added to. An observation of a plant on the checklist is added once it is of research grade.

## The review list

The names of the Saanich Peninsula are reviewed in a Google Sheet, made by Emma Menchions' workflow, which is the one list for reviewers to
fill in. The site has it as it was on 2026-08-20, as the working list named in `../bioreportr-prep.yaml`, with the curatorial notes received
since. It is not linked to the sheet, so what was changed there later is not yet here.

To bring the sheet up to date, `../scripts/write_penultimate_list.R` writes `working_list/Saanich_Tracheophyta_penultimate_list.csv`, the same list in
the same columns, with the names, records, origins and conservation statuses as they now are, and beside it
`Saanich_Tracheophyta_penultimate_list_changes.csv`, each cell which differs from the sheet of 2026-08-20. The sheet may have been edited since, so
change those cells alone. It runs whenever the site's summary is prepared. Neither file is in this repository.

`../scripts/write_review_list.R` and `../scripts/collect_review_answers.R`, shared between the projects, write and read the review lists of
projects without such a sheet, and are not run here. Any answers in `keys/review_sheet_answered.csv` would be followed.
The list and the answers are not in this repository, which is public: what is made from them has the reviewers' decisions, without their
initials or comments. Keep a copy of both, since without the answers the next run would lose the decisions they hold.

## The flora of 1972

`records/digitized/DarwinCore/Szczawinski_Harrison_1972_DwC.csv` holds Szczawinski & Harrison's *Flora of the Saanich Peninsula*, one
record for each of its 1,032 entries:

- 979 are identified by `original_comment` of the working list, which holds the published accounts, as a member of the working group
  assigned them on revisiting every annotation. Harvey Janszen's annotations, which update them, are not used.
- The other 53 are in the transcription of 2019, `records/raw/Copy_of_OldSaanichFlora.csv`, but not in `original_comment`. Their
  `identificationRemarks` say so. `records/digitized/Szczawinski_Harrison_1972_added.csv`, kept by hand, gives the current name of each,
  from the working list or iNaturalist's taxonomy, and the reason for it.
- `occurrenceRemarks` is the published account and nothing else. Where a taxon unites several entries, or `original_comment` is cut
  short, the text is that of the transcription.
- `verbatimIdentification` is the name printed, from that transcription, with its asterisk if the flora marks the plant as introduced;
  `scientificName` is the present name for it, and `taxonID` the iNaturalist id which the site uses. The transcription lacks a page of the Cruciferae, *Camelina* to *Draba*,
  so its 15 entries have no printed name.
- `catalogNumber` ends in the entry's number in the transcription; those 15 follow its last.
- `records/digitized/Szczawinski_Harrison_1972_matches.csv`, kept by hand, matches the entries which can't be matched by their account.

An entry reports what the flora lists, not always what its authors saw: many accounts end "specimen not examined". Libraries date the
flora to 1972 or 1973; the project cites it as 1972. The account of *Festuca myuros* cites a collection of 1974, later than either, so its
year is to be checked against the book.

## Changing a decision

On a single record: add a row to `keys/record_decisions.csv`, with its ID and name, the action, the reason, who decided it and the date, and run
`Rscript scripts/update_records.R no-fetch`.

On a taxon: add the verdict to a file of curatorial notes, one of those named as `curatorialNotes` in `bioreportr-prep.yaml` - see
`scripts/apply_curatorial_notes.R` for its columns - and run the workflow. `check_site.R` then lists what the site has yet to
follow. `Rscript scripts/update_records.R no-fetch` then prepares and builds the site. It leaves out only the first of the steps below, which is
needed when the checklist itself changes:

1. Only if a taxon of the ultimate list has left the checklist, or returned to it: `prepare_summary.R` and
   `prepare_summary_final.R`. For one which has returned, run `prepare_obs.R` too, which needs the ultimate catalogue in
   `big_data`, to bring back its records. `assignBNames.js`, between the first two, is needed only once the ultimate list gains or
   renames a taxon, and `prepare_summary_final.R` stops if so
2. `prepare_excluded_taxa.R`, `prepare_set_aside_taxa.R`, `prepare_excluded_taxa.R` once more if that gave a taxon an id, and
   `prepare_curation_history.R`
3. `prepare_set_aside.R`, `assign_reporting_status.R`, `intersectShapes.R`, `apply_record_annotations.R`,
   `assign_conservation_status.R` and `assign_accepted_names.R`, then `prepare_curation_history.R` once more
4. If what is on the checklist has changed, knit the panes which count it: `Status.Rmd`, `TopContributions.Rmd` and `Protected.Rmd`
5. `R/build.R`, or RStudio's *Build Website*

A species which the lists have merged by error into another is restored by the same steps: put its row back in the ultimate list, take the pair out
of `taxon-swaps.csv`, add a signed verdict on each to the curatorial notes, and name the pair as `separated` in `bioreportr-prep.yaml`, by which
`scripts/write_one_DwC_file_per_source.R` gives it back its records.

## What is not yet joined to it

- **The names of the records are still normalized by `checklist-catalogue-alignment-workflow`**, whose ultimate list and
  working list are the input here. The site still takes from them what describes a taxon: its statuses, synonyms and the
  naturalists' accounts of it.
- The records annotated as planted by the place where they are, those of `tabular_data/record-annotations.csv`, are found in the site's data.
- The counts and dates of a name of which no record was pooled, and every score of confidence given there, are that workflow's.
