# User translations for r() nodes (design §5.6, D17 to D19, D21): the three
# levels, lean_as() and its differential test, proof_check(lean = ), and tier 2
# in R for a query with an r() node Lean does not model. The tests marked
# Lean run proof_check() or Lean and need a toolchain; the others do not.

# lean_as() --------------------------------------------------------------------

test_that("lean_as() records a translation by the function's name, a repeat replaces", {
  withr::defer(lean_as_clear())
  absolute <- function(x) abs(x)
  rec <- lean_as(absolute, "Fixture.absolute", type = float64(float64))
  expect_s3_class(rec, "zutable_proof_lean_as")
  expect_identical(rec$fn, "absolute")
  expect_identical(rec$definition, "Fixture.absolute")
  expect_identical(rec$args, "float64")
  expect_identical(rec$result, "float64")
  expect_identical(lean_as_of("absolute")$f, absolute)
  lean_as(absolute, "Fixture.other", type = float64(float64))
  expect_identical(lean_as_of("absolute")$definition, "Fixture.other")
  two <- function(x, y) x
  rec <- lean_as(two, "A.b_1'", type = int32(int32, string))
  expect_identical(rec$args, c("int32", "string"))
  expect_identical(rec$result, "int32")
  expect_output(print(rec), "two.*A.b_1'.*int32\\(int32, string\\)")
  rec <- zutable::lean_as(two, "A.b", type = date(date, bool))
  expect_identical(rec$args, c("date", "bool"))
  # `_` starts a part, but is not one on its own (zuproof#41).
  for (name in c("_x.b", "A._b", "A.__", "A.b_")) {
    rec <- lean_as(two, name, type = int32(int32, string))
    expect_identical(rec$definition, name)
  }
})

test_that("lean_as() refuses what is not a function, a Lean name or a signature", {
  withr::defer(lean_as_clear())
  f <- function(x) x
  expect_error(
    lean_as(function(x) x, "A.b", float64(float64)),
    class = "zutable_proof_type_error"
  )
  notfun <- 1
  expect_error(
    lean_as(notfun, "A.b", float64(float64)),
    class = "zutable_proof_type_error"
  )
  bad_names <- list(
    NA_character_,
    character(),
    c("A.b", "A.c"),
    "",
    1,
    "A..b",
    ".A",
    "A.",
    "1A",
    "A b",
    "A.é",
    "A.def",
    "A.«b»",
    # Lean reads `_` as a hole (zuproof#41).
    "_",
    "_.b",
    "A._",
    "A._.b"
  )
  for (b in bad_names) {
    expect_error(lean_as(f, b, float64(float64)), class = "zutable_proof_type_error")
  }
  bad_types <- list(
    quote(float64),
    quote(float64()),
    quote(float64(int64)),
    quote(timestamp(float64)),
    quote(float64(float64(int32))),
    quote(float64(x = float64)),
    quote(f(float64))
  )
  for (b in bad_types) {
    expect_error(
      eval(bquote(lean_as(f, "A.b", type = .(b)))),
      class = "zutable_proof_type_error",
      label = deparse(b)
    )
  }
  expect_null(lean_as_of("f"))
})

# Levels -----------------------------------------------------------------------

test_that("an r() node is level 2 under lean_as(), 3 for a vocabulary body, else 1", {
  withr::defer(lean_as_clear())
  s <- zutable::schema(g = string, x = float64, y = float64, v = int32)
  gain <- function(x, y) ifelse(y - x > 0, y - x, 0)
  counter <- function(v) seq_along(v)
  absolute <- function(x) abs(x)
  lean_as(absolute, "Fixture.absolute", type = float64(float64))
  q <- function(t) {
    t[, .(
      a = r(absolute(x), float64),
      b = r(gain(x, y), float64),
      c = r(counter(v), int32),
      d = r(gain(y = y, x = x), float64),
      e = r(cumsum(v), int32)
    )]
  }
  tr <- lean_translate(zutable::zt_plan(q, s), "q", env = environment())
  levels <- vapply(tr$rnodes, `[[`, 0L, "level")
  names(levels) <- vapply(tr$rnodes, `[[`, "", "text")
  expect_identical(
    levels,
    c(
      "r(absolute(x), float64)" = 2L,
      "r(gain(x, y), float64)" = 3L,
      "r(counter(v), int32)" = 1L,
      "r(gain(y = y, x = x), float64)" = 3L,
      "r(cumsum(v), int32)" = 1L
    )
  )
  # Under another name, or another function under the same name, lean_as()
  # does not apply.
  absolute <- function(x) abs(x) + 0
  tr <- lean_translate(zutable::zt_plan(q, s), "q", env = environment())
  expect_identical(tr$rnodes[[1L]]$level, 3L)
  # Without an environment to resolve names in, every node is level 1.
  tr <- lean_translate(zutable::zt_plan(q, s), "q")
  expect_true(all(vapply(tr$rnodes, `[[`, 0L, "level") == 1L))
  # A primitive: its arguments are the columns in the order of the call,
  # bare and unnamed.
  lean_as(`%%`, "Fixture.fmod", type = float64(float64, float64))
  q <- function(t) t[, .(a = r(y %% x, float64), b = r(x %% y, float64))]
  tr <- lean_translate(zutable::zt_plan(q, s), "q", env = environment())
  expect_identical(lapply(tr$rnodes, `[[`, "level"), list(2L, 2L))
  expect_identical(
    lapply(tr$rnodes, `[[`, "cols"),
    list(c("y", "x"), c("x", "y"))
  )
  q <- function(t) t[, .(a = r(`%%`(e1 = y, e2 = x), float64))]
  expect_error(
    lean_translate(zutable::zt_plan(q, s), "q", env = environment()),
    class = "zutable_proof_type_error"
  )
})

