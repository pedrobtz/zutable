# The axioms a proof rests on (design §5.7, D16), as Lean's kernel
# collects them (zuproof_kernel, D35), and the report's list of them.

test_that("the report lists the axioms beyond Lean's own, float64_exact with its gloss", {
  expect_identical(
    axioms_beyond_lean(c("propext", "Classical.choice", "Quot.sound")),
    character()
  )
  expect_identical(
    axioms_beyond_lean(c(
      "propext",
      "ZuProof.float64_exact",
      "sorryAx",
      "Quot.sound"
    )),
    c("ZuProof.float64_exact", "sorryAx")
  )
  expect_identical(
    axioms_describe(character()),
    "none beyond Lean's own"
  )
  expect_identical(
    axioms_describe(c("ZuProof.float64_exact", "sorryAx")),
    paste(
      "ZuProof.float64_exact (float64 read as exact rationals: no rounding,",
      "NaN or infinities), sorryAx"
    )
  )
})

# In Lean ---------------------------------------------------------------------

test_that("the axioms the kernel lists, names in guillemets and beyond ASCII included, are Lean.collectAxioms's (Lean)", {
  local_check_env()
  s <- zutable::schema(v = int32)
  wq <- function(x) x[v > 0L, .(v)]
  proof_claim(wq, "v is positive", all(v > 0L))
  # A proof the script would close, resting on axioms of the user's whose
  # names Lean writes in guillemets, with a comma, a bracket and a letter
  # beyond ASCII: broken, each named as Lean names it (zuproof#59).
  dir <- local_proofs(list(
    wq = proof_file(
      "wq",
      c(
        "axiom first_ax : Nat",
        "axiom \u00absecond, ax\u00bb : Nat = Nat",
        "axiom \u00abthird]\u00bb : True",
        "axiom \u00e9t\u00e9 : True",
        "",
        "theorem Proof.\u00abv is positive\u00bb : Claim.\u00abv is positive\u00bb := by",
        "  have := first_ax",
        "  have := \u00absecond, ax\u00bb",
        "  have := \u00abthird]\u00bb",
        "  have := \u00e9t\u00e9",
        "  unfold Claim.\u00abv is positive\u00bb",
        "  zuproof_auto [query]"
      )
    )
  ))
  r <- proof_check(wq, s, seed = 1L, lean = dir)
  cl <- r$claims[[1L]]
  expect_identical(cl$hand$reason, "axioms")
  oracle <- project_axioms(
    r,
    NULL,
    "Proof.\u00abv is positive\u00bb",
    module = "Proofs.wq"
  )
  expect_identical(sort(cl$hand$axioms), sort(axioms_beyond_lean(oracle)))
  expect_setequal(
    cl$hand$axioms,
    c(
      "wq.first_ax",
      "wq.\u00absecond, ax\u00bb",
      "wq.\u00abthird]\u00bb",
      "wq.\u00e9t\u00e9"
    )
  )
})

test_that("D16: design \u00a71's loss is proven never negative under float64_exact alone (Lean)", {
  local_check_env()
  s <- zutable::schema(desk = string, pnl_stress = float64, pnl_base = float64)
  loss_by_desk <- function(positions) {
    positions[
      where = desk != "XVA",
      select = .(
        loss = sum(ifelse(pnl_stress - pnl_base > 0, pnl_stress - pnl_base, 0))
      ),
      by = desk
    ]
  }
  proof_claim(loss_by_desk, "loss is never negative", all(is.na(loss) | loss >= 0))
  r <- proof_check(loss_by_desk, s, seed = 1L)
  expect_identical(unname(r$status), "proven")
  cl <- r$claims[[1L]]
  # On Float the script cannot prove it; on the exact reading it does.
  # Tier 2 runs after (D31), in R: sum() is R's (D29).
  expect_identical(cl$reading, "exact")
  mod <- lean_module("loss_by_desk")
  expect_identical(
    vapply(r$log, function(l) paste(l$args, collapse = " "), ""),
    c(
      "build ZuProof zuproof_kernel",
      sprintf("build Checks.%s.%s", mod, c("Claims", "Proof1", "Exact1")),
      sprintf("exe zuproof_kernel --requests Checks/%s/Axioms.txt", mod),
      sprintf("lean Checks/%s/Sample.lean", mod)
    )
  )
  expect_identical(
    vapply(r$log, `[[`, 0L, "status"),
    c(0L, 0L, 1L, 0L, 0L, 0L)
  )
  expect_identical(cl$tier2, "tested")
  # The report's list is Lean's, as a set, and beyond Lean's own it is
  # float64_exact alone.
  oracle <- project_axioms(r, "Exact1", "claim1_exact_holds")
  expect_identical(sort(cl$axioms), sort(oracle))
  expect_identical(axioms_beyond_lean(cl$axioms), "ZuProof.float64_exact")
  out <- utils::capture.output(print(r))
  expect_identical(
    out[[3L]],
    paste(
      "    axioms: ZuProof.float64_exact (float64 read as exact rationals:",
      "no rounding, NaN or infinities)"
    )
  )
  expect_identical(
    out[[4L]],
    paste(
      "    tested in zutable; R's sum() and mean() not modelled: no",
      "counterexample in 100 random tables"
    )
  )
})

