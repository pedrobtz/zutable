# Running proof_check() in the tests: the Lake project goes into a cache
# directory under the session's tempdir() whose path has a space and, in a
# UTF-8 session, a letter beyond ASCII (roadmap Stage 4), shared by the
# session's tests so that Plausible is fetched once. The project requires
# the ZuProof of this checkout (lean/), so the tests check the model they
# ship with. Needs a toolchain and the package root; skips without either.
local_check_env <- function(env = parent.frame()) {
  skip_if_no_lean()
  # A UTF-8 session where there is one, so the cache's name can be spelled.
  tryCatch(utf8_session(env), skip = function(cnd) NULL)
  lean <- lean_built()
  withr::local_options(zutable.lean_path = lean, .local_envir = env)
  withr::local_envvar(R_USER_CACHE_DIR = check_cache_root(), .local_envir = env)
  withr::defer(claims_clear(), envir = env)
  invisible(lean)
}

check_cache_root <- function() {
  name <- if (isTRUE(l10n_info()[["UTF-8"]])) {
    "zuproof cache \u00e9t\u00e9"
  } else {
    "zuproof cache"
  }
  file.path(tempdir(), name)
}

# A claim object about query `name`, as proof_claim() records it, without the
# registry.
test_claim <- function(expr, description = NULL, name = "q") {
  expr <- substitute(expr)
  claim_new(
    name,
    description %||% claim_text(expr),
    expr,
    parent.frame(),
    NULL
  )
}

# The claims of design D15 decided on rows the oracle knows: for each plan
# of `specs` (a golden set and plan, and the claims, as expressions, about
# its result), a Lean file that decodes each golden case's expected result
# into the plan's translated result rows and prints Lean's `decide` of each
# claim's form on them, beside what claim_eval() gives in R on the same
# result through zutable. A list of `lean` and `r`, each a named logical
# vector, named "<plan> <case> <k>".
claims_decided <- function(dir, specs) {
  schemas <- golden_schemas()
  decls <- character()
  r <- logical()
  keys <- character()
  for (spec in specs) {
    q <- golden_plans[[spec$set]][[spec$plan]]
    schema <- schemas[[spec$set]]
    plan <- zutable::zt_plan(q, schema)
    tr <- lean_translate(plan, spec$plan)
    cls <- lapply(spec$claims, function(e) {
      claim_new(spec$plan, claim_text(e), e, globalenv(), NULL)
    })
    lean <- claims_lean(q, schema, plan, tr, cls, list())
    cases <- Filter(
      function(case) !is.null(case$expected),
      read_golden(golden_path(spec$set, paste0(spec$plan, ".txt")))$cases
    )
    evals <- character()
    for (case in cases) {
      x <- golden_table(case$expected)
      for (k in seq_along(cls)) {
        key <- sprintf("%s %s %d", spec$plan, case$table, k)
        keys <- c(keys, key)
        r[[key]] <- claim_eval(cls[[k]], x)
        evals <- c(
          evals,
          sprintf(
            paste0(
              "#eval IO.println (\"#claim %s \" ++ match ZuProof.RSource.decode",
              " %s (%s) with | .ok rows => toString (decide (claim%d rows))",
              " | .error e => \"ERROR \" ++ e)"
            ),
            key,
            tr$result$struct,
            lean_gtable(case$expected),
            k
          )
        )
      }
    }
    decls <- c(
      decls,
      tr$decls,
      "",
      sprintf("namespace %s", tr$namespace),
      unlist(lapply(seq_along(lean$claims), function(k) {
        c(
          sprintf(
            "abbrev claim%d (res : ZuProof.Table %s) : Prop :=",
            k,
            tr$result$struct
          ),
          paste0("  ", lean$claims[[k]]$form),
          ""
        )
      })),
      evals,
      sprintf("end %s", tr$namespace),
      ""
    )
  }
  out <- lean_run(
    dir,
    c(
      "import ZuProof",
      "",
      "set_option linter.unusedVariables false",
      "",
      "namespace Decided",
      "",
      decls,
      "end Decided"
    )
  )
  lines <- grep("^#claim ", out$output, value = TRUE)
  values <- sub("^.* ", "", lines)
  lean <- stats::setNames(
    ifelse(values == "true", TRUE, ifelse(values == "false", FALSE, NA)),
    substring(sub(" [^ ]*$", "", lines), 8L)
  )
  list(status = out$status, output = out$output, lean = lean, r = r[keys])
}

claims_text_fixture <- function() {
  s <- zutable::schema(g = string, v = int32, f = not_null(bool))
  q <- function(x) x[f, .(s = max(v / 2L), n = count()), by = g]
  plan <- zutable::zt_plan(q, s)
  tr <- lean_translate(plan, "by_g")
  claims <- list(
    test_claim(!anyDuplicated(g), "one row per g", "by_g"),
    test_claim(all(n >= 1L), "every group has a row", "by_g"),
    test_claim(any(n + 1L > 2L), "some group has two rows", "by_g"),
    test_claim(all_unique(g, n), "\u00e9t\u00e9 \"keys\" -/", "by_g")
  )
  lean <- claims_lean(q, s, plan, tr, claims, list(test_claim(all(!is.na(g)))))
  check_files(tr, lean, "Qfixture", 123L, 4567L)
}

# The marker lines of ZuProof.Sample.report, as Lean printed them.
plausible_output <- function(table) {
  c(
    "#zuproof false 3 2",
    "#zuproof var",
    paste0("t1 := ", table[[1L]]),
    table[-1L],
    "#zuproof var",
    "guard: true = true",
    "#zuproof var",
    "issue: true \u2192 false does not hold",
    "#zuproof end"
  )
}

# The axioms of `theorem` (in the query's namespace) in proof_check()'s
# project, as Lean.collectAxioms finds them, importing the query's module
# `file`, or `module`: the oracle of the report's list (test-axioms.R,
# test-lean-as.R, test-proofs.R).
project_axioms <- function(report, file, theorem, module = NULL) {
  mod <- lean_module(report$query)
  text <- c(
    sprintf("import %s", module %||% sprintf("Checks.%s.%s", mod, file)),
    "open Lean Elab Command in",
    "#eval show CommandElabM Unit from do",
    sprintf(
      "  for a in (\u2190 liftCoreM (Lean.collectAxioms `%s.%s)) do",
      report$query,
      theorem
    ),
    "    IO.println s!\"#axiom {a}\""
  )
  path <- file.path(report$project, "Oracle.lean")
  write_utf8(text, path)
  withr::defer(unlink(path))
  out <- lake_run(report$toolchain, report$project, c("lean", "Oracle.lean"))
  expect_identical(out$status, 0L)
  sub("^#axiom ", "", grep("^#axiom ", out$output, value = TRUE))
}

# The input of test-same.R's single-table queries.
same_schema <- function() {
  zutable::schema(g = string, v = int32, z = float64)
}
