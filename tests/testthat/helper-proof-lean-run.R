# Running translated Lean from the tests (test-translate-lean.R): a Lean
# file elaborated by `lake env lean` inside the package's Lake project,
# lean/, so it imports ZuProof and the golden writer (Golden.Write) as built
# there. Needs a Lean toolchain (skip_if_no_lean()) and the package root
# above the tests; the tests skip without either.

# lean/, built: ZuProof and Golden, which the files import.
lean_built <- function() {
  skip_if_no_lean()
  dir <- normalizePath(root_file("lean"))
  out <- lean_lake(dir, c("build", "ZuProof", "Golden"))
  if (!identical(out$status, 0L)) {
    stop(
      "lake build failed:\n",
      paste(out$output, collapse = "\n"),
      call. = FALSE
    )
  }
  dir
}

# Runs lake with `args` in `dir`, as proof_check() runs it (lake_run(): the
# toolchain zuproof's lookup finds): list(status, output), stdout and
# stderr.
lean_lake <- function(dir, args) {
  tc <- lean_toolchain()
  if (is.null(tc)) {
    testthat::skip("no Lean toolchain (`lake`) found")
  }
  lake_run(tc, dir, args)
}

# Elaborates the Lean source `text` (lines, UTF-8) as a file of the project
# `dir`: list(status, output), what Lean printed (#eval output, errors).
lean_run <- function(dir, text) {
  text <- enc2utf8(text)
  path <- withr::local_tempfile(fileext = ".lean")
  con <- file(path, "wb")
  on.exit(close(con))
  writeLines(text, con, useBytes = TRUE)
  close(con)
  on.exit()
  lean_lake(dir, c("env", "lean", path))
}

# Several lean_source() files as one: the first's header, the others
# without their imports and options.
lean_join_sources <- function(sources) {
  lines <- unlist(lapply(seq_along(sources), function(i) {
    l <- strsplit(sources[[i]], "\n", fixed = TRUE)[[1L]]
    if (i > 1L) {
      l <- l[!startsWith(l, "import ") & !startsWith(l, "set_option ")]
    }
    l
  }))
  enc2utf8(lines)
}

# A golden table (list(types, nullable, columns)) as a Golden.GTable term,
# each value written by the translator's lean_cell().
lean_gtable <- function(spec) {
  names <- names(spec$types)
  columns <- sprintf(
    "{ name := %s, ty := .%s, nullable := %s }",
    vapply(names, lean_string, "", USE.NAMES = FALSE),
    unname(spec$types),
    ifelse(unlist(spec$nullable[names]), "true", "false")
  )
  n <- if (length(names)) length(spec$columns[[1L]]) else 0L
  rows <- vapply(
    seq_len(n),
    function(i) {
      cells <- vapply(
        names,
        function(nm) lean_cell(spec$columns[[nm]][i], spec$types[[nm]]),
        ""
      )
      paste0("[", paste(cells, collapse = ", "), "]")
    },
    ""
  )
  sprintf(
    "{ columns := [%s], rows := [%s] }",
    paste(columns, collapse = ", "),
    paste(rows, collapse = ",\n    ")
  )
}

# A Lean file that translates each plan of `plans` (named functions of
# `schema`: one schema, or for plans of two inputs a list of schemas named
# by argument) and prints, for each, the golden file of its `run` on the
# inputs `cases_of(name)` gives (golden cases: table, input). Equal input
# tables are written once. `post`, given each plan's Lean lines and its
# translation, may rewrite the lines (a level-1 r() node's axiom given a
# definition, test-lean-as.R).
lean_harness <- function(plans, schema, cases_of, post = NULL) {
  tables <- character()
  decls <- character()
  evals <- character()
  table_ref <- function(spec) {
    lit <- lean_gtable(spec)
    id <- match(lit, tables)
    if (is.na(id)) {
      tables <<- c(tables, lit)
      id <- length(tables)
    }
    sprintf("table%d", id)
  }
  for (name in names(plans)) {
    s <- schema
    if (!inherits(s, "zutable_schema")) {
      args <- names(formals(plans[[name]]))
      s <- if (length(args) == 1L) s[[args]] else s[args]
    }
    tr <- lean_translate(zutable::zt_plan(plans[[name]], s), name)
    lines <- if (is.null(post)) tr$decls else post(tr$decls, tr)
    decls <- c(decls, lines, "")
    inputs <- vapply(tr$inputs, `[[`, "", "name")
    cases <- vapply(
      cases_of(name),
      function(case) {
        named <- vapply(
          names(case$input),
          function(arg) {
            sprintf("(%s, %s)", lean_string(arg), table_ref(case$input[[arg]]))
          },
          ""
        )
        sprintf(
          "(%s, [%s])",
          lean_string(case$table),
          paste(named, collapse = ", ")
        )
      },
      ""
    )
    plan <- if (length(inputs) == 2L) {
      sprintf(
        "Golden.TPlan.of2 %s \"\" [] %s %s %s.run",
        lean_string(name),
        lean_string(inputs[[1L]]),
        lean_string(inputs[[2L]]),
        tr$namespace
      )
    } else {
      sprintf(
        "Golden.TPlan.of %s \"\" [] %s.run",
        lean_string(name),
        tr$namespace
      )
    }
    evals <- c(
      evals,
      sprintf("#eval (%s).print [%s]", plan, paste(cases, collapse = ", "))
    )
  }
  c(
    "import ZuProof",
    "import Golden.Write",
    "",
    "set_option linter.unusedVariables false",
    "",
    "namespace Harness",
    "",
    sprintf(
      "def table%d : Golden.GTable :=\n  %s\n",
      seq_along(tables),
      tables
    ),
    decls,
    evals,
    "",
    "end Harness"
  )
}