test_that("a lean_as() function called on other than its signature's columns is refused", {
  withr::defer(lean_as_clear())
  s <- zutable::schema(x = float64, v = int32)
  absolute <- function(x) abs(x)
  lean_as(absolute, "Fixture.absolute", type = float64(float64))
  refused <- list(
    function(t) t[, .(a = r(absolute(v), float64))],
    function(t) t[, .(a = r(absolute(x * 2), float64))],
    function(t) t[, .(a = r(absolute(x), int32))],
    function(t) t[, .(a = r(absolute(x, x), float64))]
  )
  for (q in refused) {
    expect_error(
      lean_translate(zutable::zt_plan(q, s), "q", env = environment()),
      class = "zutable_proof_type_error"
    )
  }
})

# The differential test's comparison (D21) -------------------------------------

test_that("outputs compare bit for bit, all NaNs equal and NA apart from NaN", {
  bits <- function(hex) {
    readBin(
      rev(as.raw(strtoi(substring(hex, seq(1, 15, 2), seq(2, 16, 2)), 16L))),
      "double"
    )
  }
  payload_nan <- bits("7ff8000000000123")
  expect_true(is.nan(payload_nan))
  expect_false(identical(writeBin(payload_nan, raw()), writeBin(NaN, raw())))
  a <- c(NA, NaN, NaN, 0, 0, -0, 1, Inf, NA, 2^-1074, 1)
  b <- c(NA, NaN, payload_nan, 0, -0, -0, 1, Inf, NaN, 2^-1074, 1 + 2^-52)
  expect_identical(
    diff_same(a, b, "float64"),
    c(TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, TRUE, TRUE, FALSE, TRUE, FALSE)
  )
  expect_identical(
    diff_same(c(NA, 1L, 2L, NA), c(NA, 1L, 3L, 0L), "int32"),
    c(TRUE, TRUE, FALSE, FALSE)
  )
  expect_identical(
    diff_same(c(NA, TRUE, FALSE), c(NA, TRUE, NA), "bool"),
    c(TRUE, TRUE, FALSE)
  )
  latin <- iconv("é", "UTF-8", "latin1")
  expect_identical(
    diff_same(c(NA, "", "é", "a"), c(NA, NA, latin, "A"), "string"),
    c(TRUE, FALSE, TRUE, FALSE)
  )
  expect_identical(
    diff_same(
      structure(c(NA, 0, 1), class = "Date"),
      structure(c(NA, 0, 2), class = "Date"),
      "date"
    ),
    c(TRUE, TRUE, FALSE)
  )
})

test_that("an R error is reported on its input among the first 100, past them on none", {
  # diff_check() on a table as diff_read() gives it, with no Lean: the
  # function fails on input `k` alone, and Lean agrees everywhere else.
  n <- 150L
  tab <- data.frame(a1 = as.numeric(seq_len(n)), out = as.numeric(seq_len(n)))
  tab$fail <- FALSE
  for (k in c(99L, 100L, 101L)) {
    rec <- list(
      f = local({
        k <- k
        function(x) if (any(x == k)) stop("not ", k) else x
      }),
      fn = "f",
      args = "float64",
      result = "float64",
      level = 2L,
      definition = "Fixture.f",
      text = "f(x)"
    )
    cnd <- expect_error(
      diff_check(rec, tab),
      class = "zutable_proof_translation_error"
    )
    expect_identical(cnd$reason, "R error", label = k)
    if (k <= 100L) {
      expect_identical(cnd$input, list(a1 = as.numeric(k)), label = k)
      expect_match(
        conditionMessage(cnd),
        sprintf("first on (a1 = %d)", k),
        fixed = TRUE
      )
    } else {
      expect_null(cnd$input, label = k)
      expect_no_match(conditionMessage(cnd), "first on", fixed = TRUE)
    }
    expect_match(conditionMessage(cnd), sprintf("not %d", k), fixed = TRUE)
  }
})

test_that("Lean giving no value where R gives one differs; an R error on the inputs reversed is not row-wise", {
  rec <- function(f, result = "int32") {
    list(
      f = f,
      fn = "f",
      args = "int32",
      result = result,
      level = 2L,
      definition = "Fixture.f",
      text = "f(x)"
    )
  }
  # Lean's int32 overflow on input 3 (no value, `out` NA), where R gives NA.
  tab <- data.frame(a1 = c(1L, 2L, 2147483647L, NA), out = c(2L, 3L, NA, NA))
  tab$fail <- c(FALSE, FALSE, TRUE, FALSE)
  plus <- function(x) suppressWarnings(x + 1L)
  cnd <- expect_error(
    diff_check(rec(plus), tab),
    class = "zutable_proof_translation_error"
  )
  expect_identical(cnd$reason, "differs")
  expect_identical(cnd$input, list(a1 = 2147483647L))
  expect_null(cnd$lean_output)
  expect_match(conditionMessage(cnd), "Lean gives no value", fixed = TRUE)
  tab$fail[[3L]] <- FALSE
  expect_identical(diff_check(rec(plus), tab), 4L)
  # A function that fails when its first input is not its first in order.
  first <- function(x) {
    if (!identical(x[[1L]], 1L)) stop("first is not 1") else x
  }
  tab <- data.frame(a1 = c(1L, 2L, 3L), out = c(1L, 2L, 3L), fail = FALSE)
  cnd <- expect_error(
    diff_check(rec(first), tab),
    class = "zutable_proof_translation_error"
  )
  expect_identical(cnd$reason, "not row-wise")
  expect_null(cnd$input)
  expect_match(conditionMessage(cnd$r_error), "first is not 1", fixed = TRUE)
})

