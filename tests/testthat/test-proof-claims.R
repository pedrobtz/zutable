# Claims (design §5.4, D15), their tiers (§5.5) and the report (§5.7).
# The tests marked Lean run proof_check() and need a toolchain; the others do
# not.

# Recording ---------------------------------------------------------------

test_that("proof_claim() and proof_assume() record by the query's name, a repeat replaces", {
  withr::defer(claims_clear())
  q <- function(x) x[, .(n = count()), by = g]
  proof_claim(q, "one row per g", !anyDuplicated(g))
  proof_claim(q, "n positive", all(n > 0L))
  proof_claim(q, "one row per g", all_unique(g))
  proof_assume(q, all(!is.na(g)))
  proof_assume(q, all(!is.na(g)))
  got <- claims_of("q")
  expect_identical(
    vapply(got$claims, `[[`, "", "description"),
    c("one row per g", "n positive")
  )
  expect_identical(got$claims[[1L]]$text, "all_unique(g)")
  expect_identical(got$claims[[1L]]$form, "unique")
  expect_identical(vapply(got$assumptions, `[[`, "", "text"), "all(!is.na(g))")
  expect_identical(
    claims_of("other"),
    list(claims = list(), assumptions = list())
  )
  # pkg::name is recorded under name.
  cl <- proof_claim(base::identity, "x", all(TRUE))
  expect_identical(cl$query, "identity")
  expect_output(print(cl), "claim about `identity`")
})

test_that("proof_claim() and proof_assume() refuse what is not a query, description or claim", {
  withr::defer(claims_clear())
  q <- function(x) x[v > 0L]
  expect_error(proof_claim(function(x) x, "d", all(v)), class = "zutable_proof_type_error")
  expect_error(proof_claim(q[[1]], "d", all(v)), class = "zutable_proof_type_error")
  sum2 <- sum
  expect_error(proof_claim(sum2, "d", all(v)), class = "zutable_proof_type_error")
  notq <- 1
  expect_error(proof_claim(notq, "d", all(v)), class = "zutable_proof_type_error")
  expect_error(proof_assume(notq, all(v)), class = "zutable_proof_type_error")
  for (d in list(
    NA_character_,
    character(),
    "",
    1,
    c("a", "b"),
    NULL,
    list("a")
  )) {
    expect_error(proof_claim(q, d, all(v > 0L)), class = "zutable_proof_type_error")
  }
  expect_identical(ls(claims_registry), character())
})

test_that("proof_assume() refuses a query of two tables when it is called (#43)", {
  withr::defer(claims_clear())
  local_no_toolchain()
  pair <- function(x, y) zutable::join(x, y, on = .(g == h))
  s <- list(
    x = zutable::schema(g = string, v = int32),
    y = zutable::schema(h = string, k = int32)
  )
  proof_claim(pair, "v positive", all(v > 0L))
  cnd <- expect_error(
    proof_assume(pair, all(v > 0L)),
    class = "zutable_proof_unsupported_error"
  )
  expect_identical(cnd$kind, "assume")
  # Nothing recorded: proof_check() goes on to look for Lean, the claim intact.
  expect_identical(claims_of("pair")$assumptions, list())
  expect_length(claims_of("pair")$claims, 1L)
  expect_error(proof_check(pair, s), class = "zutable_proof_toolchain_error")
  # A query of one table, and of none, are what they were.
  one <- function(x) x[, .(v)]
  expect_silent(proof_assume(one, all(v > 0L)))
  none <- function() NULL
  expect_error(proof_assume(none, all(v > 0L)), class = "zutable_proof_unsupported_error")
})

test_that("only the claim forms of D15 are accepted", {
  withr::defer(claims_clear())
  q <- function(x) x[v > 0L]
  refused <- alist(
    v > 0L,
    sum(v),
    all(v > 0L, f),
    all(v > 0L, na.rm = TRUE),
    any(),
    !anyDuplicated(g, v),
    !anyDuplicated(g, incomparables = NA),
    !anyDuplicated(),
    anyDuplicated(g),
    anyDuplicated(g) == 0L,
    all_unique(),
    all_unique(a = g),
    all(sum(v) > 0L),
    any(count() > 1L),
    !anyDuplicated(max(v)),
    all_unique(g, mean(v)),
    proof_same(q, q),
    NA,
    TRUE,
    # Vocabulary only (D15): no r().
    all(r(v > 0L, bool)),
    !anyDuplicated(r(nchar(g), int32)),
    all_unique(g, r(seq_along(v), int32))
  )
  for (e in refused) {
    expect_error(
      eval(call("proof_claim", quote(q), "d", e)),
      class = "zutable_proof_claim_error",
      label = deparse(e)
    )
    expect_error(
      eval(call("proof_assume", quote(q), e)),
      class = "zutable_proof_claim_error",
      label = deparse(e)
    )
  }
  expect_identical(ls(claims_registry), character())
  accepted <- alist(
    all(v > 0L),
    any(is.na(g)),
    !anyDuplicated(g),
    !anyDuplicated(upper(g)),
    all_unique(g, v),
    all_unique(g)
  )
  for (e in accepted) {
    expect_no_error(eval(call("proof_claim", quote(q), deparse(e), e)))
  }
})

test_that("zutable types a claim's arguments: a condition is bool, a float64 key groups", {
  s <- zutable::schema(g = string, v = int32, f = bool)
  q <- function(x) x[, .(v, w = v / 2L, g)]
  plan <- zutable::zt_plan(q, s)
  tr <- lean_translate(plan, "q")
  lean <- function(cl) claims_lean(q, s, plan, tr, list(cl), list())
  expect_error(lean(test_claim(all(v))), class = "zutable_proof_claim_error")
  expect_error(lean(test_claim(any(g))), class = "zutable_proof_claim_error")
  # A float64 key is compared as zutable groups it (Stage 5a): on Float by
  # Zt.key64 (NaN with NaN, -0 with 0), on the exact reading as a Rat.
  l <- lean(test_claim(!anyDuplicated(w)))$claims[[1L]]
  expect_match(l$form, "fun (r : Row2) => (ZuProof.Zt.key64 r.w)", fixed = TRUE)
  expect_match(l$exact$form, "fun (r : Exact.Row2) => r.w)", fixed = TRUE)
  expect_null(l$exact_refusal)
  l <- lean(test_claim(all_unique(g, w)))$claims[[1L]]
  expect_match(l$form, "(r.g, (ZuProof.Zt.key64 r.w))", fixed = TRUE)
  expect_match(l$exact$form, "(r.g, r.w)", fixed = TRUE)
  # A claim over sqrt() has no exact reading, and says why.
  l <- lean(test_claim(all(is.na(w) | sqrt(w) >= 0)))$claims[[1L]]
  expect_null(l$exact)
  expect_s3_class(l$exact_refusal, "zutable_proof_unsupported_error")
  expect_identical(l$exact_refusal$fn, "sqrt")
  # A column the result does not have is refused (zuproof#61), whatever the
  # environment holds: here one where `f` is a variable.
  fresh <- new.env(parent = baseenv())
  fresh$f <- TRUE
  expect_error(
    lean(claim_new("q", "f holds", quote(all(f)), fresh, NULL)),
    class = "zutable_proof_claim_error"
  )
  # An aggregate past the syntactic check is refused on the plan: zutable
  # plans it as an aggregate step.
  cl <- test_claim(all(v > 0L))
  cl$args <- list(quote(max(v) > 0L))
  expect_error(lean(cl), class = "zutable_proof_claim_error")
  # An assumption is typed on the input.
  expect_error(
    claims_lean(q, s, plan, tr, list(), list(test_claim(all(w > 0L)))),
    class = "zutable_proof_claim_error"
  )
  expect_no_error(claims_lean(q, s, plan, tr, list(), list(test_claim(all(f)))))
})

