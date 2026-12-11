# same() and same_total() (design §5.4, roadmap Stage 6): two queries give
# the same rows, or the same total, for every input. The oracle of a false
# one is zutable itself: the counterexample Lean finds, run through
# zutable, gives the two queries different rows.

test_that("same() and same_total() record a claim about the first query", {
  withr::defer(claims_clear())
  q1 <- function(x) x[v > 0L, .(g, v)]
  q2 <- function(x) x[, .(g, v)][v > 0L]
  cl <- same(q1, q2)
  expect_s3_class(cl, "zuproof_claim")
  expect_identical(cl$form, "same")
  expect_identical(cl$description, "same rows as q2")
  expect_identical(cl$text, "same(q1, q2)")
  expect_identical(cl$other, q2)
  tot <- same_total(q1, q2, v)
  expect_identical(tot$form, "same_total")
  expect_identical(tot$col, "v")
  expect_identical(tot$description, "same total of v as q2")
  expect_identical(same_total(q1, q2, "v")$description, tot$description)
  # Recorded under q1, a repeat replacing the earlier claim.
  same(q1, q2)
  expect_identical(
    vapply(claims_of("q1")$claims, `[[`, "", "description"),
    c("same rows as q2", "same total of v as q2")
  )
  expect_length(claims_of("q2")$claims, 0L)
})

test_that("same() and same_total() refuse what they cannot compare", {
  withr::defer(claims_clear())
  q1 <- function(x) x[v > 0L, .(g, v)]
  q2 <- function(x) x[, .(g, v)][v > 0L]
  # A query passed by its name, a function.
  expect_error(same(function(x) x, q2), class = "zuproof_type_error")
  expect_error(same(q1, function(x) x), class = "zuproof_type_error")
  not_q <- 1L
  expect_error(same(q1, not_q), class = "zuproof_type_error")
  expect_error(same(q1, sum), class = "zuproof_type_error")
  # Queries of the same inputs.
  two <- function(x, y) x
  cnd <- expect_error(same(q1, two), class = "zuproof_claim_error")
  expect_match(conditionMessage(cnd), "same inputs", fixed = TRUE)
  renamed <- function(t) t[v > 0L, .(g, v)]
  expect_error(same(q1, renamed), class = "zuproof_claim_error")
  # One column.
  for (col in list(NA_character_, "", c("v", "g"), 1L, quote(v + 1L))) {
    expect_error(
      eval(substitute(same_total(q1, q2, C), list(C = col))),
      class = "zuproof_type_error"
    )
  }
  expect_length(claims_of("q1")$claims, 0L)
})

test_that("check() refuses same() on results of different columns, and r() nodes", {
  withr::defer(claims_clear())
  s <- same_schema()
  q1 <- function(x) x[v > 0L, .(g, v)]
  fewer <- function(x) x[v > 0L, .(g)]
  same(q1, fewer)
  cnd <- expect_error(check(q1, s), class = "zuproof_claim_error")
  expect_match(conditionMessage(cnd), "same columns", fixed = TRUE)
  claims_clear()
  # The same names, another type.
  typed <- function(x) x[v > 0L, .(g, v = z)]
  same(q1, typed)
  expect_error(check(q1, s), class = "zuproof_claim_error")
  claims_clear()
  # An r() node in either query, before any toolchain is looked for.
  local_no_toolchain()
  with_r <- function(x) x[v > 0L, .(g, v = r(nchar(g), int32))]
  same(q1, with_r)
  cnd <- expect_error(check(q1, s), class = "zuproof_unsupported_error")
  expect_identical(cnd$kind, "same")
  claims_clear()
  same(with_r, q1)
  expect_error(check(with_r, s), class = "zuproof_unsupported_error")
  claims_clear()
  same_total(q1, with_r, v)
  expect_error(check(q1, s), class = "zuproof_unsupported_error")
})

test_that("same()'s statement compares rows as identical() does", {
  withr::defer(claims_clear())
  s <- same_schema()
  q1 <- function(x) x[v > 0L, .(g, z)]
  q2 <- function(x) x[, .(g, v, z)][v > 0L, .(g, z)]
  same(q1, q2)
  plan <- zutable::zt_plan(q1, s)
  tr <- lean_translate(plan, "q1")
  entry <- claims_of("q1")
  sides <- check_sides(entry$claims, q1, s, plan, tr)
  lean <- claims_lean(q1, s, plan, tr, entry$claims, list(), sides)
  cl <- lean$claims[[1L]]
  # On Float a float64 is its key64: NaN with NaN, -0 with 0, NA apart;
  # on the exact reading, the rational.
  expect_match(
    cl$form,
    "ZuProof.Key.float64 (ZuProof.Zt.key64 r.z)",
    fixed = TRUE
  )
  expect_match(cl$exact$form, "ZuProof.Key.exact r.z", fixed = TRUE)
  expect_identical(cl$structs, c("Row3", "Other1.Row4"))
  expect_identical(cl$runs, c("run t1", "Other1.run t1"))
  # The second query in a namespace nested in the first's, on its rows.
  other <- sides[[1L]][[2L]]$tr
  expect_identical(other$namespace, "q1.Other1")
  expect_false(any(grepl("structure Row1 ", other$decls, fixed = TRUE)))
  expect_true(any(grepl(
    "(t1 : ZuProof.Table q1.Row1)",
    other$decls,
    fixed = TRUE
  )))
  # same_rows() is that equality in R.
  a <- data.frame(z = c(NaN, -0, NA, 1))
  expect_true(same_rows(a, data.frame(z = c(NaN, 0, NA, 1))))
  expect_false(same_rows(a, data.frame(z = c(NA, 0, NA, 1))))
  expect_false(same_rows(a, data.frame(w = a$z)))
  expect_false(same_rows(a, a[1:3, , drop = FALSE]))
})

