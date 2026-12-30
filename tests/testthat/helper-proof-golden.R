# Golden cases (design §7): rows the Lean model computed, written by
# lean/GenGolden.lean as R source into tests/testthat/golden/
# (tools/golden.sh), read back with base R alone so the golden tests run in
# every R CMD check leg.
#
# A golden file is one R expression: list(format, plan, query, lean, seed,
# entries, cases), each case list(table, input = list(x = <table>), expected
# = <table>) or, where zutable raises a value error, list(table, input,
# error = "<failure>"), and a table list(types, nullable, columns), named by
# column. `entries`, in the vocab set only, lists the zt_vocab entries the
# plan exercises: c(entry, args, lean).

golden_path <- function(...) {
  testthat::test_path("golden", ...)
}

golden_files <- function(set) {
  sort(list.files(golden_path(set), pattern = "\\.txt$", full.names = TRUE))
}

# Evaluated in the base environment: the files hold only literals, c() and
# list(), and nothing from the test environment can leak into them.
read_golden <- function(path) {
  exprs <- parse(path, keep.source = FALSE, encoding = "UTF-8")
  if (length(exprs) != 1L) {
    stop("a golden file holds one expression: ", path, call. = FALSE)
  }
  eval(exprs[[1L]], baseenv())
}

golden_case <- function(set, plan, table) {
  g <- read_golden(golden_path(set, paste0(plan, ".txt")))
  for (case in g$cases) {
    if (identical(case$table, table)) {
      return(case)
    }
  }
  stop("no case ", table, " in golden plan ", plan, call. = FALSE)
}

# The R text of a hand-written zutable plan, compared with the golden's
# `query` so both sides are known to run the same query. A body that is a
# block of one expression, written so to fit the line, is that expression.
golden_query <- function(plan) {
  b <- body(plan)
  if (is.call(b) && identical(b[[1L]], as.name("{")) && length(b) == 2L) {
    b <- b[[2L]]
  }
  deparse1(b)
}

# A golden table's schema, as zutable::schema() writes it.
golden_schema <- function(spec) {
  fields <- Map(
    function(type, nullable) if (nullable) type else zutable::not_null(type),
    spec$types,
    spec$nullable[names(spec$types)]
  )
  do.call(zutable::schema, fields)
}

# A golden table as a zutable with the golden's schema.
golden_table <- function(spec) {
  s <- golden_schema(spec)
  df <- as.data.frame(spec$columns, stringsAsFactors = FALSE, optional = TRUE)
  zutable::as_zutable(df, schema = s)
}

# float64 is compared with a tolerance (design §7): relative to the larger
# of 1 and the expected value, all.equal()'s default.
golden_tolerance <- sqrt(.Machine$double.eps)

# TRUE where two doubles disagree: NA, NaN, Inf and -Inf only equal
# themselves; finite numbers within the tolerance agree.
golden_float_bad <- function(got, want, tolerance = golden_tolerance) {
  na_got <- is.na(got) & !is.nan(got)
  na_want <- is.na(want) & !is.nan(want)
  same <- (na_got & na_want) | (is.nan(got) & is.nan(want))
  numbers <- !is.na(got) & !is.na(want)
  close <- got[numbers] == want[numbers] |
    (is.finite(got[numbers]) &
      is.finite(want[numbers]) &
      abs(got[numbers] - want[numbers]) <=
        tolerance * pmax(1, abs(want[numbers])))
  same[numbers] <- close
  !same
}

golden_value_bad <- function(got, want) {
  if (is.character(got)) {
    got <- enc2utf8(got)
    want <- enc2utf8(want)
  }
  both_na <- is.na(got) & is.na(want)
  equal <- !is.na(got) & !is.na(want) & got == want
  !(both_na | equal)
}

golden_show <- function(x) {
  if (inherits(x, "Date")) {
    x <- ifelse(is.na(x), "NA", format(x))
  } else if (is.double(x)) {
    x <- sprintf("%.17g", x)
  } else if (is.character(x)) {
    x <- ifelse(is.na(x), "NA", encodeString(x, quote = "\""))
  }
  paste(x, collapse = ", ")
}