test_that("a bare name is a column; a variable of the session is ..x, read at proof_claim() (#61)", {
  withr::defer(claims_clear())
  s <- zutable::schema(v = int32, g = bool)
  qf <- function(x) x[, .(v, w = v / 2L)]
  plan <- zutable::zt_plan(qf, s)
  tr <- lean_translate(plan, "qf")
  # A fresh environment, so that the session plays no part: `f` and `lim`
  # are variables there, and no column of the result.
  env <- new.env(parent = baseenv())
  env$f <- TRUE
  env$lim <- 3L
  lean <- function(expr, assumption = FALSE) {
    cl <- claim_new("qf", "d", expr, env, NULL)
    if (assumption) {
      claims_lean(qf, s, plan, tr, list(), list(cl))
    } else {
      claims_lean(qf, s, plan, tr, list(cl), list())
    }
  }
  refused <- alist(
    all(f),
    all(v > lim),
    any(is.na(vv)),
    !anyDuplicated(f),
    all_unique(v, f),
    all(is.na(w) | w > cast(lim, float64))
  )
  for (e in refused) {
    cnd <- expect_error(
      lean(e),
      class = "zutable_proof_claim_error",
      label = deparse(e)
    )
    expect_identical(cnd$claim, claim_text(e))
  }
  # An assumption's names are the input's columns: g is one, w is not.
  expect_no_error(lean(quote(all(g)), TRUE))
  expect_error(lean(quote(all(w > 0)), TRUE), class = "zutable_proof_claim_error")
  expect_error(lean(quote(all(f)), TRUE), class = "zutable_proof_claim_error")
  # Inf and NaN are numbers, and cast()'s type is no variable.
  expect_no_error(lean(quote(all(is.na(w) | cast(v, float64) < Inf))))
  expect_no_error(lean(quote(any(w != NaN))))
  # ..lim is read once, when the claim is recorded: its value is the
  # constant zutable types.
  cl <- claim_new("qf", "d", quote(all(is.na(v) | v > ..lim)), env, NULL)
  env$lim <- 100L
  expect_identical(cl$values, list(..lim = 3L))
  form <- claims_lean(qf, s, plan, tr, list(cl), list())$claims[[1L]]$form
  expect_match(form, "(ZuProof.Zt.gt r.v (some 3 : Option Int))", fixed = TRUE)
  # A ..x with no variable x is refused when it is recorded.
  expect_error(
    claim_new("qf", "d", quote(all(v > ..nope)), env, NULL),
    class = "zutable_proof_claim_error"
  )
  # Through proof_claim() and proof_assume(): the caller's variable, then.
  lim <- 5L
  proof_claim(qf, "above lim", all(is.na(v) | v > ..lim))
  proof_assume(qf, all(is.na(v) | v < ..lim * 10L))
  lim <- 6L
  got <- claims_of("qf")
  expect_identical(got$claims[[1L]]$values, list(..lim = 5L))
  expect_identical(got$assumptions[[1L]]$values, list(..lim = 5L))
  expect_output(print(got$claims[[1L]]), "  with ..lim = 5L", fixed = TRUE)
  # zutable evaluates the claim with the value recorded: 6 > 5, not 6 > 6.
  res <- qf(zutable::as_zutable(data.frame(v = 6L, g = TRUE), schema = s))
  expect_true(claim_eval(got$claims[[1L]], res))
})

test_that("a ..x value is printed as R source that reads back the same, under any options() (#61)", {
  utf8_session()
  withr::local_options(OutDec = ",", scipen = -5, digits = 3)
  values <- list(
    0.1,
    1 / 3,
    1e-20,
    -2.5e300,
    123456789012,
    # Where R reads decimal without a long double (arm64 macOS, nold),
    # these need hexadecimal to read back.
    .Machine$double.xmin,
    2^-1074,
    -2.5e-310,
    Inf,
    -Inf,
    NaN,
    NA_real_,
    3L,
    -1L,
    NA_integer_,
    NA,
    TRUE,
    "a\"b",
    "\u00e9t\u00e9",
    NA_character_,
    as.Date("2024-01-02"),
    as.Date(NA)
  )
  for (v in values) {
    text <- claim_value_text(v)
    expect_identical(
      eval(parse(text = text, keep.source = FALSE)[[1L]], baseenv()),
      v,
      label = text
    )
  }
  expect_identical(
    claim_values_text(list(..a = 0.1, ..b = 3L, ..c = "x")),
    "..a = 0.1, ..b = 3L, ..c = \"x\""
  )
})