test_that("an error message writes values exactly, the same in any locale and options", {
  values <- list(
    float64 = c(
      NA,
      NaN,
      -0,
      0,
      0.1,
      1 / 3,
      -1e300,
      2^-1074,
      Inf,
      -Inf,
      123456789.125
    ),
    int32 = c(NA, 0L, -2147483647L, 123456789L),
    bool = c(NA, TRUE, FALSE),
    string = c(NA, "", "a\"b", "\u00e9\U0001F600"),
    date = structure(c(NA, 0, -1, 2147483647), class = "Date")
  )
  formatted <- function() {
    lapply(names(values), function(t) {
      v <- values[[t]]
      vapply(seq_along(v), function(i) diff_format(v[[i]], t), "")
    })
  }
  plain <- formatted()
  expect_identical(
    plain[[1L]],
    c(
      "NA",
      "NaN",
      "-0",
      "0",
      "0.1",
      "0.3333333333333333",
      "-1e+300",
      "4.94065645841247e-324",
      "Inf",
      "-Inf",
      "123456789.125"
    )
  )
  # Each float64 reads back as the same double.
  back <- as.numeric(plain[[1L]][-(1:2)])
  expect_identical(back, values$float64[-(1:2)])
  expect_identical(1 / back[[1L]], -Inf)
  expect_identical(plain[[2L]], c("NA", "0L", "-2147483647L", "123456789L"))
  expect_identical(
    plain[[5L]],
    c("NA", "as.Date(0)", "as.Date(-1)", "as.Date(2147483647)")
  )
  withr::local_options(OutDec = ",", scipen = -5, digits = 3)
  withr::local_locale(c(LC_COLLATE = "C", LC_CTYPE = "C"))
  expect_identical(formatted()[-4L], plain[-4L])
})

# proof_check(lean = ) -----------------------------------------------------------------

test_that("proof_check() refuses a lean directory that is not one, or modules Lean cannot name", {
  s <- zutable::schema(x = float64)
  q <- function(t) t[, .(x)]
  proof_claim(q, "x", all(is.na(x) | x == x))
  withr::defer(claims_clear())
  file <- withr::local_tempfile()
  writeLines("x", file)
  for (b in list(
    1,
    NA_character_,
    c("a", "b"),
    "",
    file,
    file.path(file, "no")
  )) {
    expect_error(proof_check(q, s, lean = b), class = "zutable_proof_type_error")
  }
  for (bad in c(
    "my mod.lean",
    "1A.lean",
    "Checks.lean",
    "ZuProof/X.lean",
    "A/b-c.lean",
    # Lean reads `_` as a hole (zuproof#41).
    "_.lean",
    "_/X.lean",
    "A/_.lean"
  )) {
    dir <- withr::local_tempdir()
    path <- file.path(dir, bad)
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    writeLines("def x := 1", path)
    expect_error(
      proof_check(q, s, lean = dir),
      class = "zutable_proof_type_error",
      label = bad
    )
  }
  # Modules it can name: Proofs/ (Stage 7's hand proofs), hidden directories
  # and a lakefile are left out; the rest is imported.
  dir <- local_user_lean()
  dir.create(file.path(dir, "Proofs"))
  writeLines("x", file.path(dir, "Proofs", "q.lean"))
  dir.create(file.path(dir, ".lake"))
  writeLines("x", file.path(dir, ".lake", "Y.lean"))
  writeLines("x", file.path(dir, "lakefile.lean"))
  dir.create(file.path(dir, "Fixture"))
  writeLines("def Fixture.more := 1", file.path(dir, "Fixture", "More.lean"))
  lib <- user_lean(dir)
  expect_identical(lib$modules, c("Fixture", "Fixture.More"))
  expect_identical(lib$roots, "Fixture")
  expect_identical(lib$dir, normalizePath(dir, winslash = "/"))
})

test_that("the lakefile adds the user's directory as a library, nothing else changes", {
  withr::local_options(zutable.lean_path = "/opt/lean dir")
  plain <- lean_lakefile()
  lib <- list(dir = "/home/u/my lean é", roots = c("Fixture", "Risk"))
  with_user <- lean_lakefile(lib)
  expect_true(startsWith(with_user, plain))
  expect_identical(
    substring(with_user, nchar(plain) + 1L),
    paste0(
      "\n[[lean_lib]]\nname = \"User\"\nsrcDir = \"/home/u/my lean é\"\n",
      "roots = [\"Fixture\", \"Risk\"]\n"
    )
  )
})

# In Lean -----------------------------------------------------------------------

