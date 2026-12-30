# Times `lake build` of a one-query project from R, cold and warm: the
# spike's go/no-go measurement (roadmap Stage 1, design D13).
#
#   Rscript tools/lake-timing.R            # from the package root
#   Rscript tools/lake-timing.R --reps 3   # warm builds repeated
#
# Needs `lake` on the PATH, or in ~/.elan/bin. Writes only under tempdir().
#
# The project is what `proof_check()` will write (design §5.8): a Lake package
# that requires ZuProof, with one generated query and one claim, closed by
# the automatic script. ZuProof is copied without its .lake, so the cold
# build compiles it, and resolves Plausible from GitHub, as a user's first
# proof_check() would.
#
#   cold:  first `lake build`: resolve and clone Plausible, build ZuProof
#          and the query.
#   warm:  the query file edited (a new claim), then `lake build`: what each
#          later proof_check() of a changed query costs.
#   no-op: `lake build` with nothing changed.

args <- commandArgs(trailingOnly = TRUE)
reps <- if (length(args) >= 2L && args[[1L]] == "--reps") as.integer(args[[2L]]) else 3L

if (!file.exists("lean/lakefile.toml")) {
  stop("run from the package root: Rscript tools/lake-timing.R", call. = FALSE)
}
lake <- Sys.which("lake")
if (!nzchar(lake)) {
  lake <- path.expand("~/.elan/bin/lake")
}
if (!file.exists(lake)) {
  stop("no `lake` on the PATH or in ~/.elan/bin", call. = FALSE)
}

root <- file.path(tempdir(), "zuproof-timing")
unlink(root, recursive = TRUE)
dir.create(file.path(root, "zuproof"), recursive = TRUE)

# ZuProof, as a fresh checkout: its sources, no build products.
src <- normalizePath("lean")
files <- list.files(src, recursive = TRUE, all.files = TRUE)
files <- files[!startsWith(files, ".lake/")]
for (f in files) {
  to <- file.path(root, "zuproof", f)
  dir.create(dirname(to), recursive = TRUE, showWarnings = FALSE)
  invisible(file.copy(file.path(src, f), to))
}

# The one-query project.
project <- file.path(root, "query")
dir.create(project)
invisible(file.copy(file.path(src, "lean-toolchain"), project))
writeLines(c(
  'name = "query"',
  'defaultTargets = ["Query"]',
  "",
  "[[require]]",
  'name = "zuproof"',
  'path = "../zuproof"',
  "",
  "[[lean_lib]]",
  'name = "Query"'
), file.path(project, "lakefile.toml"))

query_source <- function(claims) {
  c(
    "-- generated: loss_by_desk, as design §1",
    "import ZuProof",
    "open ZuProof",
    "",
    "structure Positions where",
    "  desk : Option String",
    "  pnl_base : Option Int",
    "  pnl_stress : Option Int",
    "",
    "structure Result where",
    "  desk : Option String",
    "  loss : Option Float",
    "  n : Option Int",
    "",
    "def lossByDesk : Table Positions → Table Result :=",
    "  aggregate (fun r => r.desk) (fun k g =>",
    "    { desk := k, loss := Zt.sumInt32 (g.map (·.pnl_stress)), n := Zt.count g }) ∘",
    '  filter (fun r => Zt.eq r.desk (some "XVA") |>.map (!·))',
    "",
    claims
  )
}
claim_one <- c(
  "theorem one_row_per_desk : ∀ t, ((lossByDesk t).map (·.desk)).Nodup := by",
  "  zuproof_auto [lossByDesk]"
)
claim_two <- c(
  claim_one,
  "",
  "theorem n_at_least_one : ∀ t, ∀ r ∈ lossByDesk t, Zt.ge r.n (some 1) = some true := by",
  "  zuproof_auto [lossByDesk]"
)

build <- function() {
  out <- file.path(root, "build.log")
  time <- system.time(
    status <- system2(lake, "build", stdout = out, stderr = out)
  )[["elapsed"]]
  if (!identical(status, 0L)) {
    cat(readLines(out), sep = "\n")
    stop("lake build failed", call. = FALSE)
  }
  time
}

old <- setwd(project)
on.exit(setwd(old), add = TRUE)

version <- system2(lake, "--version", stdout = TRUE)
writeLines(query_source(claim_one), "Query.lean")
cold <- build()
warm <- numeric()
noop <- numeric()
for (i in seq_len(reps)) {
  writeLines(query_source(if (i %% 2L == 1L) claim_two else claim_one), "Query.lean")
  warm[[i]] <- build()
  noop[[i]] <- build()
}

cat(sprintf("%s\n", version))
cat(sprintf("%s, R %s, %s\n", R.version$platform, getRversion(), format(Sys.time(), "%Y-%m-%d")))
cat(sprintf("cold   %7.1f s  (clone Plausible, build ZuProof and the query)\n", cold))
cat(sprintf("warm   %7.1f s  (query edited; median of %d: %s)\n",
            stats::median(warm), reps, paste(sprintf("%.1f", warm), collapse = ", ")))
cat(sprintf("no-op  %7.1f s  (nothing changed; median of %d)\n", stats::median(noop), reps))
