#' Check the claims about a query in Lean
#'
#' `check()` translates the query `q` into Lean, as [lean_source()] does,
#' states each claim recorded about it with [claim()] as a Lean theorem, and
#' reports how far each one got:
#'
#' * **proven**: zuproof's automatic script, a fixed sequence of Lean
#'   tactics, proved it for every input table of the schema (tier 1). The
#'   report lists the axioms the proof rests on beyond Lean's own, as
#'   Lean's `#print axioms` prints them;
#' * **tested**: the script could not prove it, and Plausible, Lean's
#'   random tester, found no counterexample among `tests` random tables
#'   (tier 2). A tested claim is never reported as proven;
#' * **false**: Plausible found an input table on which the claim fails.
#'   The report shows it as a data frame, and `check()` runs it through
#'   `zutable` to confirm that `zutable` also gives a result on which the
#'   claim fails;
#' * **unknown**: Plausible found too few random tables that meet the
#'   claim's hypotheses (NOT NULL columns, [assume()]).
#'
#' @section What runs where:
#' `check()` writes a Lake project, Lean's build system, into
#' `tools::R_user_dir("zuproof", "cache")`, with the query, the claims and
#' one file per proof attempt and per test, and runs `lake` there. The
#' project depends on zuproof's Lean model, `ZuProof`, and on Plausible,
#' which the first `check()` downloads and builds: a minute or so, once.
#' Later checks build only what changed.
#'
#' It needs a Lean toolchain: see [install_elan()] for where it looks, and
#' for how to install one. Without one it stops with an error of class
#' `zuproof_toolchain_error`; [lean_source()] needs none.
#'
#' The option `zuproof.lean_path` (or the environment variable
#' `ZUPROOF_LEAN_PATH`), the `lean` directory of a copy of zuproof's
#' repository, makes the project use that copy of `ZuProof` rather than
#' the one zuproof's release pins.
#'
#' @section float64:
#' A claim on a query that computes a `float64` is tried twice. First on
#' Lean's `Float`, which is `zutable`'s double: a claim that does not look
#' at `float64` values (one row per key) is proven there with no axiom.
#' Then on the query's exact reading, the same formula over exact
#' rationals, its `float64` inputs read through the axiom
#' `ZuProof.float64_exact`, which the report lists. Such a proof covers the
#' formula, not rounding, `NaN` or the infinities, which the random tables
#' test. The exact reading has no `sqrt()`, `exp()`, `log()` or `^`, nor a
#' constant that is not finite: a claim that needs one is not proven, the
#' report says why, and it is tested.
#'
#' @section Random tables:
#' Each column's values come from a small set, so that a table of a few
#' rows already has `NA`s, duplicate keys, ties and groups a `where`
#' empties; a NOT NULL column has no `NA`. A counterexample is shrunk to
#' fewer rows before it is reported. A claim is tested on the query as
#' `zutable` runs it: an input on which `zutable` raises a value error (an
#' `int32` overflow) has no result, and no claim fails on it. A proof is
#' about the query's exact result, which is `zutable`'s wherever `zutable`
#' gives one.
#'
#' @inheritParams lean_source
#' @param tests The number of random tables Plausible tries on a claim the
#'   script does not prove: a whole number from 1.
#' @param seed The seed of Plausible's random tables: a whole number from 0,
#'   or `NULL` for one drawn from R's random number generator. The report
#'   records it.
#' @return A report, of class `zuproof_report`, which prints the claims and
#'   their status: a list of `query`, the query's name; `status`, each
#'   claim's status named by its description; `claims`, per claim its
#'   `description`, `claim`, `status`, the Lean `statement`; for a proven
#'   claim its `reading` (`"float"` or `"exact"`) and `axioms`, the axioms
#'   the proof rests on as Lean's `#print axioms` lists them; for a claim
#'   with no exact reading, `refused`, the condition saying why; and for a
#'   false claim its `counterexample` (a data frame, or a list of them
#'   named by input for a query of several inputs) and `replay` (whether
#'   `zutable`'s result on it violates the claim); `assumptions`; `seed`;
#'   `tests`; and `project`, the Lake project's directory.
#' @seealso [claim()] and [assume()] to state what to check.
#' @export
#' @examples
#' \dontrun{
#' library(zutable)
#' by_desk <- function(positions) {
#'   positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
#' }
#' claim(by_desk, "one row per desk", !anyDuplicated(desk))
#' claim(by_desk, "every desk has a position", all(n >= 1L))
#' check(by_desk, schema(desk = string, pnl = int32))
#' }
check <- function(q, schema, tests = 100L, seed = NULL) {
  call <- sys.call()
  name <- query_name(substitute(q), call)
  tests <- check_whole(tests, "tests", 1, call)
  if (!is.null(seed)) {
    seed <- check_whole(seed, "seed", 0, call)
  }
  plan <- lean_plan(q, schema, call)
  tr <- lean_translate(plan, name)
  entry <- claims_of(name)
  lean <- claims_lean(q, schema, plan, tr, entry$claims, entry$assumptions)
  if (lean$float64 && is.null(tr$exact) && is.null(tr$exact_refusal)) {
    # A claim computes a float64 the query does not: the query's exact
    # reading, for the claim's.
    tr <- lean_translate(plan, name, exact = TRUE)
    lean <- claims_lean(q, schema, plan, tr, entry$claims, entry$assumptions)
  }
  tc <- lean_toolchain_or_stop(call)
  if (is.null(seed)) {
    seed <- sample.int(.Machine$integer.max, 1L)
  }
  project <- check_project()
  mod <- lean_module(name)
  files <- check_files(tr, lean, mod, tests, seed)
  dir <- file.path(project, "Checks", mod)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  stale <- setdiff(list.files(dir, pattern = "[.]lean$"), names(files))
  unlink(file.path(dir, stale))
  for (f in names(files)) {
    write_utf8(files[[f]], file.path(dir, f))
  }
  module <- function(f) paste("Checks", mod, sub("[.]lean$", "", f), sep = ".")
  log <- list()
  lake <- function(args) {
    res <- lake_run(tc, project, args)
    log[[length(log) + 1L]] <<- list(args = args, status = res$status)
    res
  }
  built <- lake(c("build", module("Claims.lean")))
  if (!identical(built$status, 0L)) {
    zuproof_abort(
      "lean",
      paste(
        c(
          "Lean could not build the query and its claims; this is a bug in",
          "zuproof's translation, please report it:",
          utils::tail(built$output, 40L)
        ),
        collapse = "\n"
      ),
      output = built$output,
      status = built$status,
      .call = call
    )
  }
  results <- lapply(seq_along(lean$claims), function(i) {
    cl <- lean$claims[[i]]
    out <- list(
      description = cl$claim$description,
      claim = cl$claim$text,
      status = NA_character_,
      statement = cl$statement
    )
    # Tier 1 on Float, then on the exact reading (design §5.5, D16).
    proof <- lake(c("build", module(sprintf("Proof%d.lean", i))))
    if (identical(proof$status, 0L)) {
      out$status <- "proven"
      out$reading <- "float"
      out$axioms <- axioms_read(proof$output, sprintf("claim%d_holds", i))
      return(out)
    }
    if (!is.null(cl$exact)) {
      proof <- lake(c("build", module(sprintf("Exact%d.lean", i))))
      if (identical(proof$status, 0L)) {
        out$status <- "proven"
        out$reading <- "exact"
        out$axioms <- axioms_read(
          proof$output,
          sprintf("claim%d_exact_holds", i)
        )
        return(out)
      }
    }
    # No exact reading: the reason, on this claim alone (D20).
    out$refused <- cl$exact_refusal
    test <- lake(c(
      "lean",
      paste("Checks", mod, sprintf("Test%d.lean", i), sep = "/")
    ))
    found <- check_read_test(test$output, i, tr)
    out$status <- found$status
    if (identical(found$status, "false")) {
      out$counterexample <- found$counterexample
      out$replay <- check_replay(q, schema, tr, found$counterexample, cl$claim)
    }
    out
  })
  status <- vapply(results, `[[`, "", "status")
  names(status) <- vapply(results, `[[`, "", "description")
  structure(
    list(
      query = name,
      status = status,
      claims = results,
      assumptions = vapply(entry$assumptions, `[[`, "", "text"),
      seed = seed,
      tests = tests,
      project = project,
      toolchain = tc,
      log = log
    ),
    class = "zuproof_report"
  )
}

