# proof_same() and proof_same_total() (design §5.4, roadmap Stage 6): two queries give
# the same rows, or the same total, for every input. The oracle of a false
# one is zutable itself: the counterexample Lean finds, run through
# zutable, gives the two queries different rows.

test_that("proof_same() and proof_same_total() record a claim about the first query", {
  withr::defer(claims_clear())
  q1 <- function(x) x[v > 0L, .(g, v)]
  q2 <- function(x) x[, .(g, v)][v > 0L]
  cl <- proof_same(q1, q2)
  expect_s3_class(cl, "zutable_proof_claim")
  expect_identical(cl$form, "same")
  expect_identical(cl$description, "same rows as q2")
  expect_identical(cl$text, "proof_same(q1, q2)")
  expect_identical(cl$other, q2)
  tot <- proof_same_total(q1, q2, v)
  expect_identical(tot$form, "same_total")
  expect_identical(tot$col, "v")
  expect_identical(tot$description, "same total of v as q2")
  expect_identical(proof_same_total(q1, q2, "v")$description, tot$description)
  # Recorded under q1, a repeat replacing the earlier claim.
  proof_same(q1, q2)
  expect_identical(
    vapply(claims_of("q1")$claims, `[[`, "", "description"),
    c("same rows as q2", "same total of v as q2")
  )
  expect_length(claims_of("q2")$claims, 0L)
})

test_that("proof_same() and proof_same_total() refuse what they cannot compare", {
  withr::defer(claims_clear())
  q1 <- function(x) x[v > 0L, .(g, v)]
  q2 <- function(x) x[, .(g, v)][v > 0L]
  # A query passed by its name, a function.
  expect_error(proof_same(function(x) x, q2), class = "zutable_proof_type_error")
  expect_error(proof_same(q1, function(x) x), class = "zutable_proof_type_error")
  not_q <- 1L
  expect_error(proof_same(q1, not_q), class = "zutable_proof_type_error")
  expect_error(proof_same(q1, sum), class = "zutable_proof_type_error")
  # Queries of the same inputs.
  two <- function(x, y) x
  cnd <- expect_error(proof_same(q1, two), class = "zutable_proof_claim_error")
  expect_match(conditionMessage(cnd), "same inputs", fixed = TRUE)
  renamed <- function(t) t[v > 0L, .(g, v)]
  expect_error(proof_same(q1, renamed), class = "zutable_proof_claim_error")
  # One column.
  for (col in list(NA_character_, "", c("v", "g"), 1L, quote(v + 1L))) {
    expect_error(
      eval(substitute(proof_same_total(q1, q2, C), list(C = col))),
      class = "zutable_proof_type_error"
    )
  }
  expect_length(claims_of("q1")$claims, 0L)
})

test_that("proof_check() refuses proof_same() on results of different columns, and r() nodes", {
  withr::defer(claims_clear())
  s <- same_schema()
  q1 <- function(x) x[v > 0L, .(g, v)]
  fewer <- function(x) x[v > 0L, .(g)]
  proof_same(q1, fewer)
  cnd <- expect_error(proof_check(q1, s), class = "zutable_proof_claim_error")
  expect_match(conditionMessage(cnd), "same columns", fixed = TRUE)
  claims_clear()
  # The same names, another type.
  typed <- function(x) x[v > 0L, .(g, v = z)]
  proof_same(q1, typed)
  expect_error(proof_check(q1, s), class = "zutable_proof_claim_error")
  claims_clear()
  # An r() node in either query, before any toolchain is looked for.
  local_no_toolchain()
  with_r <- function(x) x[v > 0L, .(g, v = r(nchar(g), int32))]
  proof_same(q1, with_r)
  cnd <- expect_error(proof_check(q1, s), class = "zutable_proof_unsupported_error")
  expect_identical(cnd$kind, "same")
  claims_clear()
  proof_same(with_r, q1)
  expect_error(proof_check(with_r, s), class = "zutable_proof_unsupported_error")
  claims_clear()
  proof_same_total(q1, with_r, v)
  expect_error(proof_check(q1, s), class = "zutable_proof_unsupported_error")
})

