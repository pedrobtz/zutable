# The plan translator (design §5.2): lean_source() and lean_translate(), on
# the fixed plans of helper-translate.R, kept as snapshots; the refusals of
# what the model does not have; and the writers of Lean names and values.
# test-translate-lean.R compiles and runs what they write.

test_that("the Lean source of the fixed plans", {
  # Printed as UTF-8, whatever the session's locale: «» stay themselves.
  utf8_session()
  for (name in names(translate_plans())) {
    expect_snapshot(translate_source(name))
  }
})

test_that("lean_source() needs no Lean toolchain (D9)", {
  withr::local_envvar(PATH = "")
  expect_identical(Sys.which("lake"), c(lake = ""))
  src <- translate_source("aggregate_by")
  expect_s3_class(src, "zutable_proof_lean_source")
  expect_type(src, "character")
  expect_length(src, 1L)
  expect_match(src, "namespace aggregate_by\n", fixed = TRUE)
  expect_match(src, "\ndef query (t1 : ZuProof.Table Row1)", fixed = TRUE)
  expect_match(src, "\ndef run (t1 : ZuProof.Table Row1)", fixed = TRUE)
})

test_that("lean_source() prints the file and returns it", {
  src <- translate_source("filter_project")
  expect_output(out <- print(src), "import ZuProof", fixed = TRUE)
  expect_identical(out, src)
  expect_identical(
    capture.output(print(src)),
    strsplit(src, "\n", fixed = TRUE)[[1L]]
  )
})

test_that("lean_source() names the namespace after the query", {
  s <- translate_schemas()$core
  by_g <- function(x) x[, .(n = count()), by = g]
  expect_match(lean_source(by_g, s), "namespace by_g\n", fixed = TRUE)
  expect_match(
    lean_source(function(x) x[f], s),
    "namespace query\n",
    fixed = TRUE
  )
  `loss.by desk` <- by_g
  expect_match(
    lean_source(`loss.by desk`, s),
    "namespace \u00abloss.by desk\u00bb\n",
    fixed = TRUE
  )
})

test_that("a query named after a namespace Lean already has is refused (#41)", {
  withr::defer(claims_clear())
  local_no_toolchain()
  s <- translate_schemas()$core
  q <- function(x) x[, .(n = count()), by = g]
  # Lean's prelude declares `<name>.run` for the first five, and `Task`'s
  # names change what the query's own resolve to; `Nat` and `Lean` compile,
  # but are namespaces Lean has too.
  for (name in c(
    "Id",
    "StateT",
    "ReaderT",
    "ExceptT",
    "EStateM",
    "Task",
    "Nat",
    "Lean",
    "Plausible",
    "ZuProof",
    "ForIn'"
  )) {
    assign(name, q)
    sym <- as.name(name)
    for (e in list(
      bquote(lean_source(.(sym), s)),
      bquote(proof_claim(.(sym), "d", all(n > 0L))),
      bquote(proof_assume(.(sym), all(n > 0L))),
      bquote(proof_same(.(sym), q)),
      bquote(proof_check(.(sym), s))
    )) {
      cnd <- expect_error(
        eval(e),
        class = "zutable_proof_unsupported_error",
        label = deparse(e)
      )
      expect_identical(cnd$kind, "name", label = deparse(e))
      expect_identical(cnd$name, name, label = deparse(e))
    }
  }
  expect_identical(ls(claims_registry), character())
  # The same names inside the query's namespace, or nested under another
  # query's for proof_same(), are its own: they are not refused.
  Row <- q
  expect_match(lean_source(Row, s), "namespace Row\n")
  # Nor is a root that holds only what Lean generates for a definition
  # (`inline.eq_1`).
  inline <- q
  expect_match(lean_source(inline, s), "namespace inline\n")
  q2 <- q
  expect_silent(proof_same(q2, StateT))
})

test_that("lean_source() takes a schema or a list of them by argument", {
  s <- translate_schemas()$core
  q <- function(x) x[f]
  expect_identical(lean_source(q, s), lean_source(q, list(x = s)))
})

test_that("lean_source() refuses a query that is not a function", {
  s <- translate_schemas()$core
  for (q in list(NA, NULL, character(), "function(x) x", 1L, sum)) {
    expect_error(lean_source(q, s), class = "zutable_proof_type_error")
  }
})