test_that("sum() and mean() of numbers are not modelled: tier 2 runs in R (#35)", {
  s <- zutable::schema(g = string, z = float64, v = int32)
  un <- function(q) lean_translate(zutable::zt_plan(q, s), "q")$unmodelled
  expect_identical(un(function(x) x[, .(m = mean(z))]), "sum")
  expect_identical(un(function(x) x[, .(m = sum(z)), by = g]), "sum")
  expect_identical(un(function(x) x[, .(m = mean(v))]), "sum")
  expect_identical(un(function(x) x[, .(m = sum(v)), by = g]), "sum")
  expect_identical(
    un(function(x) x[, .(n = count()), by = g, having = mean(z) > 0]),
    "sum"
  )
  expect_identical(
    un(function(x) x[, .(m = max(z), n = count(), s = min(v))]),
    character()
  )
  expect_identical(un(function(x) x[, .(w = r(v, int32))]), "r")
  expect_identical(
    un(function(x) x[, .(m = sum(z), w = max(r(v, int32))), by = g]),
    c("r", "sum")
  )
  # No TestN: Sample.lean draws the random tables, which zutable runs.
  q <- function(x) x[, .(mz = mean(z), sz = sum(z), nz = count(z))]
  plan <- zutable::zt_plan(q, s)
  tr <- lean_translate(plan, "q")
  cl <- test_claim(all(is.na(mz) | mz == sz / nz))
  lean <- claims_lean(q, s, plan, tr, list(cl), list())
  files <- check_files(tr, lean, "Qm", 100L, 1L)
  expect_identical(
    names(files),
    c("Query.lean", "Claims.lean", "Sample.lean", "Proof1.lean", "Exact1.lean")
  )
  # Which tier 2 must find: zutable's mean is not the sum over the count
  # on z = c(0.1, 0.2, 0.4) (zuproof#35).
  x <- zutable::as_zutable(
    data.frame(g = "a", z = c(0.1, 0.2, 0.4), v = 1L),
    schema = s
  )
  expect_false(claim_eval(cl, q(x)))
  got <- check_tier2_r(q, s, tr, cl, list(), list(list(x = as.data.frame(x))))
  expect_identical(got$status, "false")
  expect_false(claim_eval(
    cl,
    q(zutable::as_zutable(got$counterexample, schema = s))
  ))
})

test_that("proof_check() refuses a query not passed by name, and bad tests, seed or timeout", {
  withr::defer(claims_clear())
  local_no_toolchain()
  q <- function(x) x[v > 0L]
  s <- zutable::schema(v = int32)
  expect_error(proof_check(function(x) x[v > 0L], s), class = "zutable_proof_type_error")
  expect_error(proof_check(q, 1), class = "zutable_proof_type_error")
  bad <- list(
    NA,
    NA_integer_,
    integer(),
    "1",
    TRUE,
    1.5,
    0,
    -1,
    Inf,
    NaN,
    .Machine$integer.max + 1,
    c(1, 2),
    factor(1),
    list(1)
  )
  for (b in bad) {
    expect_error(proof_check(q, s, tests = b), class = "zutable_proof_type_error")
  }
  for (b in Filter(function(x) !identical(x, 0), bad)) {
    expect_error(proof_check(q, s, seed = b), class = "zutable_proof_type_error")
  }
  # A time limit is whole seconds from 1, or Inf for none (zuproof#22).
  for (b in c(Filter(function(x) !identical(x, Inf), bad), list(-Inf, NULL))) {
    expect_error(proof_check(q, s, timeout = b), class = "zutable_proof_type_error")
  }
  for (ok in list(1, 1L, .Machine$integer.max, Inf)) {
    expect_error(proof_check(q, s, timeout = ok), class = "zutable_proof_toolchain_error")
  }
  # The limits themselves pass the checks, and stop at the toolchain.
  expect_error(proof_check(q, s, tests = 1), class = "zutable_proof_toolchain_error")
  expect_error(
    proof_check(q, s, tests = .Machine$integer.max, seed = .Machine$integer.max),
    class = "zutable_proof_toolchain_error"
  )
  expect_error(proof_check(q, s, seed = 0), class = "zutable_proof_toolchain_error")
})

test_that("check_whole() straddles its limits", {
  max <- .Machine$integer.max
  expect_identical(check_whole(1, "n", 1, NULL), 1L)
  expect_error(check_whole(0, "n", 1, NULL), class = "zutable_proof_type_error")
  expect_identical(check_whole(2L, "n", 1, NULL), 2L)
  expect_identical(check_whole(0, "n", 0, NULL), 0L)
  expect_error(check_whole(-1, "n", 0, NULL), class = "zutable_proof_type_error")
  expect_identical(check_whole(max - 1, "n", 1, NULL), max - 1L)
  expect_identical(check_whole(max, "n", 1, NULL), max)
  expect_error(check_whole(max + 1, "n", 1, NULL), class = "zutable_proof_type_error")
})

# The Lean text -------------------------------------------------------------

test_that("the claims' Lean files are as written", {
  utf8_session()
  files <- claims_text_fixture()
  # v / 2L is a float64: the query has an exact reading, and each claim an
  # ExactN beside its ProofN. No sum() or mean(): tier 2 is Lean's, TestN.
  expect_identical(
    names(files),
    c(
      "Query.lean",
      "Claims.lean",
      paste0(c("Proof", "Exact", "Test"), rep(1:4, each = 3L), ".lean")
    )
  )
  for (f in setdiff(names(files), "Query.lean")) {
    expect_snapshot(cat(files[[f]]))
  }
})

test_that("the claims' Lean files are the same in every locale and under any options()", {
  utf8_session()
  want <- claims_text_fixture()
  withr::local_options(OutDec = ",", scipen = -5, digits = 3)
  expect_identical(claims_text_fixture(), want)
  withr::local_collate("C")
  suppressWarnings(withr::local_locale(c(LC_NUMERIC = "C", LC_COLLATE = "C")))
  expect_identical(claims_text_fixture(), want)
})

# Claims evaluated in R --------------------------------------------------------

test_that("claim_eval() is isTRUE() of base R's form on zutable's values", {
  # The oracle: base R's all(), any() and anyDuplicated() on the columns,
  # computed here by hand, on every core golden result.
  for (path in golden_files("core")) {
    g <- read_golden(path)
    for (case in g$cases) {
      if (is.null(case$expected) || !"g" %in% names(case$expected$types)) {
        next
      }
      x <- golden_table(case$expected)
      df <- as.data.frame(x)
      label <- paste(g$plan, case$table)
      expect_identical(
        claim_eval(test_claim(!anyDuplicated(g)), x),
        anyDuplicated(df$g) == 0L,
        label = label
      )
      expect_identical(
        claim_eval(test_claim(all(g == "a")), x),
        isTRUE(all(df$g == "a")),
        label = label
      )
      expect_identical(
        claim_eval(test_claim(any(is.na(g))), x),
        any(is.na(df$g)),
        label = label
      )
      if ("v" %in% names(df)) {
        expect_identical(
          claim_eval(test_claim(all_unique(g, v)), x),
          anyDuplicated(df[c("g", "v")]) == 0L,
          label = label
        )
      }
    }
  }
})

test_that("claim_eval() is FALSE where zutable raises a value error", {
  x <- zutable::as_zutable(
    data.frame(v = c(1L, 2147483647L)),
    zutable::schema(v = int32)
  )
  expect_false(claim_eval(test_claim(all(v + 1L > v)), x))
  expect_false(claim_eval(test_claim(any(v + 1L > v)), x))
  expect_true(claim_eval(test_claim(all(v - 1L < v)), x))
  empty <- zutable::as_zutable(
    data.frame(v = integer()),
    zutable::schema(v = int32)
  )
  expect_true(claim_eval(test_claim(all(v > 0L)), empty))
  expect_false(claim_eval(test_claim(any(v > 0L)), empty))
  expect_true(claim_eval(test_claim(!anyDuplicated(v)), empty))
})

