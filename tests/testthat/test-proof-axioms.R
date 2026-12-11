# The axioms a proof rests on (design §5.7, D16): what Lean's
# `#print axioms` prints for each proven claim, read as a set by
# axioms_read(), and the report's list of them.

test_that("axioms_read() reads what #print axioms prints, as a set", {
  # Recorded from Lean v4.36.0: `lake env lean` prints a message as it is,
  # `lake build` after `info: <file>:<line>:<col>: `, the first time and
  # when it replays a build; a long list breaks after every comma.
  own <- c("propext", "Classical.choice", "Quot.sound")
  cases <- list(
    list(
      out = "'Fixture.t_none' does not depend on any axioms",
      thm = "t_none",
      want = character()
    ),
    list(
      out = "'Fixture.t_lean' depends on axioms: [propext, Classical.choice, Quot.sound]",
      thm = "t_lean",
      want = own
    ),
    list(
      out = c(
        "\u2714 [118/120] Built Checks.Q0123456789ab.Claims (2.1s)",
        "\u2714 [119/120] Built Checks.Q0123456789ab.Exact1 (5.3s)",
        paste(
          "info: Checks/Q0123456789ab/Exact1.lean:21:0:",
          "'loss_by_desk.claim1_exact_holds' depends on axioms:",
          "[propext, Classical.choice, Quot.sound, ZuProof.float64_exact]"
        ),
        "Build completed successfully (120 jobs)."
      ),
      thm = "claim1_exact_holds",
      want = c(own, "ZuProof.float64_exact")
    ),
    list(
      out = c(
        "'Fixture.t_several' depends on axioms: [propext,",
        " Classical.choice,",
        " Fixture.first_ax,",
        " Fixture.\u00absecond, ax\u00bb,",
        " Fixture.\u00abthird]\u00bb,",
        " Quot.sound]"
      ),
      thm = "t_several",
      want = c(
        own,
        "Fixture.first_ax",
        "Fixture.\u00absecond, ax\u00bb",
        "Fixture.\u00abthird]\u00bb"
      )
    ),
    list(
      out = c(
        "A.lean:14:8: warning: declaration uses `sorry`",
        "'Fixture.t_sorry' depends on axioms: [sorryAx]"
      ),
      thm = "t_sorry",
      want = "sorryAx"
    ),
    list(
      out = paste(
        "'Fixture.t_native' depends on axioms:",
        "[Fixture.t_native._native.native_decide.ax_1_1]"
      ),
      thm = "t_native",
      want = "Fixture.t_native._native.native_decide.ax_1_1"
    ),
    # Windows line ends, and a name that holds the message's own words.
    list(
      out = c(
        "'\u00abq.claim1_holds' depends on axioms: [x\u00bb.claim1_holds' depends on axioms: [propext,\r",
        " Quot.sound]\r"
      ),
      thm = "claim1_holds",
      want = c("propext", "Quot.sound")
    ),
    list(
      out = "'Fixture.\u00abweird name\u00bb' depends on axioms: [Fixture.\u00abthird]\u00bb]",
      thm = "\u00abweird name\u00bb",
      want = "Fixture.\u00abthird]\u00bb"
    )
  )
  for (case in cases) {
    got <- axioms_read(case$out, case$thm)
    expect_type(got, "character")
    expect_identical(sort(got), sort(case$want), label = case$thm)
  }
})

test_that("axioms_read() reads the last of two messages for one theorem (#45)", {
  # Design §5.7: the last message counts, as when a build is replayed.
  dep <- "'q.claim1_holds' depends on axioms: [sorryAx]"
  none <- "'q.claim1_holds' does not depend on any axioms"
  expect_identical(axioms_read(c(dep, none), "claim1_holds"), character())
  expect_identical(axioms_read(c(none, dep), "claim1_holds"), "sorryAx")
})

test_that("axioms_read() refuses output it cannot read", {
  bad <- list(
    "error: unknown constant 'q.claim1_holds'",
    "'q.claim2_holds' depends on axioms: [propext]",
    "'q.claim1_holds' depends on axioms: [propext,",
    "'q.claim1_holds' depends on axioms: [propext, , Quot.sound]",
    character()
  )
  for (out in bad) {
    expect_error(
      axioms_read(out, "claim1_holds"),
      class = "zuproof_lean_error"
    )
  }
})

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

test_that("axioms_read() gives the set Lean.collectAxioms gives, on fixture proofs (Lean)", {
  dir <- lean_built()
  fx <- axioms_fixture()
  out <- lean_run(dir, fx$text)
  expect(
    identical(out$status, 0L),
    paste(c("Lean failed:", utils::tail(out$output, 40L)), collapse = "\n")
  )
  oracle <- grep("^#axiom ", out$output, value = TRUE)
  printed <- out$output[!startsWith(out$output, "#axiom ")]
  for (thm in fx$thms) {
    prefix <- sprintf("#axiom Fixture.%s ", thm)
    want <- substring(
      oracle[startsWith(oracle, prefix)],
      nchar(prefix) + 1L
    )
    got <- axioms_read(printed, thm)
    expect_identical(sort(got), sort(want), label = thm)
  }
  # Every kind occurs: none, Lean's own, a sorry and native_decide's.
  sets <- lapply(fx$thms, function(t) axioms_read(printed, t))
  expect_identical(sets[[1L]], character())
  expect_true("sorryAx" %in% sets[[5L]])
  expect_match(sets[[6L]], "native_decide", fixed = TRUE)
  expect_true("ZuProof.float64_exact" %in% sets[[7L]])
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
  claim(loss_by_desk, "loss is never negative", all(is.na(loss) | loss >= 0))
  r <- check(loss_by_desk, s, seed = 1L)
  expect_identical(unname(r$status), "proven")
  cl <- r$claims[[1L]]
  # On Float the script cannot prove it; on the exact reading it does.
  # Tier 2 runs after (D31), in R: sum() is R's (D29).
  expect_identical(cl$reading, "exact")
  mod <- lean_module("loss_by_desk")
  expect_identical(
    vapply(r$log, function(l) paste(l$args, collapse = " "), ""),
    c(
      "build ZuProof",
      sprintf("build Checks.%s.%s", mod, c("Claims", "Proof1", "Exact1")),
      sprintf("lean Checks/%s/Sample.lean", mod)
    )
  )
  expect_identical(
    vapply(r$log, `[[`, 0L, "status"),
    c(0L, 0L, 1L, 0L, 0L)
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
  claim(loss_by_desk, "one row per desk", !anyDuplicated(desk))
  # A float64 key: grouped by zutable's equality, so one row per key.
  by_stress <- function(positions) {
    positions[, .(n = count()), by = pnl_stress]
  }
  claim(by_stress, "one row per stress", !anyDuplicated(pnl_stress))
  for (q in c("loss_by_desk", "by_stress")) {
    r <- eval(call("check", as.name(q), s, seed = 1L))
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
  assume(shifted, all(is.na(x) | x >= 0))
  claim(shifted, "y is at least 1", all(is.na(y) | y >= 1))
  r <- check(shifted, s, seed = 1L)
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
  claim(q_inc, "y is one more than x", all(is.na(x) | y - x == 1))
  r <- check(q_inc, s, seed = 1L)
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
  claim(q_inc, "y is at least x", all(is.na(x) | y >= x))
  r <- check(q_inc, s, seed = 1L, tests = 50L)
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
  claim(ms, "t is one more than s", all(is.na(s) | t - s == 1))
  r <- check(ms, s, seed = 1L)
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
      sprintf("lean Checks/%s/Sample.lean", mod)
    )
  )
})
