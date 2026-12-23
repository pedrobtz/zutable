# The Lean names of zutable's vocabulary (design §5.3): one row per
# `zt_vocab` entry and signature in scope (operands among bool, int32,
# float64, string and date, design §3), giving the definition of the Lean
# model (lean/ZuProof/Zt/) that the translator writes for a call of it.
#
# `args` is the signature as zutable's ?vocabulary page writes it: types
# separated by ", ", `T` one type throughout, `...` the last type repeated,
# "" no arguments, and "*" for the special forms (`%in%`, `case`, `cast`),
# which the page lists without signatures. `t` lists the types a `T` (or,
# for "*", the first argument) ranges over in the row: a signature whose
# definition on float64 differs (`==` is zutable's, with NaN equal to
# itself, D47) has one row per set. `widen` marks a signature of float64
# that also takes int32: the translator widens its int32 operands
# (`ZuProof.Zt.widen`), as zutable does. tests/testthat/test-vocab-table.R
# checks the table against that page, so a zutable release that adds an
# entry or a signature in scope fails until it is modelled, and against the
# golden files, whose Lean names the Lean compiler has resolved.
vocab_lean_table <- local({
  four <- "bool,int32,string,date"
  five <- "bool,int32,string,date,float64"
  arith <- function(op, int, flt) {
    list(
      c(op, "int32, int32", int),
      c(op, "float64, float64", flt),
      c(op, "int32, float64", flt, widen = "TRUE"),
      c(op, "float64, int32", flt, widen = "TRUE")
    )
  }
  cmp <- function(op, int, flt) {
    list(
      c(op, "T, T", int, t = four),
      c(op, "T, T", flt, t = "float64"),
      c(op, "int32, float64", flt, widen = "TRUE"),
      c(op, "float64, int32", flt, widen = "TRUE")
    )
  }
  rows <- c(
    arith("+", "add", "addF"),
    list(c("+", "date, int32", "dateAdd"), c("+", "int32, date", "intAddDate")),
    arith("-", "sub", "subF"),
    list(
      c("-", "date, int32", "dateSub"),
      c("-", "date, date", "dateDiff"),
      c("-", "int32", "neg"),
      c("-", "float64", "negF")
    ),
    arith("*", "mul", "mulF"),
    arith("/", "div", "divF"),
    arith("%/%", "intDiv", "intDivF"),
    arith("%%", "mod", "modF"),
    arith("^", "pow", "powF"),
    list(
      c("abs", "int32", "abs"),
      c("abs", "float64", "absF"),
      c("sqrt", "int32", "sqrt"),
      c("sqrt", "float64", "sqrtF"),
      c("exp", "int32", "exp"),
      c("exp", "float64", "expF"),
      c("log", "int32", "log"),
      c("log", "float64", "logF"),
      c("round", "int32", "round"),
      c("round", "float64", "roundF"),
      c("round", "int32, int32", "roundDigits"),
      c("round", "float64, int32", "roundDigitsF"),
      c("floor", "int32", "floor"),
      c("floor", "float64", "floorF"),
      c("ceiling", "int32", "ceiling"),
      c("ceiling", "float64", "ceilingF")
    ),
    cmp("==", "eq", "eqF"),
    cmp("!=", "ne", "neF"),
    cmp("<", "lt", "ltF"),
    cmp("<=", "le", "leF"),
    cmp(">", "gt", "gtF"),
    cmp(">=", "ge", "geF"),
    list(
      c("between", "T, T, T", "between", t = four),
      c("between", "T, T, T", "betweenF", t = "float64"),
      c("between", "int32, float64, float64", "betweenF", widen = "TRUE"),
      c("between", "float64, int32, int32", "betweenF", widen = "TRUE"),
      c("&", "bool, bool", "and"),
      c("|", "bool, bool", "or"),
      c("!", "bool", "not"),
      c("is.na", "bool", "isNa"),
      c("is.na", "int32", "isNa"),
      c("is.na", "float64", "isNa"),
      c("is.na", "string", "isNa"),
      c("is.na", "date", "isNa"),
      c("coalesce", "T, ...", "coalesce", t = five),
      c("ifelse", "bool, T, T", "ifelse", t = five),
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
      c("count", "float64", "countValues"),
      c("count", "string", "countValues"),
      c("count", "date", "countValues"),
      c("count_distinct", "bool", "countDistinct"),
      c("count_distinct", "int32", "countDistinct"),
      c("count_distinct", "float64", "countDistinctF"),
      c("count_distinct", "string", "countDistinct"),
      c("count_distinct", "date", "countDistinct"),
      c("sum", "int32", "sumInt32"),
      c("sum", "float64", "sumF"),
      c("mean", "int32", "meanInt32"),
      c("mean", "float64", "meanF"),
      c("min", "bool", "min"),
      c("min", "int32", "min"),
      c("min", "float64", "minF"),
      c("min", "string", "min"),
      c("min", "date", "min"),
      c("max", "bool", "max"),
      c("max", "int32", "max"),
      c("max", "float64", "maxF"),
      c("max", "string", "max"),
      c("max", "date", "max"),
      c("first", "T", "first", t = five),
      c("last", "T", "last", t = five),
      c("any", "bool", "any"),
      c("all", "bool", "all"),
      c("%in%", "*", "isIn", t = four),
      c("%in%", "*", "isInF", t = "float64"),
      c("case", "*", "case", t = five),
      c("cast", "*", "cast", t = five)
    )
  )
  field <- function(r, name, default) {
    if (name %in% names(r)) r[[name]] else default
  }
  data.frame(
    entry = vapply(rows, `[[`, "", 1L),
    args = vapply(rows, `[[`, "", 2L),
    lean = paste0("ZuProof.Zt.", vapply(rows, `[[`, "", 3L)),
    t = vapply(rows, field, "", name = "t", default = five),
    widen = vapply(rows, field, "", name = "widen", default = "FALSE") ==
      "TRUE",
    stringsAsFactors = FALSE
  )
})