test_that("lean_as(): a difference on one edge input stops proof_check(), with the input and both outputs (Lean)", {
  local_check_env()
  dir <- local_user_lean()
  withr::defer(lean_as_clear())
  s <- zutable::schema(x = float64)
  ident <- function(x) x
  q <- function(t) t[, .(x, y = r(ident(x), float64))]
  proof_claim(q, "y is x where x is", all(is.na(x) | !is.na(y)))
  # The same, and then altered on one input, -0 (the exit criterion): the
  # differential test passes, then fails there.
  lean_as(ident, "Fixture.same", type = float64(float64))
  expect_no_error(proof_check(q, s, tests = 5L, seed = 1L, lean = dir))
  lean_as(ident, "Fixture.sameButZero", type = float64(float64))
  cnd <- expect_error(
    proof_check(q, s, tests = 5L, seed = 1L, lean = dir),
    class = "zutable_proof_translation_error"
  )
  expect_identical(cnd$fn, "ident")
  expect_identical(cnd$definition, "Fixture.sameButZero")
  expect_identical(cnd$reason, "differs")
  # R's own output on the input, and the Lean definition's by its text.
  expect_identical(cnd$input, list(a1 = -0))
  expect_identical(1 / cnd$input$a1, -Inf)
  expect_identical(cnd$r_output, ident(-0))
  expect_identical(1 / cnd$r_output, -Inf)
  expect_identical(1 / cnd$lean_output, Inf)
  expect_match(conditionMessage(cnd), "(a1 = -0)", fixed = TRUE)
  expect_match(conditionMessage(cnd), "R gives -0, Lean gives 0", fixed = TRUE)
  # NA against NaN.
  nan_na <- function(x) ifelse(is.nan(x), NA_real_, x)
  lean_as(nan_na, "Fixture.same", type = float64(float64))
  q2 <- function(t) t[, .(x, y = r(nan_na(x), float64))]
  proof_claim(q2, "y is x where x is", all(is.na(x) | !is.na(y)))
  cnd <- expect_error(
    proof_check(q2, s, tests = 5L, seed = 1L, lean = dir),
    class = "zutable_proof_translation_error"
  )
  expect_true(is.nan(cnd$input$a1))
  expect_identical(cnd$r_output, nan_na(NaN))
  expect_true(is.na(cnd$r_output) && !is.nan(cnd$r_output))
  expect_true(is.nan(cnd$lean_output))
  expect_match(
    conditionMessage(cnd),
    "R gives NA, Lean gives NaN",
    fixed = TRUE
  )
  # A function R fails on, with the first input it fails on alone.
  fussy <- function(x) {
    if (any(is.nan(x))) {
      stop("no NaN here")
    }
    x
  }
  lean_as(fussy, "Fixture.same", type = float64(float64))
  q3 <- function(t) t[, .(x, y = r(fussy(x), float64))]
  proof_claim(q3, "y", all(is.na(x) | !is.na(y)))
  cnd <- expect_error(
    proof_check(q3, s, tests = 5L, seed = 1L, lean = dir),
    class = "zutable_proof_translation_error"
  )
  expect_identical(cnd$reason, "R error")
  expect_true(is.nan(cnd$input$a1))
  expect_match(conditionMessage(cnd$r_error), "no NaN here", fixed = TRUE)
  # A definition the directory does not have: Lean cannot evaluate it.
  lean_as(fussy, "Fixture.missing", type = float64(float64))
  cnd <- expect_error(
    proof_check(q3, s, tests = 5L, seed = 1L, lean = dir),
    class = "zutable_proof_translation_error"
  )
  expect_identical(cnd$reason, "lean")
  expect_identical(cnd$definition, "Fixture.missing")
  expect_true(any(grepl("Fixture.missing", cnd$output, fixed = TRUE)))
  # And none at all: a lean_as() node needs `lean`.
  expect_error(
    proof_check(q3, s, tests = 5L, seed = 1L),
    class = "zutable_proof_type_error"
  )
})

test_that("lean_as(): a function that is not row-wise is caught by the reversed call (Lean)", {
  local_check_env()
  dir <- local_user_lean()
  withr::defer(lean_as_clear())
  s <- zutable::schema(x = float64)
  # x itself on the inputs in their order, whose first three are NA, NaN
  # and Inf (the edge grid's start), and 2 * x on any other order.
  ordered <- function(x) {
    if (
      isTRUE(
        is.na(x[[1L]]) && !is.nan(x[[1L]]) && is.nan(x[[2L]]) && x[[3L]] == Inf
      )
    ) {
      x
    } else {
      2 * x
    }
  }
  lean_as(ordered, "Fixture.same", type = float64(float64))
  q <- function(t) t[, .(y = r(ordered(x), float64))]
  proof_claim(q, "y", all(is.na(y) | y == y))
  cnd <- expect_error(
    proof_check(q, s, tests = 5L, seed = 1L, lean = dir),
    class = "zutable_proof_translation_error"
  )
  expect_identical(cnd$reason, "not row-wise")
  x <- cnd$input$a1
  expect_identical(cnd$r_output, x)
  expect_identical(cnd$reversed_output, 2 * x)
  expect_false(identical(x, 2 * x))
  expect_match(conditionMessage(cnd), "not row-wise", fixed = TRUE)
})