# Reading what Lean prints -------------------------------------------------

test_that("rsource_read() reads every golden file as R's own parser does", {
  # The oracle: eval(parse()) of the same text, which the golden tests read
  # with; the reader accepts the same text, and nothing else.
  paths <- c(
    golden_path("writer.txt"),
    golden_files("core"),
    golden_files("vocab"),
    golden_files("float64")
  )
  for (path in paths) {
    text <- paste(readLines(path, encoding = "UTF-8"), collapse = "\n")
    expect_identical(
      rsource_read(text),
      read_golden(path),
      label = basename(path)
    )
  }
})

test_that("rsource_read() reads the same under hostile options and locales", {
  text <- paste(
    readLines(golden_path("writer.txt"), encoding = "UTF-8"),
    collapse = "\n"
  )
  want <- rsource_read(text)
  withr::local_options(OutDec = ",", scipen = -5, digits = 3)
  suppressWarnings(withr::local_locale(c(LC_NUMERIC = "C", LC_COLLATE = "C")))
  expect_identical(rsource_read(text), want)
})

test_that("rsource_read() refuses anything ZuProof.RSource does not write", {
  refused <- c(
    "system('touch x')",
    "list(a = 1); list(b = 2)",
    "",
    "x <- 1",
    "list(a = x)",
    "list(a = get('x'))",
    "structure(1, class = 'foo')",
    "structure(1, names = 'Date')",
    "c(1, )",
    "integer(5)",
    "-'a'",
    "list(a = Sys.time())",
    "c(1, 2)[1]",
    "function() 1",
    "(1)",
    "list(a = 1 + 1)",
    "list("
  )
  for (text in refused) {
    expect_error(rsource_read(text), class = "zutable_proof_lean_error", label = text)
  }
  expect_identical(rsource_read("c(-Inf, NaN, -0x1p+3)"), c(-Inf, NaN, -8))
  expect_identical(
    rsource_read("structure(c(-1, NA_real_), class = \"Date\")"),
    structure(c(-1, NA_real_), class = "Date")
  )
})

test_that("check_read_test() reads Plausible's report and the counterexample", {
  s <- zutable::schema(g = string, v = int32, f = not_null(bool))
  tr <- lean_translate(zutable::zt_plan(function(x) x[f], s), "q")
  table <- c(
    "list(",
    "  types = c(\"g\" = \"string\", \"v\" = \"int32\", \"f\" = \"bool\"),",
    "  nullable = c(\"g\" = TRUE, \"v\" = TRUE, \"f\" = FALSE),",
    "  columns = list(",
    "    \"g\" = c(\"\\u{00e9}\", NA_character_),",
    "    \"v\" = c(NA_integer_, -2L),",
    "    \"f\" = c(TRUE, FALSE)",
    "  )",
    ")"
  )
  got <- check_read_test(c("noise", plausible_output(table)), 3L, tr)
  expect_identical(got$status, "false")
  expect_identical(
    got$counterexample,
    data.frame(
      g = c("\u00e9", NA),
      v = c(NA, -2L),
      f = c(TRUE, FALSE),
      stringsAsFactors = FALSE
    )
  )
  expect_identical(
    check_read_test("#zuproof tested 3", 3L, tr)$status,
    "tested"
  )
  expect_identical(
    check_read_test("#zuproof gaveup 3 100", 3L, tr)$status,
    "unknown"
  )
  # Another claim's line, no line, an unfinished or misfit table: Lean did
  # not say what zuproof asked.
  expect_error(
    check_read_test("#zuproof tested 31", 3L, tr),
    class = "zutable_proof_lean_error"
  )
  expect_error(
    check_read_test("error: oops", 3L, tr),
    class = "zutable_proof_lean_error"
  )
  out <- plausible_output(table)
  expect_error(
    check_read_test(out[out != "#zuproof end"], 3L, tr),
    class = "zutable_proof_lean_error"
  )
  other <- sub("\"v\" = \"int32\"", "\"v\" = \"string\"", table, fixed = TRUE)
  expect_error(
    check_read_test(plausible_output(other), 3L, tr),
    class = "zutable_proof_lean_error"
  )
  renamed <- gsub("\"v\"", "\"w\"", table, fixed = TRUE)
  expect_error(
    check_read_test(plausible_output(renamed), 3L, tr),
    class = "zutable_proof_lean_error"
  )
  short <- sub("NA_integer_, -2L", "NA_integer_", table, fixed = TRUE)
  expect_error(
    check_read_test(plausible_output(short), 3L, tr),
    class = "zutable_proof_lean_error"
  )
  # The types right, the columns named otherwise or of another R type.
  named <- sub("\"v\" = c(NA", "\"w\" = c(NA", table, fixed = TRUE)
  expect_error(
    check_read_test(plausible_output(named), 3L, tr),
    class = "zutable_proof_lean_error"
  )
  typed <- sub("NA_integer_, -2L", "\"a\", \"b\"", table, fixed = TRUE)
  expect_error(
    check_read_test(plausible_output(typed), 3L, tr),
    class = "zutable_proof_lean_error"
  )
  dated <- sub("NA_integer_, -2L", "NA_real_, -2", table, fixed = TRUE)
  expect_error(
    check_read_test(plausible_output(dated), 3L, tr),
    class = "zutable_proof_lean_error"
  )
  # An NA in a NOT NULL column: not an input of the schema, which zutable
  # would refuse outside the replay's handler (zuproof#40).
  na <- sub("c(TRUE, FALSE)", "c(TRUE, NA)", table, fixed = TRUE)
  expect_error(
    check_read_test(plausible_output(na), 3L, tr),
    class = "zutable_proof_lean_error"
  )
})