# A whole number from `lo` up to .Machine$integer.max, as an integer.
check_whole <- function(x, what, lo, call) {
  ok <- is.numeric(x) &&
    !is.object(x) &&
    length(x) == 1L &&
    !is.na(x) &&
    is.finite(x) &&
    x == trunc(x) &&
    x >= lo &&
    x <= .Machine$integer.max
  if (!ok) {
    zuproof_abort(
      "type",
      sprintf(
        "`%s` is one whole number from %d to %d",
        what,
        as.integer(lo),
        .Machine$integer.max
      ),
      .call = call
    )
  }
  as.integer(x)
}

# Writes `text` to `path` as UTF-8 bytes, whatever the session's encoding.
write_utf8 <- function(text, path) {
  con <- file(path, "wb")
  on.exit(close(con))
  writeBin(charToRaw(enc2utf8(paste(text, collapse = "\n"))), con)
}

# The Lake project check() writes its files into (design §5.8): a package
# that requires ZuProof, with one library, Checks. Returns its directory.
check_project <- function() {
  dir <- file.path(zuproof_cache(), "project")
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  lakefile <- lean_lakefile()
  path <- file.path(dir, "lakefile.toml")
  old <- if (file.exists(path)) readBin(path, "raw", file.size(path))
  if (!identical(old, charToRaw(enc2utf8(lakefile)))) {
    # A new source for ZuProof: Lake resolves the dependencies again.
    unlink(file.path(dir, "lake-manifest.json"))
    write_utf8(lakefile, path)
  }
  write_utf8(paste0(lean_toolchain_pin, "\n"), file.path(dir, "lean-toolchain"))
  dir
}