test_that("a level-3 body is tested too: R's ifelse() differs from zutable's at NaN, > agrees (Lean)", {
  local_check_env()
  # R's own functions are not zutable's vocabulary (design 5.6, Stage 5b):
  # NaN > 0 is NA in R and TRUE in zutable, so R's ifelse() gives NA where
  # zutable's gives NaN.
  s <- zutable::schema(x = float64, y = float64)
  gain <- function(x, y) ifelse(y - x > 0, y - x, 0)
  q <- function(t) t[, .(x, y, d = r(gain(x, y), float64))]
  proof_claim(q, "d", all(is.na(d) | d >= 0))
  expect_identical(
    lean_translate(zutable::zt_plan(q, s), "q", env = environment())$rnodes[[
      1L
    ]]$level,
    3L
  )
  cnd <- expect_error(
    proof_check(q, s, tests = 5L, seed = 1L),
    class = "zutable_proof_translation_error"
  )
  expect_identical(cnd$reason, "differs")
  expect_identical(cnd$fn, "gain")
  # R's own value on the input, and zutable's on the same input.
  input <- cnd$input
  expect_true(is.nan(input$a1) || is.nan(input$a2))
  expect_identical(cnd$r_output, as.double(gain(input$a1, input$a2)))
  inline <- function(t) t[, .(d = ifelse(y - x > 0, y - x, 0))]
  tab <- zutable::as_zutable(data.frame(x = input$a1, y = input$a2), schema = s)
  expect_identical(cnd$lean_output, as.data.frame(inline(tab))$d)
  expect_false(identical(cnd$r_output, cnd$lean_output))
  expect_match(
    conditionMessage(cnd),
    "whose body zutable reads as zutable's vocabulary",
    fixed = TRUE
  )
  # A body on which R and zutable agree, a comparison: tested, then proven
  # with no axiom, as if the query held it.
  si <- zutable::schema(v = int32)
  pos <- function(v) v > 0L
  qp <- function(t) t[r(pos(v), bool), .(v)]
  proof_claim(qp, "v positive", all(v > 0L))
  r <- proof_check(qp, si, tests = 5L, seed = 1L)
  expect_identical(unname(r$status), "proven")
  expect_identical(r$translations[[1L]]$level, 3L)
  expect_identical(r$translations[[1L]]$inputs, 10000L)
  expect_identical(axioms_beyond_lean(r$claims[[1L]]$axioms), character())
})

test_that("lean_as(): a matching translation proves the claim, and the report lists its axiom (Lean)", {
  local_check_env()
  dir <- local_user_lean()
  withr::defer(lean_as_clear())
  s <- zutable::schema(g = string, x = float64)
  absolute <- function(x) abs(x)
  lean_as(absolute, "Fixture.absolute", type = float64(float64))
  magnitudes <- function(t) t[, .(g, a = r(absolute(x), float64))]
  proof_claim(magnitudes, "a is never negative", all(is.na(a) | a >= 0))
  r <- proof_check(magnitudes, s, seed = 1L, lean = dir)
  expect_identical(unname(r$status), "proven")
  cl <- r$claims[[1L]]
  expect_identical(cl$reading, "exact")
  oracle <- project_axioms(r, "Exact1", "claim1_exact_holds")
  expect_identical(sort(cl$axioms), sort(oracle))
  expect_setequal(
    axioms_beyond_lean(cl$axioms),
    c("magnitudes.R.absolute_eq", "ZuProof.float64_exact")
  )
  # Tested on 10000 inputs: the rows Lean printed and R compared.
  tl <- r$translations[[1L]]
  expect_identical(tl$level, 2L)
  expect_identical(tl$inputs, 10000L)
  expect_identical(tl$definition, "Fixture.absolute")
  out <- utils::capture.output(print(r))
  expect_match(
    out[[3L]],
    "magnitudes.R.absolute_eq (R's absolute is Fixture.absolute, tested on 10000 inputs)",
    fixed = TRUE
  )
  expect_true(any(grepl(
    "r(absolute(x), float64): lean_as(), Fixture.absolute, the same on 10000 inputs",
    out,
    fixed = TRUE
  )))
})

test_that("a proof by the script that rests on an axiom in a lean_as() definition is not proven (#59, Lean)", {
  local_check_env()
  withr::defer(lean_as_clear())
  # Lean's #eval refuses a definition that uses `sorry`, and the
  # differential test evaluates it: an axiom of the user's stands in.
  dir <- local_proofs(
    list(),
    modules = list(
      Shaky = c(
        "axiom Shaky.trust : 1 = 2",
        "",
        "/-- The value itself, by way of an axiom of the user's. -/",
        "def Shaky.same {\u03b1 : Type} (x : Option \u03b1) : Option \u03b1 :=",
        "  have _h : 1 = 2 := Shaky.trust",
        "  x"
      )
    )
  )
  s <- zutable::schema(g = string, v = int32)
  ident <- function(x) x
  lean_as(ident, "Shaky.same", type = int32(int32))
  peaks <- function(t) t[, .(m = max(r(ident(v), int32))), by = g]
  proof_claim(peaks, "one row per g", !anyDuplicated(g))
  r <- proof_check(peaks, s, seed = 1L, lean = dir)
  cl <- r$claims[[1L]]
  # The script's proof holds, but rests on Shaky.trust through the
  # definition: not proven, and tested instead (zuproof#59).
  expect_identical(cl$status, "tested")
  expect_null(cl$axioms)
  expect_true("Shaky.trust" %in% cl$unaccepted)
  # The query's own axiom, that R's function is the definition, is
  # accepted.
  expect_false("peaks.R.ident_eq" %in% cl$unaccepted)
  out <- utils::capture.output(print(r))
  expect_false(any(grepl("proven", out, fixed = TRUE)))
  expect_true(any(grepl(
    "no proof: the script's proof rests on Shaky.trust",
    out,
    fixed = TRUE
  )))
  # The query imports the user's modules for its lean_as() node (D34).
  query <- readLines(
    file.path(r$project, "Checks", lean_module("peaks"), "Query.lean"),
    encoding = "UTF-8"
  )
  expect_true("import Shaky" %in% query)
})

