# Run the steps of the vascular plant workflow in order, each in an R of its own - see README.md in this folder.
# Run from the project's root: Rscript workflow/run_workflow.R

for (step in c("scripts/apply_curatorial_notes.R", "workflow/scripts/gather_unreviewed_names.R", "workflow/scripts/pool_review_decisions.R",
               "workflow/scripts/write_working_list.R")) {
  message("== ", step)
  status <- system2(file.path(R.home("bin"), "Rscript"), step)
  if (status != 0) {
    stop(step, " failed")
  }
}