# Where the project gets ZuProof: a local copy (option zuproof.lean_path,
# or ZUPROOF_LEAN_PATH), else zuproof's repository at the revision this
# release pins.
zuproof_lean_git <- "https://github.com/pedrobtz/zuproof"
zuproof_lean_rev <- "main"

lean_lakefile <- function() {
  path <- getOption("zuproof.lean_path")
  if (
    !is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)
  ) {
    path <- Sys.getenv("ZUPROOF_LEAN_PATH")
  }
  source <- if (nzchar(path)) {
    sprintf(
      "path = %s",
      toml_string(normalizePath(path, winslash = "/", mustWork = FALSE))
    )
  } else {
    c(
      sprintf("git = %s", toml_string(zuproof_lean_git)),
      sprintf("rev = %s", toml_string(zuproof_lean_rev)),
      "subDir = \"lean\""
    )
  }
  paste0(
    paste(
      c(
        "# Written by zuproof's check(). Do not edit.",
        "name = \"zuproof_checks\"",
        "",
        "[[require]]",
        "name = \"zuproof\"",
        source,
        "",
        "[[lean_lib]]",
        "name = \"Checks\"",
        "globs = [\"Checks.+\"]"
      ),
      collapse = "\n"
    ),
    "\n"
  )
}

# A TOML basic string: UTF-8, with `"`, `\` and control characters escaped.
toml_string <- function(x) {
  x <- enc2utf8(x)
  x <- gsub("\\", "\\\\", x, fixed = TRUE)
  x <- gsub("\"", "\\\"", x, fixed = TRUE)
  cps <- utf8ToInt(x)
  ctrl <- cps < 32L | cps == 127L
  if (any(ctrl)) {
    parts <- vapply(
      cps,
      function(c) {
        if (c < 32L || c == 127L) sprintf("\\u%04X", c) else intToUtf8(c)
      },
      ""
    )
    x <- paste(parts, collapse = "")
  }
  paste0("\"", x, "\"")
}