test_that("lean_source() refuses a schema that is not one", {
  q <- function(x) x[f]
  bad <- list(NA, NULL, list(), list(1), "x", 1L, data.frame(a = 1))
  for (s in bad) {
    expect_error(lean_source(q, s), class = "zutable_proof_type_error")
  }
  # The rest is zt_plan()'s: the names of a list of schemas.
  s <- translate_schemas()$core
  expect_error(lean_source(q, list(y = s)), class = "zutable_syntax_error")
  expect_error(
    lean_source(function(x) x[nope > 1L], s),
    class = "zutable_error"
  )
})

test_that("a sort key may read a column the select leaves out", {
  s <- translate_schemas()$steps
  src <- lean_source(function(x) x[v > 0L, .(g), order = desc(v)], s)
  # Sorted with the rows of the select's input (the filter's, Row1)
  # beside its own.
  expect_match(
    src,
    "ZuProof.sortZip (fun (u : Row1) (r : Row3) =>",
    fixed = TRUE
  )
  expect_match(src, "u.v", fixed = TRUE)
  expect_match(src, "step4 t3 t2", fixed = TRUE)
  # A key the select keeps reads its own row.
  src <- lean_source(function(x) x[v > 0L, .(g, v), order = desc(v)], s)
  expect_match(src, "ZuProof.sort (fun (r : Row3) =>", fixed = TRUE)
})

test_that("limit writes a whole number of rows, or all of them for Inf", {
  s <- translate_schemas()$steps
  limit_of <- function(n) {
    q <- function(x) x[limit = n]
    body(q) <- substitute(x[limit = N], list(N = n))
    lean_source(q, s)
  }
  expect_match(limit_of(0), "ZuProof.limit 0 t", fixed = TRUE)
  expect_match(limit_of(Inf), "ZuProof.limitAll t", fixed = TRUE)
  # Past int32 and past 7 digits, as given, whatever the options.
  withr::local_options(OutDec = ",", scipen = -5, digits = 3)
  expect_match(limit_of(2147483648), "ZuProof.limit 2147483648 t", fixed = TRUE)
  expect_match(limit_of(123456789), "ZuProof.limit 123456789 t", fixed = TRUE)
})

test_that("an r() node in a sort key is refused, naming it", {
  s <- translate_schemas()$steps
  cnd <- expect_error(
    lean_source(function(x) x[order = r(nchar(g), int32)], s),
    class = "zutable_proof_unsupported_error"
  )
  expect_identical(cnd$kind, "r")
  expect_match(conditionMessage(cnd), "r(nchar(g), int32)", fixed = TRUE)
})

test_that("a malformed distinct, sort, limit or join is refused", {
  s <- translate_schemas()$pairs
  refused <- function(p) {
    expect_error(lean_translate(p, "q"), class = "zutable_proof_plan_error")
  }
  p <- zutable::zt_plan(function(x) x[limit = 2], s$x)
  expect_no_error(lean_translate(p, "q"))
  for (n in list(2.5, -1, -Inf, NaN, NA_real_, "2", c(1, 2), NULL, TRUE)) {
    bad <- p
    bad$nodes[[2L]]["n"] <- list(n)
    refused(bad)
  }
  p <- zutable::zt_plan(function(x) x[order = .(v, desc(g))], s$x)
  expect_no_error(lean_translate(p, "q"))
  bad <- p
  bad$nodes[[2L]]$keys <- list()
  refused(bad)
  for (d in list(NA, NULL, "yes", c(TRUE, FALSE))) {
    bad <- p
    bad$nodes[[2L]]$keys[[1L]]["desc"] <- list(d)
    refused(bad)
  }
  p <- zutable::zt_plan(function(x) x[, .(g, v), distinct = TRUE], s$x)
  expect_no_error(lean_translate(p, "q"))
  bad <- p
  bad$nodes[[3L]]$schema <- bad$nodes[[3L]]$schema[1L]
  refused(bad)
  q <- function(x, y) {
    zutable::join(x, y, on = .(g == h, v == k), suffix = c(".x", ".y"))
  }
  p <- zutable::zt_plan(q, s)
  expect_no_error(lean_translate(p, "q"))
  fields <- list(
    how = list("cross", NA, c("left", "right")),
    multiple = list("any", NA),
    na_equal = list(NA, "yes", c(TRUE, TRUE)),
    suffix = list(".x", c(".a", ".b"))
  )
  for (f in names(fields)) {
    for (v in fields[[f]]) {
      bad <- p
      bad$nodes[[3L]][f] <- list(v)
      refused(bad)
    }
  }
  ons <- list(
    list(x = c("g", "v"), y = "h"),
    list(x = c("g", "v"), y = c("h", "nope")),
    list(x = c("g", "v"), y = c("k", "h")),
    list(x = character(), y = character()),
    NULL
  )
  for (on in ons) {
    bad <- p
    bad$nodes[[3L]]["on"] <- list(on)
    refused(bad)
  }
  bad <- p
  bad$nodes[[3L]]$inputs <- 1L
  refused(bad)
  bad <- p
  names(bad$nodes[[3L]]$schema)[[2L]] <- "other"
  refused(bad)
})