test_that("tier 2 in R discards a table the assumptions reject, and shrinks within them", {
  q <- function(x) x[, .(v)]
  s <- zutable::schema(v = int32)
  tab <- function(v) list(x = data.frame(v = v))
  cl <- test_claim(all(v > 0L))
  some_big <- test_claim(any(v > 3L))
  # Each table fails the claim; only the second meets the assumption.
  samples <- list(tab(c(-1L, 2L)), tab(c(-1L, 5L, 2L)))
  got <- check_tier2_r(q, s, NULL, cl, list(some_big), samples[1L])
  expect_identical(got, list(status = "unknown"))
  got <- check_tier2_r(q, s, NULL, cl, list(some_big), samples)
  expect_identical(got$status, "false")
  # Shrunk to the rows the claim and the assumption both need.
  expect_identical(got$counterexample, data.frame(v = c(-1L, 5L)))
  # Without the assumption, one row is enough.
  got <- check_tier2_r(q, s, NULL, cl, list(), samples)
  expect_identical(got$counterexample, data.frame(v = -1L))
  # A table the claim holds on, beside one the assumptions reject: tested.
  ok <- list(tab(c(-1L, 2L)), tab(c(1L, 4L)))
  got <- check_tier2_r(q, s, NULL, cl, list(some_big), ok)
  expect_identical(got, list(status = "tested"))
})

test_that("the replay says whether zutable's result fails the claim (#45)", {
  q <- function(x) x[, .(v)]
  s <- zutable::schema(v = int32)
  tr <- lean_translate(zutable::zt_plan(q, s), "q")
  cl <- test_claim(all(v > 0L))
  # A counterexample zutable does not confirm (a bug in the model) is not
  # reported as violated.
  expect_identical(
    check_replay(q, s, tr, data.frame(v = 1L), cl),
    list(violated = FALSE, error = NULL)
  )
  expect_identical(
    check_replay(q, s, tr, data.frame(v = -1L), cl),
    list(violated = TRUE, error = NULL)
  )
})

test_that("a table Lean prints is refused where a column has the other class than its type (#45)", {
  s <- zutable::schema(d = date, f = float64)
  tr <- lean_translate(zutable::zt_plan(function(x) x[, .(d, f)], s), "q")
  table <- function(d, f) {
    c(
      "list(",
      "  types = c(\"d\" = \"date\", \"f\" = \"float64\"),",
      "  nullable = c(\"d\" = TRUE, \"f\" = TRUE),",
      "  columns = list(",
      sprintf("    \"d\" = %s,", d),
      sprintf("    \"f\" = %s", f),
      "  )",
      ")"
    )
  }
  dates <- "structure(c(1, NA_real_), class = \"Date\")"
  got <- check_read_test(plausible_output(table(dates, "c(1, 2)")), 3L, tr)
  expect_identical(
    got$counterexample,
    data.frame(d = structure(c(1, NA), class = "Date"), f = c(1, 2))
  )
  # The same doubles, the date without its class, or the float64 with it.
  expect_error(
    check_read_test(
      plausible_output(table("c(1, NA_real_)", "c(1, 2)")),
      3L,
      tr
    ),
    class = "zutable_proof_lean_error"
  )
  expect_error(
    check_read_test(
      plausible_output(table(dates, "structure(c(1, 2), class = \"Date\")")),
      3L,
      tr
    ),
    class = "zutable_proof_lean_error"
  )
})

test_that("tier 2 in R and the replay count a failing r() as no result, and keep R's own error (#40)", {
  s <- zutable::schema(v = int32)
  tab <- function(v) list(x = data.frame(v = v))
  cl <- test_claim(all(is.na(w) | w > -100L))
  tr <- list(inputs = list(list(name = "x")))
  # A column of the wrong length: zutable_type_error, no result.
  q_short <- function(x) x[, .(w = r(v[-1L], int32))]
  short <- list(tab(1L), tab(c(1L, 2L, 3L)), tab(integer()))
  expect_error(
    q_short(zutable::as_zutable(short[[1L]]$x, schema = s)),
    class = "zutable_type_error"
  )
  expect_identical(
    check_tier2_r(q_short, s, NULL, cl, list(), short),
    list(status = "tested")
  )
  expect_identical(
    check_replay(q_short, s, tr, short[[2L]]$x, cl)$violated,
    FALSE
  )
  # The R code's own error: no result, the first one kept on the claim,
  # classed, its parent the condition R raised.
  q_stop <- function(x) {
    x[, .(w = r(if (anyNA(v)) stop("boom") else v, int32))]
  }
  stops <- list(tab(c(1L, NA)), tab(c(2L, 3L)), tab(NA_integer_))
  got <- check_tier2_r(q_stop, s, NULL, cl, list(), stops)
  expect_identical(got$status, "tested")
  expect_s3_class(got$r_error, "zutable_proof_r_error")
  expect_s3_class(got$r_error, "zutable_proof_error")
  expect_s3_class(got$r_error$parent, "simpleError")
  expect_identical(conditionMessage(got$r_error$parent), "boom")
  expect_identical(got$r_error$input, stops[[1L]])
  # Only failing tables: no result on any, nothing kept from the others.
  got <- check_tier2_r(q_stop, s, NULL, cl, list(), stops[c(1L, 3L)])
  expect_identical(got$status, "tested")
  # A table that fails the claim is still found, and shrunk past the rows
  # on which the R code fails.
  neg <- test_claim(all(w > 0L))
  got <- check_tier2_r(q_stop, s, NULL, neg, list(), list(tab(c(5L, -1L))))
  expect_identical(got$status, "false")
  expect_identical(got$counterexample, data.frame(v = -1L))
  # The replay: no result, the error's message, nothing raised.
  replay <- check_replay(q_stop, s, tr, data.frame(v = NA_integer_), cl)
  expect_false(replay$violated)
  expect_match(replay$error, "boom", fixed = TRUE)
})

# The report -------------------------------------------------------------------