# The Lean module directory of a query's files: `Q` and the first 12 hex
# digits of the MD5 of its name, which any name maps to, case-insensitive
# file systems included.
lean_module <- function(name) {
  tmp <- tempfile()
  on.exit(unlink(tmp))
  writeBin(charToRaw(enc2utf8(name)), tmp)
  paste0("Q", substr(unname(tools::md5sum(tmp)), 1L, 12L))
}

# The files of a query's check: Query.lean (lean_source()'s file),
# Claims.lean (the claims and their tests), and per claim ProofN.lean (the
# theorem, closed by the automatic script), ExactN.lean (the same on the
# exact reading, where the claim has one) and TestN.lean (Plausible). A
# proof file prints its theorem's axioms (`#print axioms`), outside the
# namespace, so Lean prints its full name.
check_files <- function(tr, lean, mod, tests, seed) {
  ns <- tr$namespace
  imp <- function(f) sprintf("import Checks.%s.%s", mod, f)
  head <- function(what, f) {
    c(
      sprintf(
        "-- Generated by zuproof's check(): %s of `%s`. Do not edit.",
        what,
        lean_comment(tr$query)
      ),
      imp(f),
      "",
      "set_option linter.unusedVariables false",
      "",
      sprintf("namespace %s", ns),
      ""
    )
  }
  files <- list(`Query.lean` = lean_file(tr))
  args <- paste(lean$args, collapse = " ")
  hyps <- if (length(lean$hyps)) {
    paste(sprintf("(%s)", lean$hyps), collapse = " \u2227\n  ")
  } else {
    "True"
  }
  claims <- character()
  for (i in seq_along(lean$claims)) {
    cl <- lean$claims[[i]]
    claims <- c(
      claims,
      sprintf(
        "/-- Claim %d, %s: `%s`, on a result `res`. -/",
        i,
        lean_comment(cl$claim$description),
        lean_comment(cl$claim$text)
      ),
      sprintf(
        "abbrev claim%d (res : ZuProof.Table %s) : Prop :=",
        i,
        tr$result$struct
      ),
      paste0("  ", cl$form),
      "",
      sprintf(
        "/-- Claim %d on the result zutable gives: true where it gives none. -/",
        i
      ),
      sprintf("def test%d %s : Bool :=", i, paste(lean$params, collapse = " ")),
      sprintf("  match run %s with", args),
      sprintf("  | .ok res => decide (claim%d res)", i),
      "  | .error _ => true",
      ""
    )
  }
  exact <- character()
  if (!is.null(lean$exact)) {
    exact <- c(
      "/-- The inputs the claims are about, on the exact reading. -/",
      sprintf(
        "abbrev exactInputs %s : Prop :=",
        paste(lean$exact$params, collapse = " ")
      ),
      paste0(
        "  ",
        if (length(lean$exact$hyps)) {
          paste(sprintf("(%s)", lean$exact$hyps), collapse = " \u2227\n  ")
        } else {
          "True"
        }
      ),
      ""
    )
    for (i in seq_along(lean$claims)) {
      cl <- lean$claims[[i]]
      if (is.null(cl$exact)) {
        next
      }
      exact <- c(
        exact,
        sprintf("/-- Claim %d on a result `res` of the exact reading. -/", i),
        sprintf(
          "abbrev exactClaim%d (res : ZuProof.Table %s) : Prop :=",
          i,
          tr$exact$result$struct
        ),
        paste0("  ", cl$exact$form),
        ""
      )
    }
  }
  files[["Claims.lean"]] <- c(
    head("the claims", "Query"),
    "/-- The inputs the claims are about: NOT NULL columns hold no NA, and",
    "the assumptions hold. -/",
    sprintf("abbrev inputs %s : Prop :=", paste(lean$params, collapse = " ")),
    paste0("  ", hyps),
    "",
    claims,
    exact,
    unlist(lapply(tr$inputs, check_arbitrary)),
    sprintf("end %s", ns),
    ""
  )
  for (i in seq_along(lean$claims)) {
    cl <- lean$claims[[i]]
    files[[sprintf("Proof%d.lean", i)]] <- c(
      head(sprintf("claim %d", i), "Claims"),
      sprintf(
        "/-- Claim %d, %s: `%s`, for every input. -/",
        i,
        lean_comment(cl$claim$description),
        lean_comment(cl$claim$text)
      ),
      sprintf("theorem claim%d_holds :", i),
      paste0("    ", cl$statement, " := by"),
      "  zuproof_auto [query]",
      "",
      "/-- The theorem states the claim. -/",
      sprintf(
        "example : \u2200 %s, %s := claim%d_holds",
        paste(lean$params, collapse = " "),
        paste(
          c(sprintf("(%s)", lean$hyps), sprintf("claim%d (query %s)", i, args)),
          collapse = " \u2192 "
        ),
        i
      ),
      "",
      sprintf("end %s", ns),
      "",
      sprintf("#print axioms %s.claim%d_holds", ns, i),
      ""
    )
    if (!is.null(cl$exact)) {
      files[[sprintf("Exact%d.lean", i)]] <- check_exact_file(
        head(sprintf("claim %d, on the exact reading", i), "Claims"),
        tr,
        lean,
        cl,
        i
      )
    }
    binders <- paste0(
      vapply(
        seq_along(tr$inputs),
        function(k) {
          sprintf(
            "Plausible.NamedBinder \"%s\" (\u2200 %s : ZuProof.Sample %s,",
            lean$args[[k]],
            lean$args[[k]],
            tr$inputs[[k]]$struct
          )
        },
        ""
      ),
      collapse = " "
    )
    rows <- paste(paste0(lean$args, ".rows"), collapse = " ")
    files[[sprintf("Test%d.lean", i)]] <- c(
      head(sprintf("claim %d, tested", i), "Claims"),
      sprintf(
        "#eval ZuProof.Sample.report \"%d\" <| Plausible.Testable.checkIO",
        i
      ),
      sprintf(
        paste0(
          "  (%s Plausible.NamedBinder \"inputs\" (decide (inputs %s) = true",
          " \u2192 test%d %s = true)%s)"
        ),
        binders,
        rows,
        i,
        rows,
        strrep(")", length(tr$inputs))
      ),
      sprintf(
        "  { numInst := %d, maxSize := 30, randomSeed := some %d, quiet := true }",
        tests,
        seed
      ),
      "",
      sprintf("end %s", ns),
      ""
    )
  }
  lapply(files, function(x) paste0(paste(x, collapse = "\n"), "\n"))
}