test_that("a window is refused, naming its kind", {
  s <- translate_schemas()$core
  cnd <- expect_error(
    lean_source(function(x) x[, .(w = over(sum(v), by = g))], s),
    class = "zutable_proof_unsupported_error"
  )
  expect_identical(cnd$kind, "window")
})

test_that("an r() node Lean does not model is an axiom of its whole columns (D18)", {
  utf8_session()
  s <- translate_schemas()$core
  # Whole columns of the step's input, per group inside an aggregate, the
  # same R code twice (two calls, two axioms: D30), and a check that reads
  # the node.
  counted <- function(x) {
    x[
      r(seq_along(v), int32) > 1L,
      .(g, w = r(nchar(g), int32) + v, k = r(nchar(g), int32))
    ][,
      .(s = sum(r(seq_along(w), int32)), n = count()),
      by = g
    ]
  }
  expect_snapshot(cat(lean_source(counted, s)))
  tr <- lean_translate(zutable::zt_plan(counted, s), "counted")
  expect_identical(
    vapply(tr$rnodes, `[[`, "", "name"),
    c("r1", "r2", "r3", "r4")
  )
  expect_identical(
    vapply(tr$rnodes, `[[`, "", "text"),
    c(
      "r(seq_along(v), int32)",
      "r(nchar(g), int32)",
      "r(nchar(g), int32)",
      "r(seq_along(w), int32)"
    )
  )
})

test_that("each r() call is its own axiom, one in an aggregate a function of the group's key (D30, #42)", {
  s <- zutable::schema(g = string, z = float64, v = int32)
  # The same code twice: R code may give each call its own value (a
  # counter, a random draw), so the two are not the same column.
  twice <- function(x) x[, .(a = r(flip(v), int32), b = r(flip(v), int32))]
  tr <- lean_translate(zutable::zt_plan(twice, s), "twice")
  expect_identical(vapply(tr$rnodes, `[[`, "", "name"), c("r1", "r2"))
  expect_identical(tr$unmodelled, "r")
  src <- lean_source(twice, s)
  for (k in 1:2) {
    expect_match(
      src,
      sprintf("axiom r%d : List (Option Int) -> List (Option Int)", k),
      fixed = TRUE
    )
    expect_match(
      src,
      sprintf("let rc%d := r%d (t.map fun (r : Row1) => r.v)", k, k),
      fixed = TRUE
    )
  }
  # In an aggregate, a call is a function of the group's key and its rows,
  # so that two groups with the same rows need not agree. In `having` the
  # key is read off the result row `o`, a float64 key as the model groups
  # it.
  by_gz <- function(x) {
    x[,
      .(m = max(r(seq_along(v), int32))),
      by = .(g, z),
      having = max(r(seq_along(v), int32)) > 1L
    ]
  }
  src <- strsplit(lean_source(by_gz, s), "\n")[[1L]]
  exact <- which(src == "namespace Exact")
  on <- function(lines, reading) {
    lines[if (reading == "float") seq_len(exact) else -seq_len(exact)]
  }
  for (reading in c("float", "exact")) {
    kappa <- if (reading == "float") {
      "(Prod (Option String) (Option UInt64))"
    } else {
      "(Prod (Option String) (Option Rat))"
    }
    key <- if (reading == "float") {
      "(o.g, (ZuProof.Zt.key64 o.z))"
    } else {
      "(o.g, o.z)"
    }
    lines <- on(src, reading)
    for (k in 1:2) {
      expect_true(
        sprintf(
          "axiom r%d : %s -> List (Option Int) -> List (Option Int)",
          k,
          kappa
        ) %in%
          lines,
        label = paste(reading, k)
      )
    }
    expect_true(
      any(grepl(
        "m := (ZuProof.Zt.max (let rc1 := r1 k (grp.map fun",
        lines,
        fixed = TRUE
      )),
      label = reading
    )
    expect_true(
      any(grepl(
        sprintf(
          "=> let k : %s := %s; (ZuProof.Zt.gt (ZuProof.Zt.max (let rc1 := r2 k (grp.map",
          kappa,
          key
        ),
        lines,
        fixed = TRUE
      )),
      label = reading
    )
  }
})

