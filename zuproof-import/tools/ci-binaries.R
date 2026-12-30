# pre-install for the R-devel Linux legs (r-actions README, "pre-install"):
# those legs install the Suggests from source, because no repository they
# use has R-devel binaries for Linux. duckdb, the DuckDB oracle's engine
# (design §7), takes about 45 minutes to build that way, and the rest of
# the Suggests took most of clang23's four minutes on the Stage 1 pull
# request. cran.r-universe.dev builds Linux binaries of CRAN's releases for
# the r-hub images' distro; this installs the Suggests from there, for this
# R or the previous minor, before the dependency install, which then keeps
# them (pak, upgrade = FALSE). A package with no binary there is left to
# the ordinary install. If a binary does not load, requireNamespace() fails
# and the DuckDB tests skip on that leg; they run on every R-release leg.
if (R.version$status != "Under development (unstable)" ||
    Sys.info()[["sysname"]] != "Linux") {
  quit(save = "no")
}
os <- readLines("/etc/os-release")
codename <- sub(".*=", "", grep("^VERSION_CODENAME=", os, value = TRUE))
if (!length(codename) || !nzchar(codename)) {
  quit(save = "no")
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
  utils::install.packages(pkgs, repos = repo)
  quit(save = "no")
}
cat("no R-devel binaries for", codename, "; the dependency install builds them\n")
