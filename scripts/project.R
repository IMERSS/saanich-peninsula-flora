# The settings, beyond its data files named in bioreportr.yaml and bioreportr-prep.yaml, of the W̱SÁNEĆ/Saanich Peninsula project read by the shared scripts of the bioReportR framework, such as
# scripts/intersectShapes.R and scripts/Protected_map_mapbox.R. This file is the project's own, and is not copied by
# copyFrameworkOut.sh

# The project's data files: those its story page reads, named in bioreportr.yaml, and those which only prepare them,
# named in bioreportr-prep.yaml
config <- c(yaml::read_yaml("bioreportr.yaml")$data, yaml::read_yaml("bioreportr-prep.yaml")$data)

project <- list(
  # The source catalogue, whose records are labelled with the regions they fall in
  obsFile = file.path("tabular_data", config$catalogue),
  # The index of the shapes the records are intersected with - see spatial_data/vectors
  shapeIndexFile = file.path("tabular_data", config$shapeIndex),
  # The observations which scripts/fetch_inaturalist.R fetches from iNaturalist: those within the peninsula's boundary updated since the export
  # which the catalogue was made from, of 10 November 2026, and those already held of the plants kept off the checklist, which come from an
  # older one. taxon is the iNaturalist id of the vascular plants, and file the name of the download in big_data
  inaturalist = list(queries = list(list(swlat = 48.30, swlng = -123.61, nelat = 48.73, nelng = -123.19, updated_since = "2026-11-01")),
    boundary = "spatial_data/vectors/Saanich.geojson", taxon = 211194, file = "Saanich_iNaturalist",
    held = function () {
      records <- read.csv(file.path("tabular_data", config$catalogue), colClasses = "character", na.strings = NULL)
      kept_off <- records$checklist != "listed" & grepl("inaturalist", records$occurrenceID)
      unique(sub(".*/", "", records$occurrenceID[kept_off]))
    }),
  # The records which scripts/fetch_gbif.R fetches from GBIF: those within the peninsula's boundary, and those which name the place
  gbif = list(boundary = "spatial_data/vectors/Saanich.geojson", place = "Saanich", country = "CA", taxon = 7707728, file = "Saanich_GBIF",
    # Labels of places across Saanich Inlet, and of others which GBIF or the herbarium puts here by error
    elsewhere = "(?i)McCurdy|Malahat|Mill Bay|Verdier Point|Sheepshanks|Churchill District|Fossil hill|Salt ?spring Island|^(Aleredeclores, )?Capital$|^Court Al|Howie's Island"),
  # How scripts/consolidate_records.R pools the sources: the name of its files, the form of a position given by a curator, and the terms kept beyond
  # those which every project has. There is no taxon key, since the records came with the names of the lists of checklist-catalogue-alignment-workflow
  consolidation = list(name = "Saanich_Peninsula", taxonKeys = character(), position = "^48(\\.\\d+)?, ?-123(\\.\\d+)?$",
    alsoKept = c("collectionCode", "license", "rightsHolder", "dateIdentified", "typeStatus", "associatedReferences")),
  # What workflow/run_workflow.R runs of this project's own, beside the steps which every project has
  workflow = list(
    # Sorts what was fetched since into what is new and what has changed
    sources = list("workflow/scripts/sort_fetched_records.R"),
    # The verdicts of curators reviewing outside the workflow, and the names which were never reviewed
    keys = list("scripts/apply_curatorial_notes.R", "workflow/scripts/gather_unreviewed_names.R"),
    # What the review of checklist-catalogue-alignment-workflow, which this one began from, knew of each name
    reviewed_before = function () {
      described <- c("common_name", "family", "introduction_status", "confidence", "regionally_confirmed", "per_needs_id", "n_total", "n_research_grade",
                     "n_preserved_specimen", "first_record_date", "last_record_date")
      flags <- c("is_doubtful", "is_persisting_or_waif", "is_planted")
      reviewed <- timedReadText(file.path("tabular_data", config$workingList))
      listed <- timedReadText(file.path("tabular_data", config$list))
      never <- timedReadText(config$unreviewedNames)
      dplyr::bind_rows(reviewed[c("taxon_name", described, flags, "review_status")],
                       cbind(listed[!listed$taxon_name %in% reviewed$taxon_name, c("taxon_name", described)], review_status = "complete")) |>
        dplyr::mutate(n_need_id = as.character(round(as.numeric(per_needs_id) / 100 * as.numeric(n_total)))) |>
        dplyr::rename(scientificName = taxon_name, vernacularName = common_name, n_specimens = n_preserved_specimen) |> dplyr::select(-per_needs_id) |>
        dplyr::bind_rows(dplyr::transmute(never, scientificName, vernacularName = commonName, family, n_total = n_records, n_research_grade, n_specimens, n_need_id,
                                          first_record_date, last_record_date, review_status = "never reviewed")) |>
        dplyr::distinct(scientificName, .keep_all = TRUE)
    }),
  # What scripts/update_records.R runs to bring the site up to date, after workflow/run_workflow.R: the steps which prepare its data, in order,
  # and the panes whose text or maps follow it. prepare_excluded_taxa.R runs again once prepare_set_aside_taxa.R has given its taxa their ids
  update = list(
    steps = c(
      "scripts/prepare_excluded_taxa.R", "scripts/prepare_set_aside_taxa.R", "scripts/prepare_excluded_taxa.R",
      "scripts/prepare_curation_history.R", "scripts/prepare_summary_final.R", "scripts/prepare_set_aside.R",
      "scripts/assign_reporting_status.R", "scripts/intersectShapes.R", "scripts/apply_record_annotations.R",
      "scripts/assign_conservation_status.R", "scripts/assign_accepted_names.R", "scripts/assign_reporting_status.R",
      "scripts/assign_conservation_status.R", "scripts/prepare_curation_history.R", "scripts/write_penultimate_list.R",
      "workflow/scripts/check_site.R"),
    panes = c("Traces", "Status", "LostPlants", "Solow", "TopContributions", "Protected")),
  # The summary of the catalogue's taxa
  summaryFile = file.path("tabular_data", config$summary),
  # The settings of the curation history and of the taxa kept off the checklist, read by scripts/prepare_curation_history.R
  # and scripts/prepare_excluded_taxa.R, from the lists of checklist-catalogue-alignment-workflow
  # The lost plants found again, read by scripts/prepare_rediscovered.R: the iNaturalist project of the search for them,
  # whose taxa are the plants counted as lost when it began, and the date from which an observation counts as a find
  lostPlants = list(
    inatProject = "lost-plants-of-the-saanich-peninsula",
    foundSince = "2025-01-01"
  ),
  curation = list(
    # The region as the review list names it
    region = "the Saanich Peninsula",
    # The columns of the lists naming each taxon, and giving its iNaturalist id
    nameColumn = "taxon_name",
    idColumn = "link_taxon_id",
    # Each field of the history, as curationHistorySources in saanich-story.vue names it, from the first of its columns
    # holding a note - Harvey Janszen's own inscription of the account, or, where he made none, his account as
    # transcribed - with who has reviewed the taxon
    history = list(
      original = "original_comment",
      harvey = c("revised_comment", "HJ_comment"),
      fpnw = "FPNW_comment",
      critical = "critical_comments",
      reviewedBy = "reviewed_by"
    ),
    # The fields in which reviewers may sign with their initials in parentheses, e.g. "(TL)", which are spelled out.
    # Initials outside such signatures are left as written, e.g. those by which Harvey Janszen names collectors,
    # "FL Finnerty Cove 1993"
    expandInitials = c("original", "harvey", "fpnw", "critical"),
    reviewedBy = "reviewedBy",
    # The reviewers who sign the notes with their initials. Other signatures, e.g. of a collection, are kept as written
    reviewers = c(
      TL = "Terry Ludwar",
      EM = "Emma Menchions",
      JM = "James Miskelly",
      AS = "Andrew Simon",
      MF = "Matt Fairbarns",
      DG = "David Giblin",
      FL = "Frank Lomer",
      HJ = "Harvey Janszen",
      # Reviewers known so far by their initials alone - to be given their names
      RAM = "Randal Adam Martin",
      IC = "Ian Cruickshank",
      KM = "Kristen Miskelly",
      AJW = "Alexander J. Wright",
      AW = "Alexander J. Wright",
      PD = "Peter Dunwiddie",
      HR = "Hans Roemer",
      MD = "Marta Donovan",
      # Known by these initials alone, by which their notes are cited until they are given their name
      AM = "AM"
    ),
    # An automatic review, credited to its reviewer by name as their own reviews are
    automatic = c("Automatic (EM)" = "EM"),
    # The field whose notes reviewers have added one after another to a single cell, each signed with their initials,
    # which scripts/prepare_curation_history.R splits into notes of their own, written as curationNotes of
    # bioreportr.yaml, so that each is cited to its author. A note signed by no one is credited to the taxon's one
    # reviewer, if it has only one, or else to `unattributed`
    splitField = "critical",
    unattributed = "Reviewers",
    # The kinds of note other than assessments, each by the pattern its text matches, which the story page may leave out
    # of the history it shows - see hiddenNoteKinds in bioreportr-storyPageCuration.vue:
    #   gloss   - the expansion of an abbreviation, and nothing more - no second sentence, e.g.
    #             "Note: FSP = Flora of the Saanich Peninsula", but not "TCB = T.C. Brayshaw. Should be a period after 1978"
    #   working  - a note of the review's own progress, e.g. "Will ask Frank", "Run by Frank"
    #   fragment - a note without a word, e.g. a lone "?"
    noteKinds = c(
      gloss = "^(Note:\\s*)?\\(?[A-Z][A-Za-z.&-]{0,10}\\)?\\s*=\\s*(?:(?![a-z0-9]{2,}\\.\\s+\\S)[^;=]){1,120}$",
      working = "^(Will ask|Ask|Run by|Check with|To check|EM check)\\b[^.]{0,60}\\.?$",
      fragment = "^([^A-Za-z]*|\\w+,)$"
    ),
    # The flags of the working list by which curators exclude a taxon, each with the label shown for it
    flags = c(is_doubtful = "doubtful", is_persisting_or_waif = "persisting or waif", is_planted = "planted")
  ),
  # The settings of the map of Harvey Janszen's checklists in the pane in memory of him, read by
  # scripts/Janszen_checklists_mapbox.R: the checklist area picked out as the project's own
  janszen = list(
    highlight = "Saanich"
  ),
  # The settings of the Protected Areas pane's map and summaries, read by scripts/Protected_map_mapbox.R
  protected = list(
    # The categories of protected area, in order of precedence, coloured from the site's own: its blue, sand and
    # purple, softened greens and teal, set on the dark satellite base
    palette = data.frame(
      category = c("National park reserve", "Ecological reserve", "Provincial park", "Migratory bird sanctuary",
                   "Regional park", "Water supply area", "Private conservation land"),
      color = c("#5a96d2", "#decb90", "#8cc084", "#9fd0e0", "#4fae98", "#7c86c9", "#a593d8")
    ),
    # Each category in the plural, as it opens a sentence
    categoryPlural = c("National park reserve" = "The national park reserve", "Ecological reserve" = "Ecological reserves",
      "Provincial park" = "Provincial parks", "Migratory bird sanctuary" = "Migratory bird sanctuaries",
      "Regional park" = "Regional parks", "Water supply area" = "Water supply areas",
      "Private conservation land" = "Private conservation lands"),
    # The peninsula's boundary, framing the study area
    boundary = function () sf::st_read("spatial_data/vectors/Saanich.geojson", quiet = TRUE),
    view = list(lon = -123.4015, lat = 48.510, zoom = 9),
    # The wording of the summaries, where it is not the default - see default.text in scripts/Protected_map_mapbox.R
    text = list(
      overview = function (v) str_glue("Based on our current knowledge, {v$stats$protected.percent} percent of the ",
        "{v$stats$species} native vascular plant species known to the peninsula have been reported within its ",
        "protected and conserved areas, from national park reserve and ecological reserves to regional parks and lands ",
        "held by conservancies. The other {v$stats$unprotected} have so far been recorded only outside them."),
      kbas = function (v) str_glue("Key Biodiversity Areas mark the places that matter most for the persistence of species and ",
        "ecosystems. The peninsula's Garry oak meadows, rocky headlands and islets hold {v$published} published Key ",
        "Biodiversity Areas, most of them identified for their threatened plants, and {v$proposed} more are proposed. ",
        "Together the published KBAs hold {v$percent(v$stats$kba)} percent of the native plant diversity known to the ",
        "peninsula: {v$stats$kba} of its {v$stats$species} native vascular plant species have been ",
        "reported within them.")
    )
  )
)