test_that("an r() node Lean does not model is refused where no column holds it", {
  s <- translate_schemas()$core
  refused <- list(
    by = function(x) x[, .(n = count()), by = .(k = r(nchar(g), int32))],
    outside = function(x) x[, .(m = r(length(g), int32), n = count()), by = g],
    having = function(x) {
      x[, .(n = count()), by = g, having = r(length(n), int32) > 1L]
    }
  )
  for (name in names(refused)) {
    cnd <- expect_error(
      lean_source(refused[[name]], s),
      class = "zutable_proof_unsupported_error",
      label = name
    )
    expect_identical(cnd$kind, "r", label = name)
    expect_match(conditionMessage(cnd), "r(", fixed = TRUE, label = name)
  }
})

test_that("a level 3 body translates like a plan expression", {
  utf8_session()
  s <- translate_schemas()$float64
  gain <- function(x, y) ifelse(y - x > 0, y - x, 0)
  tally <- function(i, j) i * 2L + j
  derived <- function(x) {
    x[, .(
      d = r(gain(x, y), float64),
      t = r(tally(i, j), int32),
      m = r(gain(y = x, x = y), float64)
    )]
  }
  inline <- function(x) {
    x[, .(
      d = ifelse(y - x > 0, y - x, 0),
      t = i * 2L + j,
      m = ifelse(x - y > 0, x - y, 0)
    )]
  }
  src <- lean_source(derived, s)
  expect_snapshot(cat(src))
  # The oracle: the same expressions written in the query itself. Only
  # the query's name differs.
  expect_identical(
    gsub("derived", "inline", src, fixed = TRUE),
    lean_source(inline, s)
  )
  tr <- lean_translate(
    zutable::zt_plan(derived, s),
    "derived",
    env = environment()
  )
  expect_identical(vapply(tr$rnodes, `[[`, 0L, "level"), c(3L, 3L, 3L))
})

test_that("a call, cast, unit or type outside the model is refused, naming it", {
  s <- zutable::schema(g = string, v = int32, x = float64, d = date)
  refused <- list(
    cast = function(x) x[, .(y = cast(x, string))],
    date_trunc = function(x) x[, .(y = date_trunc("hour", d))],
    date_trunc = function(x) x[, .(y = date_trunc(g, d))],
    upper = function(x) x[, .(y = upper(concat(g, "\u00e9")))],
    lower = function(x) x[, .(y = lower(concat("\u00c9", g)))]
  )
  for (i in seq_along(refused)) {
    cnd <- expect_error(
      lean_source(refused[[i]], s),
      class = "zutable_proof_unsupported_error"
    )
    expect_identical(cnd$kind, "call")
    expect_identical(cnd$fn, names(refused)[[i]])
  }
  # float64 is the model's since Stage 5a, cast to string aside.
  for (q in list(
    function(x) x[x > 1],
    function(x) x[, .(y = x + 1)],
    function(x) x[, .(s = sum(x)), by = g],
    function(x) x[, .(s = first(x)), by = g],
    function(x) x[, .(y = cast(x, int32))]
  )) {
    expect_no_error(lean_source(q, s))
  }
  # ASCII is the model's, and so are the units it has.
  expect_no_error(lean_source(function(x) x[, .(y = upper(concat(g, "a")))], s))
  for (unit in vocab_date_units) {
    q <- function(x) NULL
    body(q) <- substitute(x[, .(y = date_trunc(U, d))], list(U = unit))
    expect_match(lean_source(q, s), paste0("DateUnit.", unit), fixed = TRUE)
  }
})