test_that("proof_same()'s statement compares rows as identical() does", {
  withr::defer(claims_clear())
  s <- same_schema()
  q1 <- function(x) x[v > 0L, .(g, z)]
  q2 <- function(x) x[, .(g, v, z)][v > 0L, .(g, z)]
  proof_same(q1, q2)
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

test_that("proof_same() states that q2 gives a result wherever q1 does, when q2 can raise (#26)", {
  utf8_session()
  withr::defer(claims_clear())
  s <- same_schema()
  q1 <- function(x) x[, .(g, v)]
  shifted <- function(x) x[, .(g, v = (v + 2147483647L) - 2147483647L)]
  moved <- function(x) x[v > 0L][, .(g, v)]
  proof_same(q1, shifted)
  proof_same_total(q1, shifted, v)
  proof_same(q1, moved)
  x <- check_claims_lean(q1, "q1", s)
  cls <- x$claims$claims
  ok <- function(a, b) {
    sprintf("(%srun t1).isOk = true → (%srun t1).isOk = true", a, b)
  }
  # shifted's run has checks: the conjunct, and the theorem is the two.
  expect_identical(cls[[1L]]$ok, ok("", "Other1."))
  expect_match(cls[[1L]]$statement, cls[[1L]]$ok, fixed = TRUE)
  expect_match(cls[[1L]]$statement, "∧", fixed = TRUE)
  # proof_same_total() compares the totals' runs.
  expect_identical(cls[[2L]]$ok, ok("Other2.", "Other3."))
  # A second query that cannot raise: the statement as it was.
  expect_null(cls[[3L]]$ok)
  expect_false(grepl("isOk", cls[[3L]]$statement, fixed = TRUE))
  expect_false(grepl("∧", cls[[3L]]$statement, fixed = TRUE))
  # q1 raising and q2 not is no conjunct either: q2 gives a result always.
  claims_clear()
  proof_same(shifted, q1)
  y <- check_claims_lean(shifted, "shifted", s)
  expect_null(y$claims$claims[[1L]]$ok)
  # The files: the conjunct proven on its own, then the rows; the test
  # counts q2 raising where q1 does not as false, q1 raising as passed.
  files <- check_files(
    x$tr,
    x$claims,
    "Qx",
    10L,
    1L,
    NULL,
    x$sides
  )
  claims <- strsplit(files[["Claims.lean"]], "\n", fixed = TRUE)[[1L]]
  test1 <- claims[seq(grep("^def test1 ", claims), length.out = 5L)]
  expect_identical(
    test1[-1L],
    c(
      "  match run t1, Other1.run t1 with",
      "  | .ok res, .ok res2 => decide (claim1 res res2)",
      "  | .ok _, .error _ => false",
      "  | .error _, _ => true"
    )
  )
  expect_true(any(grepl("^abbrev ok1 ", claims)))
  expect_false(any(grepl("^abbrev ok3 ", claims)))
  expect_false(any(grepl("| _, _ => true", claims, fixed = TRUE)))
  expect_snapshot(cat(files[["Proof1.lean"]]))
  proof3 <- files[["Proof3.lean"]]
  expect_false(grepl("claim3_ok", proof3, fixed = TRUE))
  expect_match(proof3, "zuproof_auto [query, Other4.query]", fixed = TRUE)
})

test_that("the counterexample replays: q2 raising where q1 gives a result is a violation (#26)", {
  withr::defer(claims_clear())
  s <- same_schema()
  q1 <- function(x) x[, .(g, v)]
  shifted <- function(x) x[, .(g, v = (v + 2147483647L) - 2147483647L)]
  proof_same(q1, shifted)
  proof_same(shifted, q1)
  x <- check_claims_lean(q1, "q1", s)
  y <- check_claims_lean(shifted, "shifted", s)
  ce <- data.frame(g = "a", v = 1L, z = 0, stringsAsFactors = FALSE)
  raised <- check_replay_pair(x$sides[[1L]], s, x$tr, ce)
  expect_true(raised$violated)
  expect_type(raised$error, "character")
  expect_identical(raised$raised, "shifted")
  # q1 raising: zutable gives q1 no result, so the claim holds there, and
  # Lean's counterexample would be the model's bug.
  model_bug <- check_replay_pair(y$sides[[1L]], s, y$tr, ce)
  expect_false(model_bug$violated)
  expect_identical(model_bug$raised, "shifted")
  # Neither raises, the rows differ or not.
  fine <- ce
  fine$v <- -1L
  expect_identical(
    check_replay_pair(x$sides[[1L]], s, x$tr, fine),
    list(violated = FALSE, error = NULL, raised = NULL)
  )
})

test_that("a join's multiple error is no result, in every replay and in tier 2 in R (#26)", {
  withr::defer(claims_clear())
  s <- list(
    x = zutable::schema(g = string, v = int32),
    y = zutable::schema(h = string, k = int32)
  )
  all_pairs <- function(x, y) zutable::join(x, y, on = .(g == h))
  one_pair <- function(x, y) {
    zutable::join(x, y, on = .(g == h), multiple = "error")
  }
  proof_same(all_pairs, one_pair)
  proof_claim(one_pair, "v positive", all(v > 0L))
  ce <- list(
    x = data.frame(g = "a", v = 1L, stringsAsFactors = FALSE),
    y = data.frame(h = c("a", "a"), k = 1:2, stringsAsFactors = FALSE)
  )
  x <- check_claims_lean(all_pairs, "all_pairs", s)
  replay <- check_replay_pair(x$sides[[1L]], s, x$tr, ce)
  expect_true(replay$violated)
  expect_identical(replay$raised, "one_pair")
  expect_error(
    one_pair(
      zutable::as_zutable(ce$x, schema = s$x),
      zutable::as_zutable(ce$y, schema = s$y)
    ),
    class = "zutable_multiple_error"
  )
  # A claim about the query that raises: no result, nothing to violate.
  p <- check_claims_lean(one_pair, "one_pair", s)
  cl <- claims_of("one_pair")$claims[[1L]]
  expect_identical(
    check_replay(one_pair, s, p$tr, ce, cl)$violated,
    FALSE
  )
  expect_true(check_holds_r(one_pair, s, cl, list(), ce))
})

test_that("proof_same() of queries over sum() or mean() is tested in zutable: both run, a difference shrunk (D29)", {
  withr::defer(claims_clear())
  s <- zutable::schema(z = float64)
  mean_q <- function(x) x[, .(m = mean(z))]
  mean_q2 <- function(x) x[, .(m = sum(z) / count(z))]
  proof_same(mean_q, mean_q2)
  x <- check_claims_lean(mean_q, "mean_q", s)
  sd <- x$sides[[1L]]
  expect_identical(check_unmodelled(x$tr, x$sides, 1L), "sum")
  tab <- function(z) list(x = data.frame(z = z))
  # Equal on whole numbers; R's two-pass mean is not the sum over the count
  # on zuproof#35's table.
  issue <- c(1 / 3, 0.5, 2 / 3, 0.5, 0.001, -1.5)
  got <- check_tier2_pair_r(
    sd,
    s,
    x$tr,
    list(),
    list(tab(c(1, 2)), tab(issue))
  )
  expect_identical(got$status, "false")
  differ <- function(z) {
    t <- zutable::as_zutable(data.frame(z = z), schema = s)
    !same_rows(mean_q(t), mean_q2(t))
  }
  ce <- got$counterexample$z
  expect_true(differ(ce))
  # Shrunk: without any one of its rows, the two agree.
  for (i in seq_along(ce)) {
    expect_false(differ(ce[-i]), label = paste("without row", i))
  }
  expect_identical(
    check_tier2_pair_r(sd, s, x$tr, list(), list(tab(c(1, 2)), tab(numeric()))),
    list(status = "tested")
  )
  # A table the assumptions reject is no test.
  big <- test_claim(all(z > 100))
  expect_identical(
    check_tier2_pair_r(sd, s, x$tr, list(big), list(tab(issue))),
    list(status = "unknown")
  )
})

# In Lean ---------------------------------------------------------------------

test_that("proof_same() and proof_same_total() prove an equivalent rewrite (Lean)", {
  local_check_env()
  s <- same_schema()
  # A where before or after a select that keeps what it reads.
  q1 <- function(x) x[v > 0L, .(g, v, z)]
  q2 <- function(x) x[, .(g, v, z)][v > 0L]
  proof_same(q1, q2)
  proof_same_total(q1, q2, v)
  proof_same_total(q1, q2, z)
  r <- proof_check(q1, s, seed = 1L)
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
  proof_same(q1, q3)
  proof_same_total(q1, q3, v)
  r <- proof_check(q1, s, seed = 20261211L)
  expect_identical(unname(r$status), c("false", "false"))
  for (k in 1:2) {
    cl <- r$claims[[k]]
    ce <- cl$counterexample
    expect_s3_class(ce, "data.frame")
    expect_identical(names(ce), c("g", "v", "z"))
    expect_identical(
      cl$replay,
      list(violated = TRUE, error = NULL, raised = NULL)
    )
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

test_that("proof_same() of two joins compares their pairs (Lean)", {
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
  proof_same(inner, left)
  r <- proof_check(inner, s, seed = 20261211L)
  expect_identical(unname(r$status), "false")
  ce <- r$claims[[1L]]$counterexample
  expect_named(ce, c("x", "y"))
  expect_identical(
    r$claims[[1L]]$replay,
    list(violated = TRUE, error = NULL, raised = NULL)
  )
  x <- zutable::as_zutable(ce$x, schema = s$x)
  y <- zutable::as_zutable(ce$y, schema = s$y)
  expect_false(same_rows(inner(x, y), left(x, y)))
})

test_that("proof_same() tells NA from NaN and takes -0 for 0, as identical() does (Lean)", {
  local_check_env()
  s <- same_schema()
  # sqrt() has no exact reading, so Plausible decides on Float. -0 + 0 is
  # 0, and sqrt(-0) is -0: identical() takes them as the same.
  roots <- function(x) x[, .(g, r = sqrt(z))]
  shifted <- function(x) x[, .(g, r = sqrt(z + 0))]
  proof_same(roots, shifted)
  r <- proof_check(roots, s, tests = 200L, seed = 5L)
  expect_identical(unname(r$status), "tested")
  claims_clear()
  # NaN where zutable's sqrt() has no root, NA in the other: not the same.
  guarded <- function(x) x[, .(g, r = ifelse(z >= 0, sqrt(z), NA_real_))]
  proof_same(roots, guarded)
  r <- proof_check(roots, s, tests = 200L, seed = 5L)
  expect_identical(unname(r$status), "false")
  ce <- r$claims[[1L]]$counterexample
  expect_identical(
    r$claims[[1L]]$replay,
    list(violated = TRUE, error = NULL, raised = NULL)
  )
  x <- zutable::as_zutable(ce, schema = s)
  a <- as.data.frame(roots(x))$r
  b <- as.data.frame(guarded(x))$r
  expect_true(any(is.nan(a) & is.na(b) & !is.nan(b)))
})

# Value errors (zuproof#26): proof_same(q1, q2) means q2 gives a result wherever q1
# does, with the same rows. The oracle of a false one is zutable: run on
# the counterexample, it gives q1 a result and raises in q2.

test_that("a rewrite that newly raises an int32 error is false, and zutable raises in it (Lean, #26)", {
  local_check_env()
  s <- same_schema()
  q1 <- function(x) x[, .(g, v)]
  # The same values on the exact model, but v + 2147483647L overflows.
  shifted <- function(x) x[, .(g, v = (v + 2147483647L) - 2147483647L)]
  proof_same(q1, shifted)
  proof_same_total(q1, shifted, v)
  r <- proof_check(q1, s, seed = 20261211L)
  expect_identical(unname(r$status), c("false", "false"))
  for (cl in r$claims) {
    expect_true(cl$replay$violated)
    expect_identical(cl$replay$raised, "shifted")
    # The round trip, by hand: q1 gives a result, shifted raises.
    x <- zutable::as_zutable(cl$counterexample, schema = s)
    expect_no_error(q1(x))
    cnd <- expect_error(shifted(x), class = "zutable_value_error")
    expect_identical(cl$replay$error, conditionMessage(cnd))
    expect_true(any(cl$counterexample$v > 0L, na.rm = TRUE))
  }
  out <- utils::capture.output(print(r))
  raised <- grep("^    zutable raises an error", out, value = TRUE)
  expect_length(raised, 2L)
  expect_match(raised, "in shifted, where q1 gives a result", fixed = TRUE)
  expect_false(any(grepl("disagree", out, fixed = TRUE)))
  # The other way round q2 is q1, which cannot raise: where shifted gives
  # a result, q1 gives the same rows. The script does not prove
  # (v + 2147483647) - 2147483647 = v on Option Int, and no table is a
  # counterexample.
  claims_clear()
  proof_same(shifted, q1)
  r <- proof_check(shifted, s, seed = 20261211L)
  expect_identical(unname(r$status), "tested")
})

test_that("the same rows on every input are not proven when q2 newly raises (Lean, #26)", {
  local_check_env()
  s <- same_schema()
  kept <- function(x) x[, .(g, v)]
  # A column computed and dropped: the rows are the same, which the script
  # proves, but computing w overflows. Without the isOk conjunct tier 1
  # proved this claim.
  dropped <- function(x) x[, .(g, v, w = v + 2147483647L)][, .(g, v)]
  proof_same(kept, dropped)
  r <- proof_check(kept, s, seed = 1L)
  expect_identical(unname(r$status), "false")
  expect_identical(r$claims[[1L]]$replay$raised, "dropped")
  proof <- vapply(r$log, function(l) endsWith(l$args[[2L]], ".Proof1"), NA)
  expect_identical(r$log[proof][[1L]]$status, 1L)
})

test_that("a join with multiple = \"error\" for \"all\" is false, and zutable raises in it (Lean, #26)", {
  local_check_env()
  s <- list(
    x = zutable::schema(g = string, v = int32),
    y = zutable::schema(h = string, k = int32)
  )
  all_pairs <- function(x, y) zutable::join(x, y, on = .(g == h))
  one_pair <- function(x, y) {
    zutable::join(x, y, on = .(g == h), multiple = "error")
  }
  proof_same(all_pairs, one_pair)
  r <- proof_check(all_pairs, s, seed = 20261211L)
  expect_identical(unname(r$status), "false")
  cl <- r$claims[[1L]]
  expect_true(cl$replay$violated)
  expect_identical(cl$replay$raised, "one_pair")
  x <- zutable::as_zutable(cl$counterexample$x, schema = s$x)
  y <- zutable::as_zutable(cl$counterexample$y, schema = s$y)
  expect_no_error(all_pairs(x, y))
  cnd <- expect_error(one_pair(x, y), class = "zutable_multiple_error")
  expect_identical(cl$replay$error, conditionMessage(cnd))
})

test_that("a rewrite whose checks cannot newly fail is still proven (Lean, #26)", {
  local_check_env()
  s <- same_schema()
  # The where moved before a select that computes an int32: q2 checks
  # fewer rows than q1 does.
  late <- function(x) x[, .(g, w = v + 1L)][g == "a"]
  early <- function(x) x[g == "a", .(g, w = v + 1L)]
  proof_same(late, early)
  proof_same_total(late, early, w)
  r <- proof_check(late, s, seed = 1L)
  expect_identical(unname(r$status), c("proven", "proven"))
  for (cl in r$claims) {
    expect_identical(axioms_beyond_lean(cl$axioms), character())
  }
  proof <- readLines(
    file.path(r$project, "Checks", lean_module("late"), "Proof1.lean"),
    encoding = "UTF-8"
  )
  expect_true(any(grepl("theorem claim1_ok", proof, fixed = TRUE)))
})

test_that("on the exact reading, the conjunct is proven on Float (Lean, #26)", {
  local_check_env()
  s <- same_schema()
  # z * 2 = z + z over the rationals, not proven on Float; both check
  # v + 1L on the same rows.
  doubled <- function(x) x[, .(g, w = z * 2, n = v + 1L)]
  added <- function(x) x[, .(g, w = z + z, n = v + 1L)]
  proof_same(doubled, added)
  r <- proof_check(doubled, s, seed = 1L)
  expect_identical(unname(r$status), "proven")
  cl <- r$claims[[1L]]
  expect_identical(cl$reading, "exact")
  # The ok part too rests on no other axiom (no sorryAx).
  expect_identical(axioms_beyond_lean(cl$axioms), "ZuProof.float64_exact")
  exact <- readLines(
    file.path(r$project, "Checks", lean_module("doubled"), "Exact1.lean"),
    encoding = "UTF-8"
  )
  expect_true(any(grepl("theorem claim1_ok", exact, fixed = TRUE)))
  expect_true(any(grepl("ok1 t1 ∧ exactClaim1", exact, fixed = TRUE)))
  # The same rows on the exact reading, but q2 raising where q1 does not,
  # is test-toolchain.R's: the exact reading's script runs for minutes on
  # it, and the time limit stops it.
})
