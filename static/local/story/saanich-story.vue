<fluid-import src="../../bioreportr/sfc/bioreportr-storyPage.vue"></fluid-import>
<!-- The story's data files, as its bioreportr.yaml names them - written by src/js/storyBuild.js -->
<fluid-import src="../../story/bioreportr-storyData.vue"></fluid-import>
<!-- The atlas's panel, tiles and tooltips, and the panes shared with the other bioReportR stories, each rendering its
     section from its own template - see paneComponent in the front matter of content/story/Traces.Rmd, LostPlants.Rmd
     and Protected.Rmd -->
<fluid-import src="../../bioreportr/sfc/bioreportr-atlasPanel.vue"></fluid-import>
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageTraces.vue"></fluid-import>
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageLostPlants.vue"></fluid-import>
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageProtectedAreas.vue"></fluid-import>
<!-- The pane in memory of Harvey Janszen, which frames the areas of his checklists - see content/story/Remembering.Rmd -->
<fluid-import src="../../bioreportr/sfc/bioreportr-storyPageRemembering.vue"></fluid-import>
<script>
"use strict";

// The story page of the Saanich Peninsula vascular plant report. Its atlas and the panes it shares with the other
// bioReportR stories are layers of the story page defined in static/bioreportr/sfc, given this story's settings here.
// Its paths are relative to the
// story page, served at /story/, whose panes are written by src/js/storyBuild.js into static/story

fluid.registerNamespace("saanich");

fluid.def("saanich.story", {
    $layers: ["bioreportr.storyPage", "bioreportr.storyData", "bioreportr.atlasPanel", "bioreportr.storyPageTraces", "bioreportr.storyPageLostPlants",
        "bioreportr.storyPageProtectedAreas", "bioreportr.storyPageRemembering"],
    // The species of the Community Science pane, which open on the Atlas, are those of the taxon and places of its
    // panels - see paneOverrides below
    inatSpeciesQuery: {place_id: "81137,186747,186948,186945,202523,182730", taxon_id: 211194},
    // The Saanich Peninsula's record spans more than 160 years, so the opening timeline's pass is unhurried, and opens on
    // a random year - see bioreportr.traces.pacingDefaults in bioreportr-tracesPane.vue
    traces: {
        $component: {
            pacing: {
                targetMs: 240000
            }
        }
    },
    // The sources of the history of the curatorial notes on each taxon, by the column of the file holding each, oldest first - each with the citation which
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
            visibleMap: true,
            // The timeline plays over dimmed satellite imagery - every other pane shares one pale base map
            satellite: true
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
    }
});
</script>