# The types of the Lean model; a type variable `T` ranges over these.
vocab_lean_types <- c("bool", "int32", "string", "date", "float64")

# Whether a signature as ?vocabulary writes it accepts argument types
# `types` (zutable type ids): `T` is one type of `t` (comma-separated)
# throughout, `...` repeats the type before it, "*" accepts a first
# argument of a type of `t`.
vocab_args_match <- function(
  args,
  types,
  t = paste(vocab_lean_types, collapse = ",")
) {
  over <- strsplit(t, ",", fixed = TRUE)[[1L]]
  if (identical(args, "*")) {
    return(!length(types) || isTRUE(types[[1L]] %in% over))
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
    bound <- unique(types[t_slots])
    if (length(bound) != 1L || !bound %in% over) {
      return(FALSE)
    }
    want[t_slots] <- bound
  }
  all(want == types)
}

# The row of the name table for a call of the vocabulary entry `entry` on
# arguments of types `types`: a list of entry, args, lean, t and widen, or
# NULL when the model has no definition for it.
vocab_lean_match <- function(entry, types = character()) {
  rows <- which(vocab_lean_table$entry == entry)
  for (i in rows) {
    if (
      vocab_args_match(
        vocab_lean_table$args[[i]],
        types,
        vocab_lean_table$t[[i]]
      )
    ) {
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

# The definitions whose date result zutable checks: outside its range
# (2^31 - 2 days either side of 1970-01-01, zutable D66) it raises a value
# error, so the translator writes `ZuProof.Zt.dateFail` of the call into
# the step's checks (design D38). `date_trunc()` is checked where it is
# translated.
vocab_date_checked <- paste0(
  "ZuProof.Zt.",
  c("dateAdd", "intAddDate", "dateSub")
)

# The conversions of `cast()` the model has (lean/ZuProof/Zt/Cast.lean), by
# the type converted from; one from `string`, and float64 to int32, can
# fail, and are checked. float64 to string is not modelled: zutable writes
# a double's shortest round-trip digits, which Lean's Float does not.
vocab_casts <- list(
  bool = c("bool", "int32", "float64", "string"),
  int32 = c("int32", "bool", "float64", "string"),
  float64 = c("float64", "int32"),
  string = c("string", "bool", "int32", "float64", "date"),
  date = c("date", "string")
)

# The definitions only `Float` has: their exact reading needs the real
# numbers (Mathlib, design D13), so a claim whose exact reading needs one
# is refused on that reading and tested (design D20).
vocab_float_only <- paste0(
  "ZuProof.Zt.",
  c("pow", "sqrt", "exp", "log", "powF", "sqrtF", "expF", "logF")
)

# The definitions that are opaque on Float (design D29): `sum()` and
# `mean()`, which R computes in `long double` where the platform has one, so
# Lean runs other code than zutable, and a query that calls one is tested
# in R (D19's path).
vocab_float_opaque <- paste0(
  "ZuProof.Zt.",
  c("sumInt32", "sumF", "meanInt32", "meanF")
)

# The units of `date_trunc()` on a date the model has, by their Lean
# constructors (`ZuProof.Zt.DateUnit`).
vocab_date_units <- c("year", "quarter", "month", "week", "day")