test_that("a column of a type outside the model is refused; a float64 key is not", {
  s <- zutable::schema(g = string, ts = timestamp("s", "UTC"))
  cnd <- expect_error(
    lean_source(function(x) x[, .(g)], s),
    class = "zutable_proof_unsupported_error"
  )
  expect_identical(cnd$type, "timestamp")
  expect_match(conditionMessage(cnd), "column `ts` of node 1", fixed = TRUE)
  # A float64 key (Stage 5a) groups by zutable's equality on Float, and
  # by Rat's on the exact reading.
  s <- zutable::schema(g = string, x = float64)
  src <- lean_source(function(x) x[, .(n = count()), by = x], s)
  expect_match(src, "ZuProof.Zt.key64 r.x", fixed = TRUE)
  expect_match(src, "(k : (Option UInt64))", fixed = TRUE)
  expect_match(src, "(k : (Option Rat))", fixed = TRUE)
  expect_no_error(lean_source(function(x) x[!is.na(g), .(x, g)], s))
})

test_that("a float64 plan has an exact reading over Rat beside its Float one", {
  s <- translate_schemas()$float64
  tr <- lean_translate(zutable::zt_plan(translate_plans()$loss$q, s), "loss")
  expect_null(tr$exact_refusal)
  expect_identical(tr$exact$result$struct, "Exact.Row3")
  expect_identical(
    unname(tr$exact$inputs[[1L]]$types),
    unname(tr$inputs[[1L]]$types)
  )
  decls <- paste(tr$decls, collapse = "\n")
  expect_match(decls, "namespace Exact", fixed = TRUE)
  expect_match(decls, "x : Option Rat", fixed = TRUE)
  expect_match(decls, "(some (0 : Rat) : Option Rat)", fixed = TRUE)
  expect_match(
    decls,
    "noncomputable def exactRow1 (r : Row1) : Exact.Row1 :=",
    fixed = TRUE
  )
  expect_match(decls, "ZuProof.float64_exact", fixed = TRUE)
  # A plan with no float64 anywhere has one reading.
  tr <- lean_translate(
    zutable::zt_plan(function(x) x[, .(n = count()), by = i], s),
    "q"
  )
  expect_null(tr$exact)
  expect_false(any(grepl("Exact", tr$decls, fixed = TRUE)))
})

test_that("the exact reading refuses sqrt, exp, log, ^ and non-finite constants (D20)", {
  s <- translate_schemas()$float64
  refused <- list(
    sqrt = function(x) x[, .(r = sqrt(x))],
    exp = function(x) x[, .(r = exp(i))],
    log = function(x) x[, .(r = log(x) > 0)],
    `^` = function(x) x[, .(r = x^2L)],
    `Inf` = function(x) x[x < Inf],
    `NaN` = function(x) x[, .(r = coalesce(x, NaN))]
  )
  for (fn in names(refused)) {
    tr <- lean_translate(zutable::zt_plan(refused[[fn]], s), "q")
    cnd <- tr$exact_refusal
    expect_s3_class(cnd, "zutable_proof_unsupported_error")
    expect_identical(cnd$kind, "exact", label = fn)
    if (fn %in% c("Inf", "NaN")) {
      expect_identical(
        cnd$value,
        list(`Inf` = Inf, `NaN` = NaN)[[fn]],
        label = fn
      )
    } else {
      expect_identical(cnd$fn, fn, label = fn)
      expect_match(conditionMessage(cnd), sprintf("`%s`", fn), fixed = TRUE)
    }
    expect_null(tr$exact)
    # The Float reading stands, and says why there is no other.
    expect_true(any(grepl("^def run ", tr$decls)), label = fn)
    expect_true(any(grepl("^-- No exact reading", tr$decls)), label = fn)
  }
})