test_that("a lean_as() module Lean's kernel does not accept when it checks it again stops proof_check() (#38, D36, Lean)", {
  local_check_env()
  withr::defer(lean_as_clear())
  # The definition is honest; beside it, a theorem of False added with the
  # kernel's check turned off, which the script could use.
  dir <- local_proofs(
    list(),
    modules = list(
      Unchecked = c(
        "import Lean.Elab.Command",
        "",
        "/-- The value itself. -/",
        "def Unchecked.same {\u03b1 : Type} (x : Option \u03b1) : Option \u03b1 := x",
        "",
        "open Lean Elab Command in",
        "run_cmd liftTermElabM do",
        "  withOptions (fun o => o.set `debug.skipKernelTC true) do",
        "    addDecl (.thmDecl {",
        "      name := `Unchecked.cheat, levelParams := [],",
        "      type := mkConst ``False, value := mkConst ``True.intro })"
      )
    )
  )
  s <- zutable::schema(g = string, v = int32)
  ident <- function(x) x
  lean_as(ident, "Unchecked.same", type = int32(int32))
  peaks <- function(t) t[, .(m = max(r(ident(v), int32))), by = g]
  proof_claim(peaks, "one row per g", !anyDuplicated(g))
  cnd <- expect_error(
    proof_check(peaks, s, seed = 1L, lean = dir),
    class = "zutable_proof_lean_error"
  )
  expect_match(conditionMessage(cnd), "Unchecked", fixed = TRUE)
})

test_that("a level-1 node: a key claim is proven, and the report names the node's axiom (Lean)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32)
  peaks <- function(t) t[, .(m = max(r(cummax(v), int32))), by = g]
  proof_claim(peaks, "one row per g", !anyDuplicated(g))
  r <- proof_check(peaks, s, seed = 1L)
  expect_identical(unname(r$status), "proven")
  cl <- r$claims[[1L]]
  oracle <- project_axioms(r, "Proof1", "claim1_holds")
  expect_identical(sort(cl$axioms), sort(oracle))
  expect_identical(axioms_beyond_lean(cl$axioms), "peaks.r1")
  out <- utils::capture.output(print(r))
  expect_identical(
    out[[3L]],
    "    axioms: peaks.r1 (r(cummax(v), int32), not modelled)"
  )
})

test_that("D18: a level-1 node is read per column, and tier 2 in R finds the claim false (Lean)", {
  local_check_env()
  s <- zutable::schema(v = not_null(int32))
  # Read row-wise, i would be a function of v, and v one row each.
  numbered <- function(t) {
    t[, .(v, i = r(seq_along(v), int32))][, .(n = count()), by = .(v, i)]
  }
  proof_claim(numbered, "one row per v", !anyDuplicated(v))
  r <- proof_check(numbered, s, seed = 2L)
  expect_identical(unname(r$status), "false")
  cl <- r$claims[[1L]]
  expect_identical(cl$note, "tested in zutable; r() not modelled")
  # Tier 1 ran and failed; tier 2 ran in R on the tables Lean drew.
  args <- vapply(r$log, function(l) paste(l$args, collapse = " "), "")
  mod <- lean_module("numbered")
  expect_identical(
    args,
    c(
      "build ZuProof zuproof_kernel",
      sprintf("build Checks.%s.Claims", mod),
      sprintf("build Checks.%s.Proof1", mod),
      sprintf("lean Checks/%s/Sample.lean", mod)
    )
  )
  expect_identical(r$log[[3L]]$status, 1L)
  # The round trip: zutable gives a result on the counterexample that
  # violates the claim, and the counterexample is shrunk to two equal v.
  ce <- cl$counterexample
  expect_s3_class(ce, "data.frame")
  expect_identical(nrow(ce), 2L)
  expect_identical(ce$v[[1L]], ce$v[[2L]])
  res <- numbered(zutable::as_zutable(ce, schema = s))
  expect_false(claim_eval(claims_of("numbered")$claims[[1L]], res))
  expect_identical(cl$replay, list(violated = TRUE, error = NULL))
})

test_that("a level-1 node, true claim: tier 2 in R says tested, with its note, never proven (Lean)", {
  local_check_env()
  s <- zutable::schema(v = int32)
  numbered <- function(t) t[, .(v, i = r(seq_along(v), int32))]
  proof_claim(numbered, "i counts from 1", all(i >= 1L))
  r <- proof_check(numbered, s, tests = 40L, seed = 3L)
  expect_identical(unname(r$status), "tested")
  expect_identical(r$claims[[1L]]$note, "tested in zutable; r() not modelled")
  expect_null(r$claims[[1L]]$axioms)
  out <- utils::capture.output(print(r))
  expect_false(any(grepl("proven", out)))
  expect_identical(
    out[[2L]],
    paste(
      "  i counts from 1   tested in zutable; r() not modelled:",
      "no counterexample in 40 random tables"
    )
  )
  expect_true(any(grepl(
    "r(seq_along(v), int32): not modelled, an axiom of its columns",
    out,
    fixed = TRUE
  )))
})

test_that("an r() node that fails or gives the wrong length leaves the other claims' results (#40, Lean)", {
  local_check_env()
  s <- zutable::schema(v = int32)
  q_short <- function(x) x[, .(w = r(v[-1L], int32))]
  proof_claim(q_short, "w not NA", all(is.na(w) | w > -100L))
  proof_claim(q_short, "w positive", all(w > 0L))
  r <- proof_check(q_short, s, seed = 1L, tests = 30L)
  # Every claim has its result: none was lost to the error.
  expect_identical(r$status[["w not NA"]], "tested")
  expect_true(r$status[["w positive"]] %in% c("tested", "false"))
  expect_null(r$claims[[1L]]$r_error)
  q_stop <- function(x) {
    x[, .(w = r(if (anyNA(v)) stop("boom") else v, int32))]
  }
  proof_claim(q_stop, "w not NA", all(is.na(w) | w > -100L))
  proof_claim(q_stop, "w positive", all(w > 0L))
  r <- proof_check(q_stop, s, seed = 1L, tests = 30L)
  expect_identical(r$status[["w not NA"]], "tested")
  expect_identical(r$status[["w positive"]], "false")
  err <- r$claims[[1L]]$r_error
  expect_s3_class(err, "zutable_proof_r_error")
  expect_identical(conditionMessage(err$parent), "boom")
  expect_true(anyNA(err$input$x$v))
  out <- utils::capture.output(print(r))
  expect_true(any(grepl("boom", out, fixed = TRUE)))
})

