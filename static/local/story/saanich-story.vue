<fluid-import src="../../bioreportr/sfc/bioreportr-storyPage.vue"></fluid-import>
<!-- The story's data files, as its bioreportr.yaml names them - written by src/js/storyBuild.js -->
<fluid-import src="../../story/bioreportr-storyData.vue"></fluid-import>
<!-- The Atlas's filters of records by time period - its filter by locality is a collector filter over another field -->
<fluid-import src="saanich-timePeriodFilter.vue"></fluid-import>
<!-- The iNaturalist panels of the Top Contributions pane -->
<script src="%@imerss/inat-components/dist/standalone.min.js" fluid-client data-fl-scope="global"></script>
<!-- The atlas's panel, tiles and tooltips, and the panes shared with the other bioReportR stories, each rendering its
     section from its own template - see paneComponent in the front matter of content/story/Traces.Rmd, LostPlants.Rmd
     and Protected.Rmd -->
<fluid-import src="../../bioreportr/sfc/bioreportr-atlasPanel.vue"></fluid-import>
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageTraces.vue"></fluid-import>
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageLostPlants.vue"></fluid-import>
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageProtectedAreas.vue"></fluid-import>
<!-- The pane in memory of Harvey Janszen, which frames the areas of his checklists - see content/story/Remembering.Rmd -->
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageRemembering.vue"></fluid-import>
<!-- The rest particular to this story, which builds on the story page's own summaries in story.js -->
<script src="../../bioreportr/js/story.js"></script>
<script src="../js/saanich.js"></script>
<script>
"use strict";

// The story page of the Saanich Peninsula vascular plant report. Its atlas and the panes it shares with the other
// bioReportR stories are layers of the story page defined in static/bioreportr/sfc, given this story's settings here.
// Its paths are relative to the
// story page, served at /story/, whose panes are written by src/js/storyBuild.js into static/story

fluid.registerNamespace("saanich");

// The proportion of the maximum count shown by each cell of the map's grid is scaled by a Weibull distribution, so
// that the few cells with very many observations do not wash out the rest - see the legend
saanich.weibullCount = (x, maxCount) => maxCount < 200 ? x : 1 - Math.exp(-Math.pow(x / 0.012, 0.5));

saanich.inverseWeibullCount = (x, maxCount) => maxCount < 200 ? x : 0.012 * Math.pow(-Math.log(1 - x), 1 / 0.5);