test_that("a float64 constant reads exactly as a rational", {
  # The oracle: m * 2^e in R's own doubles, exact for any binary64 (a power
  # of two scales without rounding), gives the value back bit for bit.
  values <- c(
    0,
    -0,
    1,
    -1,
    0.5,
    -2.5,
    0.1,
    3,
    123456789.25,
    2^53,
    2^53 + 2,
    1e300,
    -1e300,
    .Machine$double.xmax,
    .Machine$double.xmin,
    5e-324,
    -2.2e-310
  )
  for (v in values) {
    text <- lean_rat(v)
    m <- regmatches(
      text,
      regexec(
        "^\\(\\(?(-?[0-9]+) : Rat\\)(?: ([*/]) 2 \\^ ([0-9]+)\\))?$",
        text
      )
    )[[1L]]
    expect_length(m, 4L)
    mant <- as.numeric(m[[2L]])
    back <- if (!nzchar(m[[3L]])) {
      mant
    } else if (m[[3L]] == "*") {
      mant * 2^as.numeric(m[[4L]])
    } else {
      # 2^-k, not 1 / 2^k: 2^1074 overflows, 2^-1074 is the least subnormal.
      mant * 2^-as.numeric(m[[4L]])
    }
    expect_identical(back, v + 0, label = sprintf("%a", v))
    # Lowest terms: an odd numerator unless the value is a whole number
    # written plainly.
    if (nzchar(m[[3L]])) {
      expect_identical(mant %% 2, 1, label = sprintf("%a", v))
    }
  }
  expect_identical(lean_rat(0), "(0 : Rat)")
  expect_identical(lean_rat(-0), "(0 : Rat)")
  expect_identical(lean_rat(-2.5), "((-5 : Rat) / 2 ^ 1)")
  for (v in c(NaN, Inf, -Inf, NA_real_)) {
    expect_error(lean_rat(v), class = "zutable_proof_unsupported_error")
  }
})

test_that("%in% of a set with NA is refused", {
  s <- translate_schemas()$core
  # zutable refuses it before planning; the plan is edited to hold it.
  p <- zutable::zt_plan(function(x) x[, .(r = v %in% c(1L, 2L))], s)
  p$nodes[[2L]]$exprs$r$args[[2L]]$value <- c(1L, NA)
  cnd <- expect_error(
    lean_translate(p, "q"),
    class = "zutable_proof_unsupported_error"
  )
  expect_identical(cnd$fn, "%in%")
})

test_that("a plan of another version, or malformed, is refused", {
  s <- translate_schemas()$core
  p <- zutable::zt_plan(function(x) x[f, .(n = count()), by = g], s)
  expect_no_error(lean_translate(p, "q"))
  for (v in list(2L, 0L, 1, "1", NULL, NA_integer_, c(1L, 1L))) {
    bad <- p
    bad["version"] <- list(v)
    cnd <- expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
    expect_identical(cnd$version, v)
  }
  expect_error(lean_translate(list(), "q"), class = "zutable_proof_plan_error")
  expect_error(lean_translate(NULL, "q"), class = "zutable_proof_plan_error")
  bad <- p
  bad$nodes <- list()
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
  bad <- p
  bad$nodes[[2L]]$kind <- "pivot"
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
  bad <- p
  bad$nodes[[2L]]$id <- 7L
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
  bad <- p
  bad$nodes[[2L]]$inputs <- 2L
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
  bad <- p
  bad$nodes[[2L]]$predicate$kind <- "lambda"
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
  bad <- p
  bad$nodes[[2L]]$predicate$name <- "nope"
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
  # An aggregate read on a row, a column outside an aggregate that is no
  # key.
  bad <- p
  bad$nodes[[2L]]$predicate <- p$nodes[[3L]]$aggregates$n
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
  bad <- p
  bad$nodes[[3L]]$aggregates$n <- list(
    kind = "column",
    name = "v",
    input = 2L,
    type = list(id = "int32"),
    nullable = TRUE
  )
  bad$nodes[[3L]]$schema$n$type$id <- "int32"
  expect_error(lean_translate(bad, "q"), class = "zutable_proof_plan_error")
})