test_that("the report prints each claim's status, and a tested claim never as proven", {
  ce <- data.frame(g = "a", v = NA_integer_, stringsAsFactors = FALSE)
  own <- c("propext", "Classical.choice", "Quot.sound")
  sqrt_refused <- tryCatch(
    zt_proof_abort(
      "unsupported",
      paste(
        "node 2 calls `sqrt`, which has no exact reading: its value needs",
        "the real numbers, not the rationals (design D20)"
      ),
      kind = "exact",
      fn = "sqrt",
      node = 2L
    ),
    zutable_proof_unsupported_error = identity
  )
  report <- structure(
    list(
      query = "by_g",
      status = c(
        a = "proven",
        b = "proven",
        m = "proven",
        c = "tested",
        d = "tested",
        e = "false",
        f = "unknown",
        g = "false"
      ),
      claims = list(
        list(
          description = "one row per g",
          claim = "!anyDuplicated(g)",
          status = "proven",
          reading = "float",
          axioms = own
        ),
        list(
          description = "loss never negative",
          claim = "all(is.na(loss) | loss >= 0)",
          status = "proven",
          reading = "exact",
          axioms = c(own, "ZuProof.float64_exact")
        ),
        # The exact reading of a float64 computed from int32 inputs: no
        # float64_exact, so the report says what the reading leaves out.
        list(
          description = "mean is small",
          claim = "all(m < 1e10)",
          status = "proven",
          reading = "exact",
          axioms = own
        ),
        list(
          description = "n positive",
          claim = "all(n > 0L)",
          status = "tested"
        ),
        list(
          description = "a root is positive",
          claim = "all(sqrt(x) >= 0)",
          status = "tested",
          refused = sqrt_refused
        ),
        list(
          description = "v is never NA",
          claim = "all(!is.na(v))",
          status = "false",
          counterexample = ce,
          replay = list(violated = TRUE, error = NULL)
        ),
        list(
          description = "keys",
          claim = "all_unique(g, v)",
          status = "unknown"
        ),
        list(
          description = "model bug",
          claim = "all(v > 0L)",
          status = "false",
          counterexample = ce[0, ],
          replay = list(violated = FALSE, error = NULL)
        )
      ),
      assumptions = "all(!is.na(g))",
      seed = 1L,
      tests = 100L
    ),
    class = "zutable_proof_report"
  )
  expect_snapshot(print(report))
  out <- utils::capture.output(print(report))
  # Each claim's line says its status, and no other.
  for (cl in report$claims) {
    line <- out[startsWith(out, paste0("  ", cl$description, " "))]
    expect_length(line, 1L)
    detail <- trimws(substring(line, nchar(cl$description) + 3L))
    expect_identical(sub(":.*$", "", detail), cl$status)
  }
  # A proven claim, and only one, is followed by its axioms: Lean's own
  # left out, float64_exact with its gloss.
  axioms <- which(startsWith(out, "    axioms: "))
  expect_identical(
    out[axioms - 1L],
    grep("proven$", out, value = TRUE)
  )
  expect_identical(
    out[axioms],
    c(
      "    axioms: none beyond Lean's own",
      paste(
        "    axioms: ZuProof.float64_exact (float64 read as exact rationals:",
        "no rounding, NaN or infinities)"
      ),
      "    axioms: none beyond Lean's own"
    )
  )
  expect_identical(
    out[axioms[[3L]] + 1L],
    paste(
      "    exact reading: float64 read as exact rationals: no rounding, NaN",
      "or infinities"
    )
  )
  expect_false(any(startsWith(out[axioms[1:2] + 1L], "    exact reading")))
  expect_false(any(grepl("propext|Quot.sound|Classical.choice", out)))
  # The refusal is printed under its claim, the call named.
  at <- grep("a root is positive", out, fixed = TRUE)
  expect_match(out[[at]], "tested: no counterexample in 100 random tables")
  expect_match(out[[at + 1L]], "^    no proof: node 2 calls `sqrt`")
  empty <- report
  empty$claims <- list()
  expect_snapshot(print(empty))
})

test_that("the report prints tier 2 after a proof on the exact reading, and a claim's ..x values (D31, #58, #61)", {
  own <- c("propext", "Classical.choice", "Quot.sound")
  ce <- data.frame(x = 1e17)
  exact <- c(own, "ZuProof.float64_exact")
  report <- structure(
    list(
      query = "q_inc",
      status = c(a = "proven", b = "false", c = "proven"),
      claims = list(
        list(
          description = "at least x",
          claim = "all(is.na(x) | y >= x)",
          status = "proven",
          reading = "exact",
          axioms = exact,
          tier2 = "tested",
          values = list(..lim = 3L, ..eps = 0.1)
        ),
        list(
          description = "one more",
          claim = "all(is.na(x) | y - x == 1)",
          status = "false",
          reading = "exact",
          axioms = exact,
          tier2 = "false",
          note = "proven on the exact reading only",
          counterexample = ce,
          replay = list(violated = TRUE, error = NULL)
        ),
        # A counterexample zutable does not confirm: still proven, and the
        # disagreement printed.
        list(
          description = "model bug",
          claim = "all(is.na(x) | y > x)",
          status = "proven",
          reading = "exact",
          axioms = exact,
          tier2 = "false",
          counterexample = ce,
          replay = list(violated = FALSE, error = NULL)
        )
      ),
      assumptions = character(),
      seed = 1L,
      tests = 100L
    ),
    class = "zutable_proof_report"
  )
  out <- utils::capture.output(print(report))
  at <- grep("^  at least x", out)
  expect_match(out[[at]], "proven$")
  expect_identical(out[[at + 1L]], "    with ..lim = 3L, ..eps = 0.1")
  expect_match(out[[at + 2L]], "^    axioms: ZuProof.float64_exact")
  expect_identical(
    out[[at + 3L]],
    "    tested: no counterexample in 100 random tables"
  )
  at <- grep("^  one more", out)
  expect_match(out[[at]], "false, proven on the exact reading only$")
  expect_false(any(startsWith(out[at + 1:3], "    axioms")))
  expect_identical(out[[at + 1L]], "    counterexample:")
  at <- grep("^  model bug", out)
  expect_match(out[[at]], "proven$")
  expect_match(out[[at + 1L]], "^    axioms: ZuProof.float64_exact")
  expect_identical(out[[at + 2L]], "    counterexample:")
  expect_match(out[[at + 5L]], "the Lean model and zutable disagree")
})

# In Lean ---------------------------------------------------------------------

test_that("known-true claims are proven by the automatic script (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32, f = not_null(bool))
  by_g <- function(x) x[f, .(s = sum(v), n = count()), by = g]
  proof_claim(by_g, "one row per g", !anyDuplicated(g))
  proof_claim(by_g, "every group has a row", all(n >= 1L))
  proof_claim(by_g, "one row per g, as all_unique()", all_unique(g))
  pos <- function(x) x[v > 0L, .(v, g)]
  proof_claim(pos, "v is positive", all(v > 0L))
  total <- function(x) x[, .(n = count(), m = count())]
  proof_claim(total, "some row counts the table", any(n >= 0L))
  proof_claim(total, "n is m", all(n == m))
  for (q in c("by_g", "pos", "total")) {
    r <- eval(call("proof_check", as.name(q), s, seed = 1L))
    expect_identical(
      unname(r$status),
      rep("proven", length(r$status)),
      label = q
    )
    # What lake was given: the theorem on disk states the claim, and lake
    # built it; no test ran.
    dir <- file.path(r$project, "Checks", lean_module(q))
    for (i in seq_along(r$claims)) {
      proof <- readLines(
        file.path(dir, sprintf("Proof%d.lean", i)),
        encoding = "UTF-8"
      )
      expect_true(any(grepl(
        sprintf("theorem claim%d_holds", i),
        proof,
        fixed = TRUE
      )))
      statement <- strsplit(r$claims[[i]]$statement, "\n", fixed = TRUE)[[1L]]
      expect_true(all(trimws(statement) %in% trimws(sub(" := by$", "", proof))))
    }
    args <- vapply(r$log, function(l) paste(l$args, collapse = " "), "")
    expect_identical(
      args,
      c(
        "build ZuProof zuproof_kernel",
        sprintf("build Checks.%s.Claims", lean_module(q)),
        sprintf("build Checks.%s.Proof%d", lean_module(q), seq_along(r$claims)),
        sprintf(
          "exe zuproof_kernel --requests Checks/%s/Axioms.txt",
          lean_module(q)
        )
      )
    )
    expect_identical(vapply(r$log, `[[`, 0L, "status"), rep(0L, length(r$log)))
  }
})

