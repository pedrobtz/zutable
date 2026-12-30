# The fixed plans whose Lean source test-translate.R keeps as snapshots, and
# test-translate-lean.R compiles and runs: each step and each form of
# expression the translator writes, once. Each is a query and the schema of
# its input `x`.
translate_schemas <- function() {
  list(
    core = zutable::schema(
      g = string,
      v = int32,
      f = bool
    ),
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
    # The float64 goldens' schema (Stage 5a).
    float64 = zutable::schema(
      b = bool,
      i = int32,
      j = int32,
      x = float64,
      y = float64
    ),
    # The steps goldens' `x` (Stage 6), and a join's `x` and `y`.
    steps = zutable::schema(
      g = string,
      v = int32,
      b = bool,
      d = date,
      z = float64
    ),
    pairs = list(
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
    ),
    # Column names that are Lean keywords, not identifiers, and names
    # Lean reserves in a structure.
    names = zutable::schema(
      def = int32,
      `a b` = string,
      rec = bool,
      `rec'` = int32,
      mk = int32,
      `x.y` = int32,
      `_u` = int32
    )
  )
}

translate_plans <- function() {
  s <- translate_schemas()
  list(
    # where and select.
    filter_project = list(
      q = function(x) x[v >= 1L & f, .(v, key = g)],
      schema = s$core
    ),
    # The design's sketch (§5.2): where, then aggregates by a key.
    aggregate_by = list(
      q = function(x) x[f, .(s = sum(v), n = count()), by = g],
      schema = s$core
    ),
    # having (zutable D52, as amended by its zutable#123): the bare `v` is the
    # result's count, the `v` inside max() the input's.
    having = list(
      q = function(x) {
        x[, .(v = count()), by = g, having = v > 1L & max(v) > 0L]
      },
      schema = s$core
    ),
    # No by: one row, kept or not by having.
    aggregate_all = list(
      q = function(x) x[, .(n = count(), m = max(v)), having = n > 0L],
      schema = s$core
    ),
    # The checks of each step: int32 results and cast() from text on rows,
    # and an int32 result on groups, by two keys.
    checks = list(
      q = function(x) {
        x[, .(w = v * 2L, k = cast(g, int32), f)][,
          .(m = count() * 2L, hi = max(w)),
          by = .(k, f)
        ]
      },
      schema = s$core
    ),
    # The vocabulary's special forms.
    forms = list(
      q = function(x) {
        x[, .(
          ca = case(i > 1L ~ "big", b ~ "b", .default = "small"),
          inn = s %in% c("a", "NA"),
          co = coalesce(s, t, "z"),
          cc = concat(s, "-", t),
          dt = date_trunc("quarter", d),
          cs = cast(i, string),
          bt = between(d, e, d),
          ie = ifelse(b, i, j)
        )]
      },
      schema = s$vocab
    ),
    # A constant of each type, at its edges.
    literals = list(
      q = function(x) {
        x[, .(
          imax = 2147483647L,
          imin = -2147483647L,
          i8 = 123456789L,
          ina = NA_integer_,
          str = "q\"\\\n\t\u00e9",
          dt = as.Date("1969-12-31"),
          nz = -0,
          inf = -Inf,
          dbl = 0.1,
          big = 123456789.25,
          yes = TRUE,
          b
        )]
      },
      schema = s$vocab
    ),
    # float64 (Stage 5a): design §1's loss, both readings; the exact one
    # over Rat, its constants exact.
    loss = list(
      q = function(x) x[b, .(loss = sum(ifelse(x - y > 0, x - y, 0))), by = i],
      schema = s$float64
    ),
    # Mixed signatures, their int32 operand widened, and the float64 forms.
    float64_forms = list(
      q = function(x) {
        x[, .(
          w = i + y,
          c = x > j,
          inn = x %in% c(0.5, -1),
          r = round(x, j),
          md = x %% y,
          k = cast(x, float64),
          ki = cast(y, int32),
          q = i / j,
          lit = 0.1
        )]
      },
      schema = s$float64
    ),
    # A float64 key: grouped by zutable's equality on Float, its first
    # row's value in the result.
    float64_key = list(
      q = function(x) x[, .(n = count(), m = max(y)), by = .(x, b)],
      schema = s$float64
    ),
    # sqrt() and an infinite constant: the Float reading only.
    float64_refused = list(
      q = function(x) x[, .(s = sqrt(x) + Inf)],
      schema = s$float64
    ),
    # Stage 6: distinct on a float64 column (zutable's key64 equality),
    # then a limit.
    distinct_limit = list(
      q = function(x) x[, .(g, z), distinct = TRUE, limit = 2],
      schema = s$steps
    ),
    # A sort by keys of every direction, one an int32 expression with its
    # check, one a column the select leaves out (zutable §5.3), and no
    # limit.
    sort_dropped = list(
      q = function(x) {
        x[v > 0L, .(g, z), order = .(desc(d), v * 2L, z), limit = Inf]
      },
      schema = s$steps
    ),
    # A left join on two keys, NA keys apart, the first match of each row
    # of x, then a select of columns of both sides.
    join_left = list(
      q = function(x, y) {
        zutable::join(
          x,
          y,
          on = .(g == h, v == k),
          how = "left",
          multiple = "first",
          na_equal = FALSE,
          suffix = c(".x", ".y")
        )[, .(g, w, z.x, z.y, e)]
      },
      schema = s$pairs
    ),
    # A full join that stops on a row of x with two matches, and a semi
    # join on a date key.
    join_full_error = list(
      q = function(x, y) {
        zutable::join(
          x,
          y,
          on = .(g == h),
          how = "full",
          multiple = "error",
          suffix = c(".x", ".y")
        )
      },
      schema = s$pairs
    ),
    join_semi = list(
      q = function(x, y) zutable::join(x, y, on = .(d == e), how = "semi"),
      schema = s$pairs
    ),
    # Column names Lean cannot take as they are.
    names = list(
      q = function(x) x[def > 0L, .(def, `a b`, rec, `rec'`, mk, `x.y`, `_u`)],
      schema = s$names
    ),
    # A having with an int32 check of its own, on the result row's `m`.
    having_checked = list(
      q = function(x) x[, .(m = max(v)), by = g, having = m * 2L > 0L],
      schema = s$core
    )
  )
}

# The Lean source of the plan `name` of translate_plans(), through
# lean_source() called with the query bound to that name.
translate_source <- function(name) {
  p <- translate_plans()[[name]]
  env <- new.env()
  assign(name, p$q, envir = env)
  eval(call("lean_source", as.name(name), p$schema), env)
}

# A UTF-8 character type for the calling test, or a skip: the session's
# own when it has one, else C.UTF-8 or en_US.UTF-8 until the calling test
# ends. The Lean source is UTF-8, and prints as itself only there; a
# column name beyond ASCII is a symbol only there.
utf8_session <- function(env = parent.frame()) {
  if (isTRUE(l10n_info()[["UTF-8"]])) {
    return(invisible(TRUE))
  }
  for (l in c("C.UTF-8", "en_US.UTF-8")) {
    suppressWarnings(withr::local_locale(c(LC_CTYPE = l), .local_envir = env))
    if (isTRUE(l10n_info()[["UTF-8"]])) {
      return(invisible(TRUE))
    }
  }
  testthat::skip("no UTF-8 locale")
}
