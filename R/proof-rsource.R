# Reading the tables Lean prints as R source (ZuProof.RSource in lean/):
# the counterexamples of tier 2 (design §5.5). The text comes from a
# subprocess, so it is parsed and then evaluated by a reader that accepts
# only what ZuProof.RSource writes: list(), c(), structure(x, class =
# "Date"), the typed empty vectors, unary minus and constants.

rsource_calls <- c(
  "list",
  "c",
  "structure",
  "integer",
  "numeric",
  "character",
  "logical",
  "-"
)

# The value of R source `text` (one expression), or an error of class
# zutable_proof_lean_error.
rsource_read <- function(text) {
  exprs <- tryCatch(
    parse(text = enc2utf8(text), keep.source = FALSE, encoding = "UTF-8"),
    error = function(e) {
      zt_proof_abort(
        "lean",
        paste(
          "Lean printed a table zutable cannot parse:",
          conditionMessage(e)
        ),
        output = text
      )
    }
  )
  if (length(exprs) != 1L) {
    zt_proof_abort(
      "lean",
      "Lean printed a table that is not one R expression",
      output = text
    )
  }
  rsource_value(exprs[[1L]], text)
}

rsource_value <- function(e, text) {
  bad <- function(what) {
    zt_proof_abort(
      "lean",
      sprintf(
        "Lean printed a table holding %s, which zutable does not read",
        what
      ),
      output = text
    )
  }
  if (is.null(e) || (is.atomic(e) && length(e) == 1L)) {
    return(e)
  }
  if (is.symbol(e)) {
    return(switch(
      as.character(e),
      `Inf` = Inf,
      `NaN` = NaN,
      bad(sprintf("the name `%s`", as.character(e)))
    ))
  }
  if (!is.call(e) || !is.symbol(e[[1L]])) {
    bad("an expression")
  }
  fn <- as.character(e[[1L]])
  if (!fn %in% rsource_calls) {
    bad(sprintf("a call to %s()", fn))
  }
  args <- lapply(as.list(e)[-1L], rsource_value, text = text)
  if (identical(fn, "-")) {
    if (length(args) != 1L || !is.numeric(args[[1L]])) {
      bad("a minus that is not a number's sign")
    }
    return(-args[[1L]])
  }
  if (identical(fn, "structure")) {
    if (
      length(args) != 2L ||
        !identical(names(args), c("", "class")) ||
        !identical(args[[2L]], "Date") ||
        !is.numeric(args[[1L]])
    ) {
      bad("a structure() other than a Date")
    }
    return(structure(args[[1L]], class = "Date"))
  }
  if (fn %in% c("integer", "numeric", "character", "logical")) {
    if (!identical(args, list(0))) {
      bad(sprintf("%s() of something other than 0", fn))
    }
  }
  do.call(get(fn, envir = baseenv()), args)
}

# A table as ZuProof.RSource writes it (list(types, nullable, columns)),
# checked against the row structure `row` it should be: a data frame of its
# columns, by name, with zutable's R types.
rsource_table <- function(spec, row, text) {
  bad <- function(msg) {
    zt_proof_abort(
      "lean",
      paste("Lean printed a table that does not fit the query's input:", msg),
      output = text
    )
  }
  if (
    !is.list(spec) || !identical(names(spec), c("types", "nullable", "columns"))
  ) {
    bad("it is not list(types, nullable, columns)")
  }
  want <- row$types
  if (!identical(spec$types, want)) {
    bad(sprintf(
      "its columns are (%s), the input's (%s)",
      paste(names(spec$types), spec$types, collapse = ", "),
      paste(names(want), want, collapse = ", ")
    ))
  }
  cols <- spec$columns
  if (!is.list(cols) || !identical(names(cols), names(want))) {
    bad("its columns are not the input's")
  }
  rtype <- c(
    int32 = "integer",
    float64 = "double",
    string = "character",
    bool = "logical",
    date = "double"
  )
  n <- unique(lengths(cols))
  if (length(n) > 1L) {
    bad("its columns differ in length")
  }
  for (nm in names(cols)) {
    v <- cols[[nm]]
    ok <- identical(typeof(v), rtype[[want[[nm]]]]) &&
      identical(inherits(v, "Date"), identical(want[[nm]], "date"))
    if (!ok) {
      bad(sprintf("column `%s` is not a %s", nm, want[[nm]]))
    }
    # NA, not NaN, in a NOT NULL column: not an input of the schema (zuproof#40).
    na <- if (is.double(v)) is.na(v) & !is.nan(v) else is.na(v)
    if (identical(row$nullable[[nm]], FALSE) && any(na)) {
      bad(sprintf("column `%s` is NOT NULL and holds an NA", nm))
    }
  }
  df <- as.data.frame(
    cols,
    stringsAsFactors = FALSE,
    optional = TRUE
  )
  names(df) <- names(cols)
  if (!length(cols)) {
    df <- data.frame()
  }
  df
}
