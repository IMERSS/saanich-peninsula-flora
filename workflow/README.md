# The vascular plant workflow

The decisions of the curators of the Saanich Peninsula's vascular plants, pooled into one key, and the working list made from it: every
name reported, with the decision on it. Both tables have the format of Galiano Island's workflow, which `scripts/review_key.R`,
shared between the projects, defines and checks. How each project's review is made remains its own.

Run it from the project's root:

```bash
Rscript workflow/run_workflow.R
```

| File | What it holds |
|---|---|
| `../scripts/apply_curatorial_notes.R` | Runs first: applies the verdicts of curators reviewing outside the workflow to the working list |
| `scripts/gather_unreviewed_names.R` | Gathers the names of the penultimate catalogue which were never reviewed. Without that catalogue, a file of `big_data` which is not checked in, it keeps those gathered before |
| `scripts/pool_review_decisions.R` | Pools the decisions. Its head says which files they come from |
| `scripts/write_working_list.R` | Writes the working list from the key |
| `scripts/check_site.R` | Run separately: checks that the site's present data follow the working list |
| `keys/common_review_key.csv` | Written by the workflow: every decision and note, one row each. `keptIn` names the file in which to change it |
| `working_list/Saanich_Tracheophyta_working_list.csv` | Written by the workflow: every name, its decision, and where it goes. **The site takes from it which taxa are on the checklist, excluded or under review** |
| `working_list/Saanich_Tracheophyta_unreviewed_names.csv` | Written by the workflow: the names never reviewed, each described by its records |
| `keys/BC_non_established_plants.csv` | E-Flora BC's list of the plants not established in the province. Any on the checklist or under review is asked of. To keep one, give the reason in `Kept.On.Checklist` |
| `scripts/digitize_Szczawinski_Harrison_1972.R` | Run separately: writes the Darwin Core dataset of the flora of 1972 - see below |
| `records/raw/` | The sources as received |
| `records/digitized/DarwinCore/` | The records of each digitized source, as Darwin Core, in the format of Galiano Island's workflow |
| `records/digitized/DarwinCore_sources.csv` | Written by the workflow: what each of those was made from, and how many rows were read and left out |
| `records/digitized/source_name_corrections.csv` | Kept by hand: the faults of scanning in a transcription, by its entry, and what was printed |

No file written by the workflow is to be edited by hand.

The rules by which names, origins and conservation statuses are settled, and the evidence for a name scored, are the same in every project: see
`notes/curatorial-rules.md`. The working list's `confidence`, `regionally_confirmed` and `to_review` follow them.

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

Add the verdict to a file of curatorial notes, one of those named as `curatorialNotes` in `bioreportr-prep.yaml` - see
`scripts/apply_curatorial_notes.R` for its columns - and run the workflow. `check_site.R` then lists what the site has yet to
follow. Prepare the site's data again with these scripts of `scripts/`, in order:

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

## What is not yet joined to it

- **The records are still gathered and their names normalized by `checklist-catalogue-alignment-workflow`**, whose ultimate list and
  working list are the input here. The site's records don't yet include those of `records/digitized/DarwinCore/`. The site still takes from them what describes a taxon: its statuses, synonyms and the
  naturalists' accounts of it.
- The records annotated, e.g. as planted, are read from the site's data. They bear on single records, not on what is on the checklist.
- The counts of sources, cultivated records and records set aside are blank, since that workflow doesn't keep them.
