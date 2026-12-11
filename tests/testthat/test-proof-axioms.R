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

# The axioms of each theorem as Lean.collectAxioms finds them, one per
# line, beside `#print axioms` of the same theorem.
axioms_fixture <- function() {
  thms <- c(
    "t_none",
    "t_lean",
    "t_one",
    "t_several",
    "t_sorry",
    "t_native",
    "t_exact",
    "\u00abweird name\u00bb"
  )
  list(
    thms = thms,
    text = c(
      "import ZuProof",
      "",
      "namespace Fixture",
      "",
      "axiom first_ax : Nat",
      "axiom \u00absecond, ax\u00bb : Nat = Nat",
      "axiom \u00abthird]\u00bb : True",
      "",
      "theorem t_none : 1 + 1 = 2 := rfl",
      "theorem t_lean : \u2200 p : Prop, p \u2228 \u00acp := Classical.em",
      "theorem t_one : first_ax = first_ax := rfl",
      paste(
        "theorem t_several : first_ax = first_ax \u2227 (Nat = Nat) \u2227 True",
        "\u2227 (\u2200 p : Prop, p \u2228 \u00acp) :="
      ),
      "  \u27e8rfl, \u00absecond, ax\u00bb, \u00abthird]\u00bb, Classical.em\u27e9",
      "theorem t_sorry : 2 + 2 = 5 := sorry",
      "theorem t_native : 10 * 10 = 100 := by native_decide",
      paste(
        "theorem t_exact : ZuProof.float64_exact 1 = ZuProof.float64_exact 1",
        ":= rfl"
      ),
      "theorem \u00abweird name\u00bb : True := \u00abthird]\u00bb",
      "",
      "end Fixture",
      "",
      sprintf("#print axioms Fixture.%s", thms),
      "",
      "open Lean Elab Command in",
      "#eval show CommandElabM Unit from do",
      sprintf(
        "  for n in [%s] do",
        paste(sprintf("`Fixture.%s", thms), collapse = ", ")
      ),
      "    for a in (\u2190 liftCoreM (Lean.collectAxioms n)) do",
      "      IO.println s!\"#axiom {n} {a}\""
    )
  )
}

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

# The axioms of `theorem` in check()'s project, as Lean.collectAxioms
# finds them: the oracle of the report's list.
project_axioms <- function(report, file, theorem) {
  mod <- lean_module(report$query)
  text <- c(
    sprintf("import Checks.%s.%s", mod, file),
    "open Lean Elab Command in",
    "#eval show CommandElabM Unit from do",
    sprintf(
      "  for a in (\u2190 liftCoreM (Lean.collectAxioms `%s.%s)) do",
      report$query,
      theorem
    ),
    "    IO.println s!\"#axiom {a}\""
  )
  path <- file.path(report$project, "Oracle.lean")
  write_utf8(text, path)
  withr::defer(unlink(path))
  out <- lake_run(report$toolchain, report$project, c("lean", "Oracle.lean"))
  expect_identical(out$status, 0L)
  sub("^#axiom ", "", grep("^#axiom ", out$output, value = TRUE))
}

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
  expect_identical(cl$reading, "exact")
  expect_identical(
    vapply(r$log, function(l) paste(l$args, collapse = " "), ""),
    sprintf(
      "build Checks.%s.%s",
      lean_module("loss_by_desk"),
      c("Claims", "Proof1", "Exact1")
    )
  )
  expect_identical(vapply(r$log, `[[`, 0L, "status"), c(0L, 1L, 0L))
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