test_that("a known-false claim's counterexample, run through zutable, violates it (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32, f = not_null(bool))
  by_g <- function(x) x[f, .(s = sum(v), n = count()), by = g]
  proof_claim(by_g, "every group has two rows", all(n >= 2L))
  proof_claim(by_g, "no group is b", all(g != "b"))
  proof_claim(by_g, "some group is a", any(g == "a"))
  proof_claim(by_g, "a group's count is unique", !anyDuplicated(n))
  proof_assume(by_g, all(!is.na(g)))
  r <- proof_check(by_g, s, seed = 20261211L)
  expect_identical(unname(r$status), rep("false", 4L))
  for (cl in r$claims) {
    ce <- cl$counterexample
    expect_s3_class(ce, "data.frame")
    expect_identical(names(ce), c("g", "v", "f"))
    expect_false(anyNA(ce$f))
    expect_false(anyNA(ce$g))
    # The round trip: zutable, run on the counterexample, gives a result on
    # which the claim fails.
    x <- zutable::as_zutable(ce, schema = s)
    res <- by_g(x)
    cls <- claims_of("by_g")$claims
    k <- match(cl$description, vapply(cls, `[[`, "", "description"))
    expect_false(claim_eval(cls[[k]], res), label = cl$description)
    expect_identical(cl$replay, list(violated = TRUE, error = NULL))
    # Shrunk: no row can go, so a reader that lost one would not have a
    # counterexample.
    for (i in seq_len(nrow(ce))) {
      smaller <- zutable::as_zutable(ce[-i, , drop = FALSE], schema = s)
      expect_true(claim_eval(cls[[k]], by_g(smaller)), label = cl$description)
    }
  }
  expect_identical(r$assumptions, "all(!is.na(g))")
  expect_output(print(r), "counterexample")
})

test_that("claims the script cannot close are tested, never proven (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32, f = bool)
  # True, but each needs a lemma the script does not have: a group of a
  # projected table is not empty; a square is positive.
  regroup <- function(x) x[, .(w = v)][, .(n = count()), by = w]
  proof_claim(regroup, "every group has a row", all(n >= 1L))
  square <- function(x) x[v > 0L, .(w = v * v)]
  proof_claim(square, "a square is positive", all(w > 0L))
  for (q in c("regroup", "square")) {
    r <- eval(call("proof_check", as.name(q), s, tests = 50L, seed = 7L))
    expect_identical(unname(r$status), "tested", label = q)
    expect_identical(
      vapply(r$log, function(l) l$args[[1L]], ""),
      c("build", "build", "build", "lean"),
      label = q
    )
    expect_identical(r$log[[3L]]$status, 1L)
    out <- utils::capture.output(print(r))
    expect_false(any(grepl("proven$", out)))
    expect_match(out[[2L]], "tested: no counterexample in 50 random tables")
  }
})

test_that("assumptions no random table meets leave a claim unknown (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32, f = bool)
  maxes <- function(x) x[, .(v = max(v)), by = g]
  proof_claim(maxes, "one row per g and v", all_unique(g, v))
  # The generators never draw 100, and an empty table has no row with it.
  proof_assume(maxes, any(v == 100L))
  r <- proof_check(maxes, s, tests = 20L, seed = 3L)
  expect_identical(unname(r$status), "unknown")
})

test_that("D15: R's isTRUE() and Lean's decide agree on every golden result (Lean)", {
  dir <- lean_built()
  specs <- list(
    list(
      set = "core",
      plan = "filter_f",
      claims = alist(
        all(f),
        any(v > 0L),
        !anyDuplicated(g),
        all_unique(g, v),
        all(is.na(v) | v >= 0L),
        any(is.na(g))
      )
    ),
    list(
      set = "core",
      plan = "project_v_key",
      claims = alist(
        !anyDuplicated(key),
        all_unique(v, key),
        all(v + 1L > v),
        any(v * 2L > 0L),
        all(v - 1L < v)
      )
    ),
    list(
      set = "core",
      plan = "sum_count_by_g",
      claims = alist(
        !anyDuplicated(g),
        all(n >= 2L),
        any(n > 1L),
        all_unique(g, n)
      )
    ),
    list(
      set = "core",
      plan = "count_by_f",
      claims = alist(any(f), all(n >= 1L), !anyDuplicated(f))
    ),
    list(
      set = "core",
      plan = "sum_count_all",
      claims = alist(any(n == 0L), all(n >= 0L), !anyDuplicated(n))
    ),
    list(
      set = "vocab",
      plan = "date_arith",
      claims = alist(
        !anyDuplicated(p),
        all(p == q),
        any(n > 0L),
        all_unique(p, m)
      )
    ),
    list(
      set = "vocab",
      plan = "concat",
      claims = alist(
        !anyDuplicated(r2),
        all(nchar(r3) >= 1L),
        any(starts_with(r3, "a"))
      )
    ),
    list(
      set = "vocab",
      plan = "keys",
      claims = alist(all_unique(y, b), all(b == b2 | is.na(b)), any(n > 1L))
    ),
    list(
      set = "vocab",
      plan = "eq",
      claims = alist(
        any(rs),
        all(is.na(rb) | rb | !rb),
        all_unique(rb, ri, rs, rd)
      )
    ),
    # float64 (Stage 5a): keys as zutable groups them, NaN, -0 and NA.
    list(
      set = "float64",
      plan = "by_x",
      claims = alist(
        !anyDuplicated(x),
        !anyDuplicated(s),
        all_unique(n, x),
        all(n >= 2L),
        any(s > 1),
        all(is.na(s) | s >= -1)
      )
    ),
    list(
      set = "float64",
      plan = "sum_mean",
      claims = alist(
        !anyDuplicated(sm),
        all_unique(b, mn),
        all(is.na(mn) | mn < 1),
        any(sm == sm)
      )
    )
  )
  got <- claims_decided(dir, specs)
  expect(
    identical(got$status, 0L),
    paste(c("Lean failed:", utils::tail(got$output, 40L)), collapse = "\n")
  )
  expect_identical(names(got$lean), names(got$r))
  expect_identical(got$lean, got$r)
  # Both outcomes occur, so the comparison could tell them apart.
  expect_true(any(got$r) && !all(got$r))
  expect_gt(length(got$r), 200L)
})