test_that("a claim that does not look at float64 values is proven on Float, with no axiom (Lean)", {
  local_check_env()
  s <- zutable::schema(desk = string, pnl_stress = float64, pnl_base = float64)
  loss_by_desk <- function(positions) {
    positions[
      desk != "XVA",
      .(
        loss = sum(ifelse(pnl_stress - pnl_base > 0, pnl_stress - pnl_base, 0))
      ),
      by = desk
    ]
  }
  proof_claim(loss_by_desk, "one row per desk", !anyDuplicated(desk))
  # A float64 key: grouped by zutable's equality, so one row per key.
  by_stress <- function(positions) {
    positions[, .(n = count()), by = pnl_stress]
  }
  proof_claim(by_stress, "one row per stress", !anyDuplicated(pnl_stress))
  for (q in c("loss_by_desk", "by_stress")) {
    r <- eval(call("proof_check", as.name(q), s, seed = 1L))
    expect_identical(unname(r$status), "proven", label = q)
    cl <- r$claims[[1L]]
    expect_identical(cl$reading, "float", label = q)
    expect_identical(
      sort(cl$axioms),
      sort(project_axioms(r, "Proof1", "claim1_holds")),
      label = q
    )
    expect_identical(axioms_beyond_lean(cl$axioms), character(), label = q)
    out <- utils::capture.output(print(r))
    expect_identical(out[[3L]], "    axioms: none beyond Lean's own", label = q)
  }
})

test_that("NOT NULL columns and assumptions are hypotheses of the exact reading (Lean)", {
  local_check_env()
  s <- zutable::schema(g = not_null(string), x = float64)
  shifted <- function(t) t[, .(g, y = x + 1)]
  proof_assume(shifted, all(is.na(x) | x >= 0))
  proof_claim(shifted, "y is at least 1", all(is.na(y) | y >= 1))
  r <- proof_check(shifted, s, seed = 1L)
  # Without the assumption it would be false (x = -1.5); with it, it holds
  # on the exact reading, and on Float it is not proven.
  expect_identical(unname(r$status), "proven")
  expect_identical(r$claims[[1L]]$reading, "exact")
  expect_identical(
    axioms_beyond_lean(r$claims[[1L]]$axioms),
    "ZuProof.float64_exact"
  )
  exact <- readLines(
    file.path(r$project, "Checks", lean_module("shifted"), "Exact1.lean"),
    encoding = "UTF-8"
  )
  expect_true(any(grepl("h.1 h.2", exact, fixed = TRUE)))
})

test_that("tier 2 runs after a proof on the exact reading; a counterexample zutable confirms makes it false (D31, #58, Lean)", {
  local_check_env()
  s <- zutable::schema(x = float64)
  # (x + 1) - x is 1 on the rationals, not on doubles: 1e17 + 1 is 1e17.
  q_inc <- function(t) t[, .(x, y = x + 1)]
  proof_claim(q_inc, "y is one more than x", all(is.na(x) | y - x == 1))
  r <- proof_check(q_inc, s, seed = 1L)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "false")
  expect_identical(cl$reading, "exact")
  expect_identical(cl$tier2, "false")
  expect_identical(cl$note, "proven on the exact reading only")
  expect_identical(cl$replay$violated, TRUE)
  # The round trip: zutable's result on the counterexample fails it.
  res <- q_inc(zutable::as_zutable(cl$counterexample, schema = s))
  expect_false(claim_eval(claims_of("q_inc")$claims[[1L]], res))
  out <- utils::capture.output(print(r))
  expect_identical(
    out[[2L]],
    "  y is one more than x   false, proven on the exact reading only"
  )
  # A claim tier 2 does not refute stays proven, with its count.
  claims_clear()
  proof_claim(q_inc, "y is at least x", all(is.na(x) | y >= x))
  r <- proof_check(q_inc, s, seed = 1L, tests = 50L)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "proven")
  expect_identical(cl$tier2, "tested")
  out <- utils::capture.output(print(r))
  expect_identical(
    out[grep("^    tested", out)],
    "    tested: no counterexample in 50 random tables"
  )
})

test_that("a claim on sum() proven on the exact reading is tested after in zutable, and found false (D29, D31, Lean)", {
  local_check_env()
  s <- zutable::schema(z = float64)
  # t - s is 1 on the rationals; at z = 1e300, s + 1 is s.
  ms <- function(x) x[, .(s = sum(z), t = sum(z) + 1)]
  proof_claim(ms, "t is one more than s", all(is.na(s) | t - s == 1))
  r <- proof_check(ms, s, seed = 1L)
  cl <- r$claims[[1L]]
  expect_identical(cl$reading, "exact")
  expect_identical(cl$status, "false")
  expect_identical(
    cl$note,
    paste(
      "proven on the exact reading only; tested in zutable; R's sum() and",
      "mean() not modelled"
    )
  )
  expect_identical(cl$replay$violated, TRUE)
  res <- ms(zutable::as_zutable(cl$counterexample, schema = s))
  expect_false(claim_eval(claims_of("ms")$claims[[1L]], res))
  # Tier 2 ran in R, on the tables Lean drew: no Test1.
  args <- vapply(r$log, function(l) paste(l$args, collapse = " "), "")
  mod <- lean_module("ms")
  expect_identical(
    args[-1L],
    c(
      sprintf("build Checks.%s.%s", mod, c("Claims", "Proof1", "Exact1")),
      sprintf("exe zuproof_kernel --requests Checks/%s/Axioms.txt", mod),
      sprintf("lean Checks/%s/Sample.lean", mod)
    )
  )
})
