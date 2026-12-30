# pre-install for the R-devel Linux legs (r-actions README, "pre-install"):
# those legs install the Suggests from source, because no repository they
# use has R-devel binaries for Linux. duckdb, in Suggests as the
# vocabulary's oracle (design section 14) and the proofs' DuckDB oracle
# (design-proof.md section 7), takes about 45 minutes to build that way.
# cran.r-universe.dev builds Linux binaries of CRAN's releases for the
# r-hub images' distro; this installs the Suggests from there, for this R
# or the previous minor, which R-devel loads in practice, before the
# dependency install, which then keeps them (pak, upgrade = FALSE). A
# package with no binary there is left to the ordinary install. If a
# binary does not load, requireNamespace() fails and the DuckDB tests skip
# on that leg; they run on every R-release leg. Never build duckdb from
# source here. 2026-11-17: r-universe served only the source tarball under
# bin/linux for duckdb, so this found nothing and the dependency install
# built it; the sanitizers caller allows 90 minutes for that cold build.
# Joined from zuproof's copy, which also takes the other Suggests
# (2026-12-30).
if (R.version$status != "Under development (unstable)" ||
    Sys.info()[["sysname"]] != "Linux") {
  quit(save = "no")
}
os <- readLines("/etc/os-release")
codename <- sub(".*=", "", grep("^VERSION_CODENAME=", os, value = TRUE))
if (!length(codename) || !nzchar(codename)) {
  quit(save = "no")
}
# Since r-actions v1.59.0 the container jobs that cache their dependencies
# install them into ~/r-actions-deps (R_LIBS), set only after this command
# runs, and pak counts what is installed there alone: a binary in the user
# library was ignored, and duckdb built from source for 40 minutes on
# clang23 and 89 on clang-asan (2026-12-30, pedrobtz/r-actions#182). So
# install into that library too; a job without it never reads it.
libs <- .libPaths()[[1]]
if (nzchar(Sys.getenv("R_ACTIONS_WORKFLOW"))) {
  cached <- file.path(Sys.getenv("HOME"), "r-actions-deps")
  dir.create(cached, recursive = TRUE, showWarnings = FALSE)
  libs <- c(libs, cached)
}
wanted <- c("duckdb", "DBI", "testthat", "withr", "knitr", "rmarkdown")
major <- as.integer(R.version$major)
minor <- as.integer(sub("[.].*", "", R.version$minor))
for (m in c(minor, minor - 1L)) {
  repo <- sprintf(
    "https://cran.r-universe.dev/bin/linux/%s-%s/%d.%d/",
    codename, R.version$arch, major, m
  )
  ap <- tryCatch(
    utils::available.packages(repos = repo, fields = "Built"),
    error = function(e) NULL
  )
  if (is.null(ap)) next
  built <- ap[intersect(wanted, rownames(ap)), "Built"]
  pkgs <- names(built)[!is.na(built) & startsWith(built, "R ")]
  if (!length(pkgs)) next
  cat("binaries from", repo, ":", paste(pkgs, collapse = ", "), "\n")
  for (lib in libs) utils::install.packages(pkgs, repos = repo, lib = lib)
  quit(save = "no")
}
cat("no R-devel binaries for", codename, "; the dependency install builds them\n")
