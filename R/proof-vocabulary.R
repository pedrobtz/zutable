# The Lean names of zutable's vocabulary (design §5.3): one row per
# `zt_vocab` entry and signature in scope (operands among bool, int32,
# string and date, design §3), giving the definition of the Lean model
# (lean/ZuProof/Zt/) that the translator writes for a call of it.
#
# `args` is the signature as zutable's ?vocabulary page writes it: types
# separated by ", ", `T` one type throughout, `...` the last type repeated,
# "" no arguments, and "*" for the special forms (`%in%`, `case`, `cast`),
# which the page lists without signatures. tests/testthat/test-vocab-table.R
# checks the table against that page, so a zutable release that adds an
# entry or a signature in scope fails until it is modelled, and against the
# golden files, whose Lean names the Lean compiler has resolved.
vocab_lean_table <- local({
  rows <- list(
    c("+", "int32, int32", "add"),
    c("+", "date, int32", "dateAdd"),
    c("+", "int32, date", "intAddDate"),
    c("-", "int32, int32", "sub"),
    c("-", "date, int32", "dateSub"),
    c("-", "date, date", "dateDiff"),
    c("-", "int32", "neg"),
    c("*", "int32, int32", "mul"),
    c("/", "int32, int32", "div"),
    c("%/%", "int32, int32", "intDiv"),
    c("%%", "int32, int32", "mod"),
    c("^", "int32, int32", "pow"),
    c("abs", "int32", "abs"),
    c("sqrt", "int32", "sqrt"),
    c("exp", "int32", "exp"),
    c("log", "int32", "log"),
    c("round", "int32", "round"),
    c("round", "int32, int32", "roundDigits"),
    c("floor", "int32", "floor"),
    c("ceiling", "int32", "ceiling"),
    c("==", "T, T", "eq"),
    c("!=", "T, T", "ne"),
    c("<", "T, T", "lt"),
    c("<=", "T, T", "le"),
    c(">", "T, T", "gt"),
    c(">=", "T, T", "ge"),
    c("between", "T, T, T", "between"),
    c("&", "bool, bool", "and"),
    c("|", "bool, bool", "or"),
    c("!", "bool", "not"),
    c("is.na", "bool", "isNa"),
    c("is.na", "int32", "isNa"),
    c("is.na", "string", "isNa"),
    c("is.na", "date", "isNa"),
    c("coalesce", "T, ...", "coalesce"),
    c("ifelse", "bool, T, T", "ifelse"),
    c("nchar", "string", "nchar"),
    c("upper", "string", "upper"),
    c("lower", "string", "lower"),
    c("substr", "string, int32, int32", "substr"),
    c("concat", "string, ...", "concat"),
    c("trim", "string", "trim"),
    c("like", "string, string", "like"),
    c("starts_with", "string, string", "startsWith"),
    c("year", "date", "year"),
    c("month", "date", "month"),
    c("day", "date", "day"),
    c("date_trunc", "string, date", "dateTrunc"),
    c("count", "", "count"),
    c("count", "bool", "countValues"),
    c("count", "int32", "countValues"),
    c("count", "string", "countValues"),
    c("count", "date", "countValues"),
    c("count_distinct", "bool", "countDistinct"),
    c("count_distinct", "int32", "countDistinct"),
    c("count_distinct", "string", "countDistinct"),
    c("count_distinct", "date", "countDistinct"),
    c("sum", "int32", "sumInt32"),
    c("mean", "int32", "meanInt32"),
    c("min", "bool", "min"),
    c("min", "int32", "min"),
    c("min", "string", "min"),
    c("min", "date", "min"),
    c("max", "bool", "max"),
    c("max", "int32", "max"),
    c("max", "string", "max"),
    c("max", "date", "max"),
    c("first", "T", "first"),
    c("last", "T", "last"),
    c("any", "bool", "any"),
    c("all", "bool", "all"),
    c("%in%", "*", "isIn"),
    c("case", "*", "case"),
    c("cast", "*", "cast")
  )
  data.frame(
    entry = vapply(rows, `[[`, "", 1L),
    args = vapply(rows, `[[`, "", 2L),
    lean = paste0("ZuProof.Zt.", vapply(rows, `[[`, "", 3L)),
    stringsAsFactors = FALSE
  )
})

# The types of the Lean model; a type variable `T` ranges over these.
vocab_lean_types <- c("bool", "int32", "string", "date")

# Whether a signature as ?vocabulary writes it accepts argument types
# `types` (zutable type ids): `T` is one model type throughout, `...`
# repeats the type before it, "*" accepts anything.
vocab_args_match <- function(args, types) {
  if (identical(args, "*")) {
    return(TRUE)
  }
  want <- if (nzchar(args)) {
    strsplit(args, ", ", fixed = TRUE)[[1L]]
  } else {
    character()
  }
  if (length(want) && want[[length(want)]] == "...") {
    want <- want[-length(want)]
    if (length(types) < length(want)) {
      return(FALSE)
    }
    want <- c(want, rep(want[[length(want)]], length(types) - length(want)))
  }
  if (length(want) != length(types)) {
    return(FALSE)
  }
  t_slots <- want == "T"
  if (any(t_slots)) {
    t <- unique(types[t_slots])
    if (length(t) != 1L || !t %in% vocab_lean_types) {
      return(FALSE)
    }
    want[t_slots] <- t
  }
  all(want == types)
}

# The row of the name table for a call of the vocabulary entry `entry` on
# arguments of types `types`: a list of entry, args and lean, or NULL when
# the model has no definition for it.
vocab_lean_match <- function(entry, types = character()) {
  rows <- which(vocab_lean_table$entry == entry)
  for (i in rows) {
    if (vocab_args_match(vocab_lean_table$args[[i]], types)) {
      return(as.list(vocab_lean_table[i, , drop = FALSE]))
    }
  }
  NULL
}

# The Lean definition for a call of the vocabulary entry `entry` on
# arguments of types `types`, or NA when the model has none.
vocab_lean_name <- function(entry, types = character()) {
  m <- vocab_lean_match(entry, types)
  if (is.null(m)) NA_character_ else m$lean
}

# The entries of zt_vocab that are aggregates: their arguments are read on
# a group's rows (zutable D52).
vocab_aggregates <- c(
  "count",
  "count_distinct",
  "sum",
  "mean",
  "min",
  "max",
  "first",
  "last",
  "any",
  "all"
)

# The definitions whose int32 result zutable checks: out of range it raises
# a value error, so the translator writes `ZuProof.Zt.int32Fail` of the
# call into the step's checks (design §5.1, §5.2).
vocab_int32_checked <- paste0(
  "ZuProof.Zt.",
  c("add", "sub", "mul", "dateDiff", "roundDigits")
)

# The conversions of `cast()` the model has (lean/ZuProof/Zt/Cast.lean), by
# the type converted from; one from `string` can fail, and is checked.
vocab_casts <- list(
  bool = c("bool", "int32", "float64", "string"),
  int32 = c("int32", "bool", "float64", "string"),
  string = c("string", "bool", "int32", "float64", "date"),
  date = c("date", "string")
)

# The units of `date_trunc()` on a date the model has, by their Lean
# constructors (`ZuProof.Zt.DateUnit`).
vocab_date_units <- c("year", "quarter", "month", "week", "day")