test_that("lean_translate() lists the vocabulary entries a plan calls", {
  p <- zutable::zt_plan(
    function(x) x[v > 1L, .(n = count(), s = sum(v + 1L)), by = g],
    translate_schemas()$core
  )
  tr <- lean_translate(p, "q")
  expect_identical(
    tr$entries,
    data.frame(
      entry = c(">", "count", "+", "sum"),
      args = c("T, T", "", "int32, int32", "int32"),
      lean = paste0("ZuProof.Zt.", c("gt", "count", "add", "sumInt32")),
      stringsAsFactors = FALSE
    )
  )
  expect_identical(tr$result$struct, "Row3")
  expect_identical(tr$inputs[[1L]]$struct, "Row1")
})

test_that("each name is a Lean identifier, in guillemets where it must be", {
  q <- function(x) paste0("\u00ab", x, "\u00bb")
  expect_identical(lean_ident("g", "c"), "g")
  expect_identical(lean_ident("v_2", "c"), "v_2")
  # Keywords, from Lean's token table, and names that are not identifiers.
  for (x in c("def", "in", "end", "fun", "Type", "where", "sorry")) {
    expect_identical(lean_ident(x, "c"), q(x))
  }
  for (x in c(
    "a b",
    "x.y",
    "1a",
    "_u",
    "a-b",
    "rec'",
    "\u00e9",
    "\U0001F600"
  )) {
    expect_identical(lean_ident(x, "c"), enc2utf8(q(x)))
  }
  # Not keywords: tactic names, constructors, R's NA.
  for (x in c("simp", "some", "none", "true", "NA", "count")) {
    expect_identical(lean_ident(x, "c"), x)
  }
  # A name the same in latin1 and in UTF-8.
  latin <- iconv("\u00e9", "UTF-8", "latin1")
  expect_identical(Encoding(latin), "latin1")
  expect_identical(lean_ident(latin, "c"), lean_ident("\u00e9", "c"))
  for (x in c("", "a\u00bbb", "a\u00abb", "a\nb", "a\tb", "\u0085")) {
    expect_error(lean_ident(x, "c"), class = "zutable_proof_unsupported_error")
  }
  bytes <- "a\xe9"
  Encoding(bytes) <- "bytes"
  expect_error(lean_ident(bytes, "c"), class = "zutable_proof_unsupported_error")
})

test_that("a field Lean reserves in a structure takes primes until it is free", {
  q <- function(x) paste0("\u00ab", x, "\u00bb")
  expect_identical(
    lean_fields(c("rec", "rec'", "mk", "x", "casesOn")),
    c(q("rec''"), q("rec'"), q("mk'"), "x", q("casesOn'"))
  )
  expect_identical(lean_fields(character()), character())
})

test_that("int32, bool and date values are written exactly", {
  expect_identical(lean_value(2147483646L, "int32"), "2147483646")
  expect_identical(lean_value(2147483647L, "int32"), "2147483647")
  expect_identical(lean_value(-2147483646L, "int32"), "(-2147483646)")
  expect_identical(lean_value(-2147483647L, "int32"), "(-2147483647)")
  expect_identical(lean_value(123456789L, "int32"), "123456789")
  expect_identical(lean_value(0L, "int32"), "0")
  expect_identical(lean_value(5, "int32"), "5")
  for (x in list(2147483648, -2147483648, 1.5, Inf, NaN, "1", TRUE)) {
    expect_error(lean_value(x, "int32"), class = "zutable_proof_plan_error")
  }
  expect_identical(lean_value(TRUE, "bool"), "true")
  expect_identical(lean_value(FALSE, "bool"), "false")
  expect_error(lean_value(1L, "bool"), class = "zutable_proof_plan_error")
  expect_identical(
    lean_value(as.Date("1969-12-31"), "date"),
    "(ZuProof.Date.mk (-1))"
  )
  expect_identical(
    lean_value(as.Date("1970-01-01"), "date"),
    "(ZuProof.Date.mk 0)"
  )
  expect_identical(
    lean_value(as.Date("9999-12-31"), "date"),
    "(ZuProof.Date.mk 2932896)"
  )
  expect_identical(
    lean_value(structure(123456789, class = "Date"), "date"),
    "(ZuProof.Date.mk 123456789)"
  )
  for (d in list(
    structure(1.5, class = "Date"),
    structure(Inf, class = "Date")
  )) {
    expect_error(lean_value(d, "date"), class = "zutable_proof_unsupported_error")
  }
  # zutable's dates, 2^31 - 2 days either side of the epoch (zuproof#36).
  expect_identical(
    lean_value(structure(2147483646, class = "Date"), "date"),
    "(ZuProof.Date.mk 2147483646)"
  )
  expect_identical(
    lean_value(structure(-2147483646, class = "Date"), "date"),
    "(ZuProof.Date.mk (-2147483646))"
  )
  for (d in c(2147483647, -2147483647)) {
    expect_error(
      lean_value(structure(d, class = "Date"), "date"),
      class = "zutable_proof_plan_error"
    )
  }
  expect_error(lean_value(1L, "timestamp"), class = "zutable_proof_unsupported_error")
  expect_identical(lean_option(NA_integer_, "int32"), "(none : Option Int)")
  expect_identical(lean_option(NA, "bool"), "(none : Option Bool)")
  expect_identical(lean_option(-3L, "int32"), "(some (-3) : Option Int)")
  expect_identical(lean_cell(NA_character_, "string"), ".string none")
  expect_identical(lean_cell(1L, "int32"), ".int32 (some 1)")
})

