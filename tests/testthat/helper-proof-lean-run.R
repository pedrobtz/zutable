# Running translated Lean from the tests (test-translate-lean.R): a Lean
# file elaborated by `lake env lean` inside the package's Lake project,
# lean/, so it imports ZuProof and the golden writer (Golden.Write) as built
# there. Needs `lake` on the PATH and the package root above the tests; the
# tests skip without either.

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

# Runs lake with `args` in `dir`: list(status, output), stdout and stderr.
lean_lake <- function(dir, args) {
  withr::local_dir(dir)
  output <- suppressWarnings(system2(
    "lake",
    args,
    stdout = TRUE,
    stderr = TRUE
  ))
  list(status = attr(output, "status") %||% 0L, output = output)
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

# A Lean file that translates each plan of `plans` (named functions of one
# input of schema `schema`) and prints, for each, the golden file of its
# `run` on the inputs `cases_of(name)` gives (golden cases: table, input).
# Equal input tables are written once.
lean_harness <- function(plans, schema, cases_of) {
  tables <- character()
  decls <- character()
  evals <- character()
  for (name in names(plans)) {
    tr <- lean_translate(zutable::zt_plan(plans[[name]], schema), name)
    decls <- c(decls, tr$decls, "")
    inputs <- vapply(
      cases_of(name),
      function(case) {
        lit <- lean_gtable(case$input$x)
        id <- match(lit, tables)
        if (is.na(id)) {
          tables <<- c(tables, lit)
          id <- length(tables)
        }
        sprintf("(%s, table%d)", lean_string(case$table), id)
      },
      ""
    )
    evals <- c(
      evals,
      sprintf(
        "#eval (Golden.TPlan.of %s \"\" [] %s.run).print [%s]",
        lean_string(name),
        tr$namespace,
        paste(inputs, collapse = ", ")
      )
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

# A UTF-8 character type for the calling test, or a skip.
utf8_session <- function(env = parent.frame()) {
  for (l in c("C.UTF-8", "en_US.UTF-8")) {
    withr::local_locale(c(LC_CTYPE = l), .local_envir = env)
    if (isTRUE(l10n_info()[["UTF-8"]])) {
      return(invisible(l))
    }
  }
  testthat::skip("no UTF-8 locale")
}

# Runs `plans` (named queries of one input of schema `schema`) through
# lean_harness() on the cases cases_of(name) gives, and compares each
# case's result with zutable's: the number of cases compared.
expect_lean_runs_as_zutable <- function(
  dir,
  plans,
  schema,
  cases_of,
  set = NULL
) {
  out <- lean_run(dir, lean_harness(plans, schema, cases_of))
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
    )
  )
}