# ExactN.lean: claim `i` proven on the exact reading for every input of
# it, then on every input of the query read exactly, through the
# `exactRow<n>` maps and so `ZuProof.float64_exact` (design D16), whose
# axioms Lean prints.
check_exact_file <- function(head, tr, lean, cl, i) {
  ns <- tr$namespace
  mapped <- sprintf("(%s.map %s)", lean$args, tr$exact$maps)
  # The hypotheses, `h`, a conjunction: h.1, h.2.1, ..., as keys are.
  n <- length(lean$exact$hyps)
  hs <- paste0(
    " ",
    sub("^k", "h", vapply(seq_len(n), lean_key_access, "", n = n)),
    collapse = ""
  )
  c(
    head,
    sprintf(
      "/-- Claim %d, %s: `%s`, for every input of the exact reading. -/",
      i,
      lean_comment(cl$claim$description),
      lean_comment(cl$claim$text)
    ),
    sprintf("theorem claim%d_exact_all :", i),
    paste0("    ", cl$exact$statement, " := by"),
    "  zuproof_auto [Exact.query]",
    "",
    sprintf(
      "/-- Claim %d for every input, its float64 read exactly. -/",
      i
    ),
    sprintf(
      "theorem claim%d_exact_holds : \u2200 %s, exactInputs %s \u2192",
      i,
      paste(lean$params, collapse = " "),
      paste(mapped, collapse = " ")
    ),
    sprintf(
      "    exactClaim%d (Exact.query %s) :=",
      i,
      paste(mapped, collapse = " ")
    ),
    sprintf(
      "  fun %s %s => claim%d_exact_all %s%s",
      paste(lean$args, collapse = " "),
      if (n) "h" else "_",
      i,
      paste(mapped, collapse = " "),
      hs
    ),
    "",
    sprintf("end %s", ns),
    "",
    sprintf("#print axioms %s.claim%d_exact_holds", ns, i),
    ""
  )
}