fluid.def("saanich.story", {
    $layers: ["bioreportr.storyPage", "bioreportr.storyData", "bioreportr.atlasPanel", "bioreportr.storyPageTraces", "bioreportr.storyPageLostPlants",
        "bioreportr.storyPageProtectedAreas", "bioreportr.storyPageRemembering"],
    gridResolution: 1000,
    // The regions which may filter the records - a category of protected area, or all the KBAs, is matched through rows
    // of the region index giving each area or KBA the label of its group, see GroupField in scripts/intersectShapes.R
    regionFilterFieldNames: ["BEC", "ProtectedArea", "KBA"],
    // The period of the records, over which the extirpation risk analysis always runs
    recordPeriod: "$compute:saanich.recordPeriod({self}.pkg, {self}.listedPredicates)",
    solowParams: "$compute:saanich.solowParams({self}.recordPeriod)",
    // The columns of the extirpation risk pane's table of taxa - what a searcher needs to choose a plant to look for: what
    // it is, whether it has been seen recently, its extirpation probability, and how many of its records there are and
    // can't be mapped. Its rank, introduction status and evidence are chosen by the filters instead, and its ids are the
    // data's own, so none of those is a column
    // The extirpation probability, the point of the pane, follows the name, so that it is seen in the narrow column
    // without scrolling; the common name, which the plant's panel gives too, comes last
    taxonColumns: [
        {key: "scientificName", label: "Taxon name"},
        {key: "solow_EP", label: "EP"},
        {key: "reportingStatus", label: "Status", formatter: "bioreportr.atlas.formatStatus"},
        {key: "n_obs", label: "Records"},
        {key: "n_unmapped", label: "Unmapped", formatter: "saanich.formatUnmapped"},
        {key: "commonName", label: "Common name"}
    ],
    // In the order in which a search is most often narrowed, each value with the label shown for it. They filter the
    // records on every pane showing filters, as well as the extirpation risk pane's table of taxa
    // The filters shown on each pane, by what each is for - the Atlas, for exploring the flora, shows every filter; the
    // Protected Areas pane, which assesses the checklist's native flora by place, those of its status and concern; and
    // Living Data, for curating records, those which find the records to be corrected, and the taxa kept off the list.
    // A filter not shown on a pane is not applied there - see bioreportr.storyPage.filterShown
    filterPanes: {
        "Status": ["Status", "Protected", "Curation"],
        "Checklist": ["Status", "Curation"],
        "Introduction": ["Status", "Protected", "Curation"],
        "Conservation": ["Status", "Protected"],
        "Evidence": ["Status", "Curation"],
        "Rank": ["Status"],
        "Graminoid": ["Status"],
        "Recorder": ["Status", "Curation"],
        "Locality": ["Status", "Curation"],
        "Time period": ["Status", "Curation"]
    },
    taxaFilterRecords: [
        // The Protected Areas pane assesses the native flora alone, and shows the filter fixed so - see
        // bioreportr-taxonAttributeFilter.vue
        {filterName: "Introduction", fieldName: "introduction_status", fieldValues: ["native", "exotic", "unknown"],
            fieldLabels: ["Native", "Exotic", "Unknown"], paneValues: {Protected: ["native"]}},
        {filterName: "Conservation", fieldName: "provincial_concern", fieldValues: ["concern", "secure"],
            fieldLabels: ["Of concern", "Secure"]},
        // Named apart from the provenance of the taxon panel, which is whether a plant is native or exotic
        {filterName: "Evidence", fieldName: "provenance_status", fieldValues: ["voucher", "no_voucher", "unknown"],
            fieldLabels: ["Vouchered", "Not vouchered", "Unknown"]},
        {filterName: "Rank", fieldName: "infrataxon_status", fieldValues: ["non-infrataxon", "infrataxon"],
            fieldLabels: ["Species", "Subspecies or variety"]},
        {filterName: "Graminoid", fieldName: "graminoid", fieldValues: ["graminoid", "non-graminoid"], valueOf: "hortis.graminoidValue",
            fieldLabels: ["Graminoid", "Other"]}
    ],
    // The columns of the table of records, ordered to bring forward what helps in finding the plant again and in assessing
    // the record - the rest of each record's fields, e.g. its licence or GBIF id, are in the download of the records.
    // This order is deliberately this story's own, serving the search for its "lost" plants, and is not the shared
    // default: bioreportr.storyPage leaves recordColumns empty, for each story to give its own
    recordColumns: [
        {key: "eventDate", label: "Date", formatter: "saanich.formatDate"},
        {key: "taxon_name", label: "Taxon"},
        // Where to look: the place named, its position and how far from it the plant may be, and the elevation
        {key: "locality", label: "Locality"},
        {key: "decimalLatitude", label: "Latitude"},
        {key: "decimalLongitude", label: "Longitude"},
        {key: "coordinateUncertaintyInMeters", label: "Uncertainty (m)"},
        {key: "elevation", label: "Elevation"},
        // Who found it, and the evidence for it - a specimen, an observation or a list - by which it may be checked
        {key: "recordedBy", label: "Recorder"},
        {key: "basisOfRecord", label: "Record type"},
        {key: "collectionCode", label: "Source"},
        {key: "institutionCode", label: "Institution"},
        {key: "catalogNumber", label: "Catalogue no."},
        // Whether it was planted or escaped, by which a find may be weighed
        {key: "establishmentMeans", label: "Establishment"},
        {key: "occurrenceID", label: "Occurrence ID"}
    ],
    // The taxa of the summary with their counts of records with and without coordinates
    summaryTaxa: "$compute:bioreportr.summaryTaxaRows({self}.taxa.allRows)",
    annotatedTaxa: "$compute:saanich.annotateGeoref({self}.summaryTaxa, {self}.pkg)",
    solowTaxa: {
        $component: {
            taxaFilters: {
                $component: {
                    allInput: "{storyPage}.annotatedTaxa"
                }
            }
        }
    },
    // The Atlas's records may also be narrowed by the places named in them and by a span of years, filters placed by the
    // slots of the same names in the story page's filter panel
    // The species of the Community Science pane, which open on the Atlas, are those of the taxon and places of its
    // panels - see paneOverrides below
    inatSpeciesQuery: {place_id: "81137,186747,186948,186945,202523,182730", taxon_id: 211194},
    // The records come from collectors, observers and others alike, so the recorder filter does not call them volunteers
    collectorFilter: {
        $component: {
            placeholder: "Search recorders ..."
        }
    },
    localityFilter: {
        $component: {
            $layers: "hortis.collectorFilter",
            filterName: "Locality",
            fieldName: "locality",
            controlId: "fli-saanich-locality",
            placeholder: "Search localities ...",
            isActive: "$compute:bioreportr.storyPage.filterShown({storyPage}.filterPanes, {self}.filterName, {storyPage}.activePaneKey, {storyPage}.activePane.visibleFilters)"
        }
    },
    timePeriodFilter: {
        $component: {
            $layers: "saanich.timePeriodFilter",
            isActive: "$compute:bioreportr.storyPage.filterShown({storyPage}.filterPanes, {self}.filterName, {storyPage}.activePaneKey, {storyPage}.activePane.visibleFilters)"
        }
    },
    // The Saanich Peninsula's record spans more than 160 years, so the opening timeline's pass is unhurried, and opens on
    // a random year - see bioreportr.traces.pacingDefaults in bioreportr-tracesPane.vue
    traces: {
        $component: {
            pacing: {
                targetMs: 240000
            }
        }
    },
    // Populations are aggregated at 1000 m by default, the third of the radius slider's snap values
    solowRadius: {
        $component: {
            defaultIndex: 2,
            selectedIndex: 2
        }
    },
    // The sources of that history, by the column of the file holding each, oldest first - each with the citation which
    // follows its notes on the cards of the Lost Plants gallery, none for the reviewers, who sign their own notes
    curationHistorySources: [
        // Each with the year and words by which the Atlas names it among the lists before us, and the abbreviation by which
        // a list marks the plants it treated - see bioreportr.atlas.sourcesMarkup and bioreportr.list
        {field: "original", source: "Szczawinski & Harrison", label: "Original account", cite: "Szczawinski & Harrison 1972",
            year: "1972", description: "Flora of the Saanich Peninsula", abbreviation: "FSP"},
        {field: "harvey", source: "Harvey Janszen", label: "Revised account", cite: "Janszen 2021",
            year: "1973–2017", description: "His revision of the Flora", abbreviation: "HJ"},
        {field: "fpnw", source: "Flora of the Pacific Northwest", label: "Remarks", cite: "Flora of the Pacific Northwest",
            year: "2018", description: "Remarks on the peninsula's plants", abbreviation: "FPNW"},
        // Its notes given one by one, each cited to its reviewer, from those written one after another into one field - see
        // curationNotesFile and scripts/prepare_curation_history.R
        {field: "critical", source: "Reviewers", label: "Critical notes", cite: "",
            year: "Today", description: "Critical review of each account", abbreviation: "Rev", oneByOne: true,
            noteLabel: "Critical note"}
    ],
    // The extirpation risk pane opens on whichever species is at the top of its list, with the map fitted to its records
    solowShown: "$compute:bioreportr.storyPage.isActive({self}.activePaneKey, Solow)",
    selectTopSpecies: "$effect:saanich.selectTopSpecies({self}, {self}.solowShown, {self}.loaded, {self}.solowTaxa.taxaTable.displayRows)",
    // true once the extirpation risk pane has been opened on its top species - see saanich.selectTopSpecies
    topSpeciesSelected: {$transient: false},
    // The Download list panel names the story's whole area so, and its files so - see bioreportr-list.vue
    list: {
        $component: {
            areaName: "the whole Saanich Peninsula",
            // The stem of each downloaded checklist's file name - the site's title without its W̱SÁNEĆ, for a plain name
            fileStem: "Flora-of-the-Saanich-Peninsula"
        }
    },
    paneOverrides: {
        Traces: {
            visibleMap: true
        },
        Remembering: {
            visibleMap: true,
            // Harvey's pane frames the areas of his checklists itself - see bioreportr.remembering.frame
            framesItself: true
        },
        Solow: {
            layers: ["reknitr.solowPaneHandler"]
        },
        TopContributions: {
            iNatPanels: [{
                taxon: {
                    id: 211194,
                    str: "Vascular plants"
                },
                // The Saanich Peninsula, as the union of iNaturalist places, which inat-components passes on to
                // iNaturalist as a comma-separated list: Saanich (81137), Central Saanich (186747), North Saanich
                // (186948), Sidney (186945), D'Arcy Island (202523) and Sidney Channel (182730) - a subset of the
                // places of the project "Lost" plants of the Saanich Peninsula, which also spans Greater Victoria
                place: {
                    id: "81137,186747,186948,186945,202523,182730",
                    str: "saanichpeninsula"
                },
                features: [{ // recentObservations
                    desc: "Recent vascular plant observations on the Saanich Peninsula"
                }, { // commonTaxa
                    desc: "Most commonly reported vascular plants on the Saanich Peninsula"
                }, { // favourites
                    desc: "Most favourited vascular plant observations on the Saanich Peninsula"
                }, { // stats
                    desc: "Statistics of vascular plant observations on the Saanich Peninsula"
                }]
            }]
        }
    },
    map: {
        $component: {
            $layers: ["hortis.libreMap.withTiles", "hortis.libreMap.esriTiles"],
            countTransform: "saanich.weibullCount",
            // A selected record hides the grid only while few enough records are in view - see saanich.showMarkers
            showMarkers: "$compute:saanich.showMarkers({self}.gridVisible, {self}.viewportObs.inView, {self}.markerThreshold, {self}.selectedRecord)",
            inverseCountTransform: "saanich.inverseWeibullCount",
            // The grid counts records of every type of evidence, not only observations
            legendMarkup: `$compute:saanich.obsGridLegendMarkup({self}.obsQuantiser.grid, {self}.fillStops, {self}.legendStops,
                {self}.maxObsCountOverride, {self}.inverseCountTransform, {self}.obsQuantiser.longResolution, {self}.obsQuantiser.baseLatitude)`
        }
    }
});
</script>