test_that("float64 values are written from their bits", {
  # IEEE 754 binary64 bit patterns.
  bits <- c(
    "0" = "0000000000000000",
    "-0" = "8000000000000000",
    "1" = "3ff0000000000000",
    "0.1" = "3fb999999999999a",
    "123456789.25" = "419d6f3455000000",
    "5e-324" = "0000000000000001",
    "1.79769313486232e+308" = "7fefffffffffffff",
    "Inf" = "7ff0000000000000",
    "-Inf" = "fff0000000000000"
  )
  values <- c(
    0,
    -0,
    1,
    0.1,
    123456789.25,
    5e-324,
    .Machine$double.xmax,
    Inf,
    -Inf
  )
  for (i in seq_along(values)) {
    expect_identical(
      lean_value(values[[i]], "float64"),
      sprintf("(Float.ofBits 0x%s)", bits[[i]]),
      label = names(bits)[[i]]
    )
  }
  expect_match(lean_value(NaN, "float64"), "^\\(Float\\.ofBits 0x7ff8")
  # NaN is a value; NA is missing.
  expect_match(lean_option(NaN, "float64"), "^\\(some ")
  expect_identical(lean_option(NA_real_, "float64"), "(none : Option Float)")
})

test_that("strings are written as ASCII Lean literals, whatever their encoding", {
  expect_identical(lean_string("plain"), "\"plain\"")
  expect_identical(lean_string(""), "\"\"")
  expect_identical(lean_string("NA"), "\"NA\"")
  expect_identical(
    lean_string("q\"\\\n\t\r\001\037\177"),
    "\"q\\\"\\\\\\n\\t\\r\\x01\\x1f\\x7f\""
  )
  expect_identical(lean_string("caf\u00e9 \u65e5"), "\"caf\\u00e9 \\u65e5\"")
  expect_identical(lean_string("\u0085"), "\"\\u0085\"")
  # Past the Basic Multilingual Plane, which Lean has no escape for: UTF-8.
  expect_identical(lean_string("\U0001F600"), enc2utf8("\"\U0001F600\""))
  # The same string in latin1 and in UTF-8 is the same literal.
  latin <- iconv("caf\u00e9", "UTF-8", "latin1")
  expect_identical(lean_string(latin), lean_string("caf\u00e9"))
  bytes <- "caf\xe9"
  Encoding(bytes) <- "bytes"
  expect_error(lean_string(bytes), class = "zutable_proof_unsupported_error")
  expect_error(lean_string("\xff\xfe"), class = "zutable_proof_unsupported_error")
  # The same bytes marked UTF-8, refused in any locale; R before 4.3.0
  # rewrote them as "<ff><fe>" in enc2utf8() (#148).
  invalid <- rawToChar(as.raw(c(0xff, 0xfe)))
  Encoding(invalid) <- "UTF-8"
  expect_error(lean_string(invalid), class = "zutable_proof_unsupported_error")
})

test_that("the Lean source is the same in any locale and under any options", {
  sources <- function() {
    lapply(names(translate_plans()), translate_source)
  }
  want <- sources()
  withr::local_locale(c(LC_CTYPE = "C", LC_COLLATE = "C"))
  withr::local_options(OutDec = ",", scipen = -5, digits = 3)
  expect_identical(sources(), want)
})