# What lean_harness()'s file printed: a list of golden files, named by plan.
# A plan Lean could not run is the string after its ERROR.
lean_harness_read <- function(output) {
  starts <- which(startsWith(output, "#=== "))
  out <- list()
  for (k in seq_along(starts)) {
    from <- starts[[k]]
    to <- if (k < length(starts)) starts[[k + 1L]] - 1L else length(output)
    name <- substring(output[[from]], 6L)
    body <- output[seq_len(to - from) + from]
    out[[name]] <- if (length(body) && startsWith(body[[1L]], "ERROR ")) {
      body[[1L]]
    } else {
      eval(parse(text = body, keep.source = FALSE)[[1L]], baseenv())
    }
  }
  out
}

# Runs `plans` (named queries of the schema or schemas `schema`) through
# lean_harness() on the cases cases_of(name) gives, and compares each
# case's result with zutable's: the number of cases compared.
expect_lean_runs_as_zutable <- function(
  dir,
  plans,
  schema,
  cases_of,
  set = NULL,
  post = NULL
) {
  out <- lean_run(dir, lean_harness(plans, schema, cases_of, post))
  expect(
    identical(out$status, 0L),
    paste(c("Lean failed:", utils::tail(out$output, 40L)), collapse = "\n")
  )
  got <- lean_harness_read(out$output)
  expect_setequal(names(got), names(plans))
  compared <- 0L
  for (name in names(plans)) {
    g <- got[[name]]
    if (is.character(g)) {
      fail(sprintf("%s: Lean could not run the plan: %s", name, g))
      next
    }
    cases <- cases_of(name)
    expect_identical(
      vapply(g$cases, `[[`, "", "table"),
      vapply(cases, `[[`, "", "table"),
      label = name
    )
    for (k in seq_along(cases)) {
      lean_case <- g$cases[[k]]
      label <- paste(name, lean_case$table)
      expect_identical(lean_case$input, cases[[k]]$input, label = label)
      columns <- if (is.null(set)) {
        if (is.null(lean_case$expected)) {
          NULL
        } else {
          names(lean_case$expected$types)
        }
      } else {
        golden_columns(set, name, lean_case, "local")
      }
      if (!is.null(set) && is.null(columns)) {
        next
      }
      run <- golden_run("local", plans[[name]], lean_case)
      d <- golden_outcome_diff("local", run, lean_case, columns)
      expect(
        length(d) == 0L,
        sprintf(
          "%s: zutable differs from the translated Lean:\n%s",
          label,
          paste(d, collapse = "\n")
        )
      )
      compared <- compared + 1L
    }
  }
  invisible(list(compared = compared, got = got))
}

golden_schemas <- function() {
  list(
    core = zutable::schema(g = string, v = int32, f = bool),
    vocab = zutable::schema(
      b = bool,
      c = bool,
      i = int32,
      j = int32,
      s = string,
      t = string,
      d = date,
      e = date
    ),
    float64 = zutable::schema(
      b = bool,
      i = int32,
      j = int32,
      x = float64,
      y = float64
    ),
    steps = list(
      x = zutable::schema(
        g = string,
        v = int32,
        b = bool,
        d = date,
        z = float64
      ),
      y = zutable::schema(
        h = string,
        k = int32,
        w = int32,
        z = float64,
        e = date
      )
    )
  )
}