test_that("level-1 nodes read whole columns, and per group in an aggregate, as zutable does (Lean)", {
  dir <- lean_built()
  s <- golden_schemas()$core
  plans <- list(
    r_project = function(x) x[, .(g, i = r(seq_along(v), int32))],
    r_filter = function(x) x[r(seq_along(v), int32) > 2L, .(g, v)],
    r_group = function(x) {
      x[, .(s = sum(r(seq_along(v), int32)), n = count()), by = g]
    },
    r_recycled = function(x) x[, .(v, n = r(length(v), int32))],
    r_checked = function(x) x[, .(w = r(seq_along(v), int32) + v)],
    # An aggregate's argument with a check: the group's, per row.
    r_group_checked = function(x) {
      x[, .(m = max(r(seq_along(v), int32) + v), n = count()), by = g]
    },
    # In `having`, the group's key read off the result row (D30).
    r_having = function(x) {
      x[, .(n = count()), by = g, having = max(r(seq_along(v), int32)) > 1L]
    }
  )
  # The axioms, given the Lean meaning of the R code they stand for; one
  # in an aggregate also takes the group's key (D30), which it ignores.
  impl <- c(
    "seq_along(v)" = "fun (xs : List (Option Int)) => (List.range xs.length).map fun i => some (Int.ofNat i + 1)",
    "seq_along(i)" = "fun (xs : List (Option Int)) => (List.range xs.length).map fun i => some (Int.ofNat i + 1)",
    "length(v)" = "fun (xs : List (Option Int)) => [some (Int.ofNat xs.length)]"
  )
  post <- function(decls, tr) {
    for (node in tr$rnodes) {
      code <- impl[[deparse1(node$expr)]]
      head <- sprintf("axiom %s : ", node$name)
      # One on each reading, Float's and the exact one.
      at <- which(startsWith(decls, head))
      expect_gte(length(at), 1L)
      for (a in at) {
        ty <- substring(decls[[a]], nchar(head) + 1L)
        body <- if (startsWith(ty, "List ")) code else paste("fun _ =>", code)
        decls[[a]] <- sprintf("def %s : %s :=\n  %s", node$name, ty, body)
      }
    }
    decls
  }
  cases <- read_golden(golden_path("core", "sum_count_by_g.txt"))$cases
  got <- expect_lean_runs_as_zutable(
    dir,
    plans,
    s,
    function(name) cases,
    post = post
  )
  expect_gt(got$compared, 10L)
  # A float64 key, as the model groups it: NaN with NaN, -0 with 0.
  floats <- list(
    r_having_x = function(x) {
      x[, .(n = count()), by = x, having = max(r(seq_along(i), int32)) > 1L]
    },
    r_group_x = function(x) {
      x[, .(m = max(r(seq_along(i), int32)), n = count()), by = x]
    }
  )
  cases <- read_golden(golden_path("float64", "by_x.txt"))$cases
  got <- expect_lean_runs_as_zutable(
    dir,
    floats,
    golden_schemas()$float64,
    function(name) cases,
    post = post
  )
  expect_gt(got$compared, 2L)
})

test_that("two calls of the same r() code are two axioms: tier 2 in R finds them apart (D30, #42, Lean)", {
  local_check_env()
  s <- zutable::schema(v = int32)
  # R code whose calls differ: each gives the column its count of calls.
  calls <- 0L
  flip <- function(v) {
    calls <<- calls + 1L
    rep(calls, length(v))
  }
  twice <- function(x) x[, .(a = r(flip(v), int32), b = r(flip(v), int32))]
  # Read as one axiom, a and b would be the same column, and the claim
  # proven.
  proof_claim(twice, "a and b agree", all(is.na(a) | a == b))
  r <- proof_check(twice, s, seed = 1L, tests = 20L)
  expect_identical(unname(r$status), "false")
  cl <- r$claims[[1L]]
  expect_identical(cl$note, "tested in zutable; r() not modelled")
  expect_identical(cl$replay$violated, TRUE)
  expect_gt(nrow(cl$counterexample), 0L)
  query <- readLines(
    file.path(r$project, "Checks", lean_module("twice"), "Query.lean"),
    encoding = "UTF-8"
  )
  expect_identical(
    grep("^axiom ", query, value = TRUE),
    c(
      "axiom r1 : List (Option Int) -> List (Option Int)",
      "axiom r2 : List (Option Int) -> List (Option Int)"
    )
  )
})