test_that("a claim over sqrt() is refused on that claim, tested, and the others proven (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, x = float64)
  squares <- function(t) t[!is.na(g), .(g, x, r = x * x)]
  proof_claim(
    squares,
    "a square's root is not negative",
    all(is.na(r) | sqrt(r) >= 0)
  )
  proof_claim(squares, "g is never NA", all(!is.na(g)))
  proof_claim(squares, "x is x", all(is.na(x) | x == x))
  # sqrt() in the query: no claim about it has an exact reading.
  roots <- function(t) t[, .(g, s = sqrt(x))]
  proof_claim(roots, "s is s", all(is.na(s) | s == s))
  r <- proof_check(squares, s, tests = 30L, seed = 5L)
  expect_identical(unname(r$status), c("tested", "proven", "proven"))
  cnd <- r$claims[[1L]]$refused
  expect_s3_class(cnd, "zutable_proof_unsupported_error")
  expect_identical(cnd$fn, "sqrt")
  expect_identical(r$claims[[2L]]$reading, "float")
  expect_identical(r$claims[[3L]]$reading, "exact")
  expect_null(r$claims[[2L]]$refused)
  # Tier 1 on Float, no exact reading to try, then, after every claim's
  # tier 1 and Lean's kernel on the proofs, tier 2.
  args <- vapply(r$log, function(l) paste(l$args, collapse = " "), "")
  mod <- lean_module("squares")
  expect_identical(
    args,
    c(
      "build ZuProof zuproof_kernel",
      sprintf("build Checks.%s.%s", mod, c("Claims", "Proof1", "Proof2")),
      sprintf("build Checks.%s.%s", mod, c("Proof3", "Exact3")),
      sprintf("exe zuproof_kernel --requests Checks/%s/Axioms.txt", mod),
      sprintf("lean Checks/%s/%s.lean", mod, c("Test1", "Test3"))
    )
  )
  expect_false(any(grepl("Exact1", args, fixed = TRUE)))
  out <- utils::capture.output(print(r))
  at <- grep("a square's root", out, fixed = TRUE)
  expect_match(out[[at + 1L]], "^    no proof: .*`sqrt`")
  r <- proof_check(roots, s, tests = 30L, seed = 5L)
  expect_identical(unname(r$status), "tested")
  expect_identical(r$claims[[1L]]$refused$fn, "sqrt")
})

test_that("a float64 claim false only on NaN or an infinity is found false, and replays (Lean)", {
  local_check_env()
  s <- zutable::schema(x = float64)
  # sqrt(x * 0) is 0 (or -0) for every finite x, NaN for NaN and the
  # infinities; the exact reading would need sqrt(), so tier 2 decides.
  zeroes <- function(t) t[, .(x, z = sqrt(x * 0))]
  proof_claim(zeroes, "sqrt(x * 0) is 0", all(is.na(z) | z == 0))
  r <- proof_check(zeroes, s, tests = 100L, seed = 11L)
  expect_identical(unname(r$status), "false")
  ce <- r$claims[[1L]]$counterexample
  expect_true(any(is.nan(ce$x) | is.infinite(ce$x)))
  # The round trip: zutable on the counterexample fails the claim.
  expect_identical(r$claims[[1L]]$replay, list(violated = TRUE, error = NULL))
  res <- zeroes(zutable::as_zutable(ce, schema = s))
  expect_false(claim_eval(claims_of("zeroes")$claims[[1L]], res))
})

test_that("claims after distinct, order, limit and join() are proven (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32)
  y <- zutable::schema(h = string, k = int32)
  # A sort keeps every row, a limit and distinct some of them, a join
  # pairs rows of its inputs (the lemmas of ZuProof/Lemmas.lean).
  top <- function(x) x[v > 0L, .(g, v), order = v, limit = 3]
  proof_claim(top, "v is positive", all(v > 0L))
  dropped <- function(x) x[!is.na(g), .(g), order = desc(v)]
  proof_claim(dropped, "g is never NA", all(!is.na(g)))
  keys <- function(x) x[, .(g), distinct = TRUE]
  proof_claim(keys, "one row per g", !anyDuplicated(g))
  pairs <- function(x) x[v > 0L, .(g, v), distinct = TRUE]
  proof_claim(pairs, "one row per g and v", all_unique(g, v))
  proof_claim(pairs, "v is positive", all(v > 0L))
  matched <- function(x, y) {
    zutable::join(x, y, on = .(g == h), how = "semi", na_equal = FALSE)
  }
  proof_claim(matched, "a matched key is never NA", all(!is.na(g)))
  both <- function(x, y) zutable::join(x[v > 0L], y[k > 0L], on = .(g == h))
  proof_claim(both, "v and k are positive", all(v > 0L & k > 0L))
  ys <- function(x, y) {
    zutable::join(x, y[k > 0L], on = .(g == h), how = "right")
  }
  proof_claim(ys, "k is positive", all(k > 0L))
  for (q in c("top", "dropped", "keys", "pairs")) {
    r <- eval(call("proof_check", as.name(q), s, seed = 1L))
    expect_identical(
      unname(r$status),
      rep("proven", length(r$status)),
      label = q
    )
  }
  for (q in c("matched", "both", "ys")) {
    r <- eval(call("proof_check", as.name(q), list(x = s, y = y), seed = 1L))
    expect_identical(unname(r$status), "proven", label = q)
  }
})

test_that("a false claim after a join replays through zutable on both tables (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32)
  y <- zutable::schema(h = string, k = int32)
  # na_equal = TRUE by default: a missing key matches a missing key.
  inner <- function(x, y) zutable::join(x, y, on = .(g == h))
  proof_claim(inner, "a matched key is never NA", all(!is.na(g)))
  r <- proof_check(inner, list(x = s, y = y), seed = 20261211L)
  expect_identical(unname(r$status), "false")
  ce <- r$claims[[1L]]$counterexample
  expect_named(ce, c("x", "y"))
  expect_true(anyNA(ce$x$g))
  expect_true(anyNA(ce$y$h))
  expect_identical(r$claims[[1L]]$replay, list(violated = TRUE, error = NULL))
  res <- inner(
    zutable::as_zutable(ce$x, schema = s),
    zutable::as_zutable(ce$y, schema = y)
  )
  expect_false(claim_eval(claims_of("inner")$claims[[1L]], res))
})