# Plausible's instances for an input row structure: each column drawn by
# ZuProof.Sample's generator for its type, NA only where it is nullable.
check_arbitrary <- function(row) {
  types <- unname(row$types)
  nullable <- unname(row$nullable)
  vars <- paste0("c", seq_along(types))
  c(
    sprintf("instance : Plausible.Arbitrary %s where", row$struct),
    "  arbitrary := do",
    sprintf(
      "    let %s <- ZuProof.Sample.%s %s",
      vars,
      types,
      ifelse(nullable, "true", "false")
    ),
    sprintf(
      "    pure (%s)",
      paste(c(paste0(row$struct, ".mk"), vars), collapse = " ")
    ),
    "",
    sprintf("instance : Plausible.Shrinkable %s where", row$struct),
    "  shrink _ := []",
    ""
  )
}

# What Plausible printed for claim `i` (ZuProof.Sample.report): list(status)
# and, for a false claim, the counterexample, a data frame of the input (a
# list of them, named by input, for a query of several inputs).
check_read_test <- function(output, i, tr) {
  marker <- sprintf("^#zuproof (tested|gaveup|false) %d( |$)", i)
  at <- grep(marker, output)
  if (length(at) != 1L) {
    zuproof_abort(
      "lean",
      paste(
        c(
          sprintf("Lean did not report on testing claim %d:", i),
          utils::tail(output, 40L)
        ),
        collapse = "\n"
      ),
      output = output
    )
  }
  status <- strsplit(output[[at]], " ", fixed = TRUE)[[1L]][[2L]]
  status <- switch(
    status,
    tested = "tested",
    gaveup = "unknown",
    false = "false"
  )
  if (!identical(status, "false")) {
    return(list(status = status))
  }
  end <- which(output == "#zuproof end")
  end <- end[end > at]
  if (!length(end)) {
    zuproof_abort("lean", "Lean's counterexample has no end", output = output)
  }
  body <- output[seq.int(at + 1L, end[[1L]] - 1L)]
  starts <- which(body == "#zuproof var")
  vars <- lapply(seq_along(starts), function(k) {
    to <- if (k < length(starts)) starts[[k + 1L]] - 1L else length(body)
    body[seq.int(starts[[k]] + 1L, to)]
  })
  tables <- list()
  for (k in seq_along(tr$inputs)) {
    row <- tr$inputs[[k]]
    prefix <- sprintf("t%d := ", row$id)
    hit <- Filter(function(v) length(v) && startsWith(v[[1L]], prefix), vars)
    if (length(hit) != 1L) {
      zuproof_abort(
        "lean",
        sprintf("Lean's counterexample has no table t%d", row$id),
        output = output
      )
    }
    text <- hit[[1L]]
    text[[1L]] <- substring(text[[1L]], nchar(prefix) + 1L)
    text <- paste(text, collapse = "\n")
    tables[[length(tables) + 1L]] <- rsource_table(
      rsource_read(text),
      row,
      text
    )
  }
  names(tables) <- vapply(tr$inputs, `[[`, "", "name")
  list(
    status = status,
    counterexample = if (length(tables) == 1L) tables[[1L]] else tables
  )
}