# In Lean ---------------------------------------------------------------------

test_that("same() and same_total() prove an equivalent rewrite (Lean)", {
  local_check_env()
  s <- same_schema()
  # A where before or after a select that keeps what it reads.
  q1 <- function(x) x[v > 0L, .(g, v, z)]
  q2 <- function(x) x[, .(g, v, z)][v > 0L]
  same(q1, q2)
  same_total(q1, q2, v)
  same_total(q1, q2, z)
  r <- check(q1, s, seed = 1L)
  expect_identical(
    unname(r$status),
    c("proven", "proven", "proven")
  )
  expect_named(
    r$status,
    c("same rows as q2", "same total of v as q2", "same total of z as q2")
  )
  # What lake built: both queries in the theorem.
  proof <- readLines(
    file.path(r$project, "Checks", lean_module("q1"), "Proof1.lean"),
    encoding = "UTF-8"
  )
  expect_true(any(grepl(
    "zuproof_auto [query, Other1.query]",
    proof,
    fixed = TRUE
  )))
})

test_that("a rewrite that is not equivalent is false, and zutable gives different rows (Lean)", {
  local_check_env()
  s <- same_schema()
  q1 <- function(x) x[v > 0L, .(g, v)]
  q3 <- function(x) x[v >= 0L, .(g, v)]
  same(q1, q3)
  same_total(q1, q3, v)
  r <- check(q1, s, seed = 20261211L)
  expect_identical(unname(r$status), c("false", "false"))
  for (k in 1:2) {
    cl <- r$claims[[k]]
    ce <- cl$counterexample
    expect_s3_class(ce, "data.frame")
    expect_identical(names(ce), c("g", "v", "z"))
    expect_identical(cl$replay, list(violated = TRUE, error = NULL))
    # The round trip, by hand: zutable runs both queries on it.
    x <- zutable::as_zutable(ce, schema = s)
    if (k == 1L) {
      expect_false(same_rows(q1(x), q3(x)))
      expect_false(identical(as.data.frame(q1(x)), as.data.frame(q3(x))))
    } else {
      expect_false(identical(
        as.data.frame(q1(x)[, .(t = sum(v))])$t,
        as.data.frame(q3(x)[, .(t = sum(v))])$t
      ))
    }
    # Only rows with v = 0 tell the two apart.
    expect_true(any(ce$v %in% 0L))
  }
})

test_that("same() of two joins compares their pairs (Lean)", {
  local_check_env()
  s <- list(
    x = zutable::schema(g = string, v = int32),
    y = zutable::schema(h = string, k = int32)
  )
  inner <- function(x, y) zutable::join(x, y, on = .(g == h))
  # y's input comes after a filter of x: another node, the same structure.
  left <- function(x, y) {
    zutable::join(x[!is.na(v)], y, on = .(g == h), how = "left")[!is.na(v)]
  }
  same(inner, left)
  r <- check(inner, s, seed = 20261211L)
  expect_identical(unname(r$status), "false")
  ce <- r$claims[[1L]]$counterexample
  expect_named(ce, c("x", "y"))
  expect_identical(r$claims[[1L]]$replay, list(violated = TRUE, error = NULL))
  x <- zutable::as_zutable(ce$x, schema = s$x)
  y <- zutable::as_zutable(ce$y, schema = s$y)
  expect_false(same_rows(inner(x, y), left(x, y)))
})

test_that("same() tells NA from NaN and takes -0 for 0, as identical() does (Lean)", {
  local_check_env()
  s <- same_schema()
  # sqrt() has no exact reading, so Plausible decides on Float. -0 + 0 is
  # 0, and sqrt(-0) is -0: identical() takes them as the same.
  roots <- function(x) x[, .(g, r = sqrt(z))]
  shifted <- function(x) x[, .(g, r = sqrt(z + 0))]
  same(roots, shifted)
  r <- check(roots, s, tests = 200L, seed = 5L)
  expect_identical(unname(r$status), "tested")
  claims_clear()
  # NaN where zutable's sqrt() has no root, NA in the other: not the same.
  guarded <- function(x) x[, .(g, r = ifelse(z >= 0, sqrt(z), NA_real_))]
  same(roots, guarded)
  r <- check(roots, s, tests = 200L, seed = 5L)
  expect_identical(unname(r$status), "false")
  ce <- r$claims[[1L]]$counterexample
  expect_identical(r$claims[[1L]]$replay, list(violated = TRUE, error = NULL))
  x <- zutable::as_zutable(ce, schema = s)
  a <- as.data.frame(roots(x))$r
  b <- as.data.frame(guarded(x))$r
  expect_true(any(is.nan(a) & is.na(b) & !is.nan(b)))
})