# The differences between a zutable result and a golden table, one line
# each; character() when they agree. float64 values that agree only within
# the tolerance are listed in the "inexact" attribute. `columns` restricts
# the comparison of values to some columns; the schema is compared whole.
golden_diff <- function(
  result,
  expected,
  tolerance = golden_tolerance,
  columns = names(expected$types)
) {
  s <- zutable::schema(result)
  want <- names(expected$types)
  if (!identical(names(s), want)) {
    return(sprintf(
      "columns: got %s, expected %s",
      golden_show(names(s)),
      golden_show(want)
    ))
  }
  out <- character()
  for (name in want) {
    field <- s$fields[[name]]
    type <- expected$types[[name]]
    if (!identical(field$type$id, type)) {
      out <- c(
        out,
        sprintf(
          "column %s: type %s, expected %s",
          name,
          field$type$id,
          type
        )
      )
      columns <- setdiff(columns, name)
      next
    }
    if (!identical(field$nullable, expected$nullable[[name]])) {
      out <- c(
        out,
        sprintf(
          "column %s: nullable %s, expected %s",
          name,
          field$nullable,
          expected$nullable[[name]]
        )
      )
    }
  }
  got <- lapply(want, function(name) result[[name]])
  names(got) <- want
  values <- golden_diff_values(got, expected, tolerance, columns)
  structure(c(out, values), inexact = attr(values, "inexact"))
}

# The same for columns that are plain R vectors, as an engine returns them
# (helper-duckdb.R): the values, with their R types, without a zutable
# schema to compare.
golden_diff_values <- function(
  got,
  expected,
  tolerance = golden_tolerance,
  columns = names(expected$types)
) {
  want <- names(expected$types)
  if (!identical(names(got), want)) {
    return(sprintf(
      "columns: got %s, expected %s",
      golden_show(names(got)),
      golden_show(want)
    ))
  }
  n_got <- if (length(got)) length(got[[1L]]) else 0L
  n_want <- if (length(want)) length(expected$columns[[1L]]) else 0L
  if (n_got != n_want) {
    return(sprintf("rows: got %d, expected %d", n_got, n_want))
  }
  out <- character()
  inexact <- character()
  for (name in intersect(want, columns)) {
    type <- expected$types[[name]]
    g <- got[[name]]
    exp <- expected$columns[[name]]
    if (
      !identical(typeof(g), typeof(exp)) ||
        !identical(inherits(g, "Date"), inherits(exp, "Date"))
    ) {
      out <- c(
        out,
        sprintf(
          "column %s: R type %s, expected %s",
          name,
          golden_show(c(typeof(g), class(g))),
          golden_show(c(typeof(exp), class(exp)))
        )
      )
      next
    }
    bad <- if (identical(type, "float64")) {
      golden_float_bad(g, exp, tolerance)
    } else {
      golden_value_bad(g, exp)
    }
    if (any(bad)) {
      rows <- which(bad)
      out <- c(
        out,
        sprintf(
          "column %s, rows %s: got %s, expected %s",
          name,
          paste(rows, collapse = ", "),
          golden_show(g[rows]),
          golden_show(exp[rows])
        )
      )
    }
    if (identical(type, "float64")) {
      near <- which(!bad & !is.na(g) & g != exp)
      if (length(near)) {
        inexact <- c(
          inexact,
          sprintf(
            "column %s, rows %s: got %s, expected %s",
            name,
            paste(near, collapse = ", "),
            golden_show(g[near]),
            golden_show(exp[near])
          )
        )
      }
    }
  }
  structure(out, inexact = if (length(inexact)) inexact)
}

# Passes when the result agrees with the golden table; float64 values that
# agree only within the tolerance are reported as a message. A data frame
# (an engine's result) is compared by its values alone.
expect_golden <- function(
  result,
  expected,
  label = "result",
  columns = names(expected$types)
) {
  d <- if (zutable::is_zutable(result)) {
    golden_diff(result, expected, columns = columns)
  } else {
    golden_diff_values(as.list(result), expected, columns = columns)
  }
  inexact <- attr(d, "inexact")
  if (length(inexact)) {
    message(
      label,
      ": float64 within tolerance\n",
      paste(inexact, collapse = "\n")
    )
  }
  testthat::expect(
    length(d) == 0L,
    sprintf(
      "%s differs from the Lean model:\n%s",
      label,
      paste(d, collapse = "\n")
    )
  )
  invisible(result)
}