test_that("the differential test's inputs: D21's edges, crossed, then random bits, 10000 (Lean)", {
  local_check_env()
  dir <- local_user_lean()
  inputs <- diff_inputs_fixture(dir, c("float64", "int32"))
  expect_identical(nrow(inputs), 10000L)
  x <- inputs$a1
  i <- inputs$a2
  has <- function(v, want) any(vapply(v, identical, NA, want))
  for (want in list(
    NA_real_,
    NaN,
    Inf,
    -Inf,
    1,
    -1,
    2147483647,
    -2147483647,
    2^-1074,
    .Machine$double.xmax
  )) {
    expect_true(has(x, want), label = format(want))
  }
  expect_true(any(x == 0 & 1 / x < 0, na.rm = TRUE))
  expect_true(any(x == 0 & 1 / x > 0, na.rm = TRUE))
  for (want in list(NA_integer_, 0L, 1L, -1L, 2147483647L, -2147483647L)) {
    expect_true(has(i, want), label = format(want))
  }
  # Crossed: every float64 edge (17) meets every int32 edge (10), first.
  bits <- vapply(x, function(v) paste(writeBin(v, raw()), collapse = ""), "")
  expect_identical(length(unique(bits[1:170])), 17L)
  expect_identical(length(unique(i[1:170])), 10L)
  expect_identical(length(unique(paste(bits[1:170], i[1:170]))), 170L)
  # Then random bits: subnormals, huge values and NaN payloads all occur.
  rest <- x[171:10000]
  expect_gt(length(unique(rest)), 9000L)
  strings <- diff_inputs_fixture(dir, "string")$a1
  expect_true(has(strings, ""))
  expect_true(any(vapply(
    strings,
    function(s) !is.na(s) && any(utf8ToInt(s) > 0xffff),
    NA
  )))
  expect_true(any(vapply(
    strings,
    function(s) !is.na(s) && any(utf8ToInt(s) > 127),
    NA
  )))
})

test_that("the differential test's dates are the dates zutable holds, up to its limits (#36, Lean)", {
  local_check_env()
  dir <- local_user_lean()
  d <- unclass(diff_inputs_fixture(dir, "date")$a1)
  # zutable holds 2^31 - 2 days either side of 1970-01-01 (its D66): the
  # edges reach both limits, and no input lies past them.
  expect_true(2147483646 %in% d)
  expect_true(-2147483646 %in% d)
  expect_true(all(is.na(d) | abs(d) <= 2147483646))
  # So a date function is tested, not stopped by zutable refusing an input.
  s <- zutable::schema(d = date)
  known <- function(d) !is.na(d)
  q <- function(t) t[r(known(d), bool), .(d)]
  proof_claim(q, "d known", all(!is.na(d)))
  r <- proof_check(q, s, tests = 5L, seed = 1L)
  expect_identical(unname(r$status), "proven")
  expect_identical(r$translations[[1L]]$level, 3L)
  expect_identical(r$translations[[1L]]$inputs, 10000L)
})

test_that("proof_check(lean = ) leaves the user's directory byte-identical, with a space and é in its path (Lean)", {
  local_check_env()
  dir <- local_user_lean()
  withr::defer(lean_as_clear())
  if (isTRUE(l10n_info()[["UTF-8"]])) {
    expect_match(dir, "lean é", fixed = TRUE)
  }
  before <- dir_fingerprint(dir)
  s <- zutable::schema(g = string, x = float64)
  absolute <- function(x) abs(x)
  lean_as(absolute, "Fixture.absolute", type = float64(float64))
  magnitudes <- function(t) t[, .(a = max(r(absolute(x), float64))), by = g]
  proof_claim(magnitudes, "one row per g", !anyDuplicated(g))
  r <- proof_check(magnitudes, s, seed = 1L, lean = dir)
  expect_identical(unname(r$status), "proven")
  expect_identical(dir_fingerprint(dir), before)
  # The library is in the project's lakefile, its build output in the
  # project.
  lakefile <- readLines(
    file.path(r$project, "lakefile.toml"),
    encoding = "UTF-8"
  )
  expect_true(
    toml_string(normalizePath(dir, winslash = "/")) %in%
      sub("^srcDir = ", "", lakefile)
  )
  expect_true(file.exists(file.path(
    r$project,
    ".lake",
    "build",
    "lib",
    "lean",
    "Fixture.olean"
  )))
})

# The report --------------------------------------------------------------------

test_that("the report prints tier 2 in R's note, and how each r() node was read", {
  own <- c("propext", "Classical.choice", "Quot.sound")
  report <- structure(
    list(
      query = "q",
      status = c(a = "proven", b = "tested", c = "unknown"),
      claims = list(
        list(
          description = "a is never negative",
          claim = "all(is.na(a) | a >= 0)",
          status = "proven",
          reading = "exact",
          axioms = c(own, "q.R.absolute_eq", "ZuProof.float64_exact", "q.r1")
        ),
        list(
          description = "i counts from 1",
          claim = "all(i >= 1L)",
          status = "tested",
          note = "tested in zutable; r() not modelled"
        ),
        list(
          description = "some i is 1",
          claim = "any(i == 1L)",
          status = "unknown",
          note = "tested in zutable; r() not modelled"
        )
      ),
      assumptions = character(),
      seed = 1L,
      tests = 100L,
      translations = list(
        list(
          text = "r(absolute(x), float64)",
          level = 2L,
          definition = "Fixture.absolute",
          inputs = 10000L
        ),
        list(text = "r(gain(x, y), float64)", level = 3L, inputs = 10000L),
        list(text = "r(seq_along(v), int32)", level = 1L)
      ),
      glosses = c(
        q.R.absolute_eq = "R's absolute is Fixture.absolute, tested on 10000 inputs",
        q.r1 = "r(seq_along(v), int32), not modelled"
      )
    ),
    class = "zutable_proof_report"
  )
  expect_snapshot(print(report))
})