# Runs a counterexample through zutable (the round trip of design §5.5):
# list(violated, error). `violated` is TRUE when zutable's result on it
# fails the claim; `error` holds zutable's value error when it gives none.
check_replay <- function(q, schema, tr, counterexample, cl) {
  inputs <- if (is.data.frame(counterexample)) {
    stats::setNames(list(counterexample), tr$inputs[[1L]]$name)
  } else {
    counterexample
  }
  schemas <- if (inherits(schema, "zutable_schema")) {
    stats::setNames(list(schema), names(inputs))
  } else {
    schema
  }
  args <- names(formals(q))
  tables <- lapply(args, function(a) {
    zutable::as_zutable(inputs[[a]], schema = schemas[[a]])
  })
  res <- tryCatch(do.call(q, tables), zutable_value_error = function(e) e)
  if (inherits(res, "error")) {
    return(list(violated = FALSE, error = conditionMessage(res)))
  }
  list(violated = !claim_eval(cl, res), error = NULL)
}

#' @export
print.zuproof_report <- function(x, ...) {
  cat(x$query, "\n", sep = "")
  if (!length(x$claims)) {
    cat("  no claims: state them with claim()\n")
    return(invisible(x))
  }
  width <- max(nchar(vapply(x$claims, `[[`, "", "description"), type = "width"))
  for (cl in x$claims) {
    pad <- strrep(" ", width - nchar(cl$description, type = "width"))
    detail <- switch(
      cl$status,
      proven = "proven",
      tested = sprintf(
        "tested: no counterexample in %d random tables",
        x$tests
      ),
      false = "false",
      unknown = sprintf(
        "unknown: too few of %d random tables met the assumptions",
        x$tests
      ),
      cl$status
    )
    cat("  ", cl$description, pad, "   ", detail, "\n", sep = "")
    if (identical(cl$status, "proven") && !is.null(cl$axioms)) {
      beyond <- axioms_beyond_lean(cl$axioms)
      cat("    axioms: ", axioms_describe(beyond), "\n", sep = "")
      if (
        identical(cl$reading, "exact") &&
          !"ZuProof.float64_exact" %in% beyond
      ) {
        # Proven on the exact reading of float64 the query computes, not
        # reads: what float64_exact's gloss would say.
        cat("    exact reading: ", axioms_gloss[[1L]], "\n", sep = "")
      }
    }
    if (!is.null(cl$refused)) {
      cat("    no proof: ", conditionMessage(cl$refused), "\n", sep = "")
    }
    if (identical(cl$status, "false")) {
      ce <- cl$counterexample
      several <- !is.data.frame(ce)
      if (!several) {
        ce <- list(ce)
      }
      for (k in seq_along(ce)) {
        cat(
          "    counterexample",
          if (several) sprintf(" (input `%s`)", names(ce)[[k]]),
          ":\n",
          sep = ""
        )
        lines <- if (nrow(ce[[k]])) {
          utils::capture.output(print(ce[[k]], row.names = FALSE))
        } else {
          sprintf(
            "no rows (columns %s)",
            paste(names(ce[[k]]), collapse = ", ")
          )
        }
        cat(paste0("      ", lines), sep = "\n")
      }
      if (!isTRUE(cl$replay$violated)) {
        cat(
          "    zutable does not fail the claim on it: zuproof's model and",
          "zutable disagree; please report it\n"
        )
      }
    }
  }
  if (length(x$assumptions)) {
    cat("  assuming: ", paste(x$assumptions, collapse = "; "), "\n", sep = "")
  }
  invisible(x)
}
