# Hand proofs (design §5.5, tier 3; D27; roadmap Stage 7). A claim's
# statement is `<query>.Claim.«<description>»`, a hand proof is the theorem
# `<query>.Proof.«<description>»` in `Proofs/<query>.lean` under the
# directory check(lean = ) reads, which imports `Checks.<query>`. The
# oracle is Lean's kernel: a hand proof is proven when Lean accepts it as a
# proof of the statement as generated now, and broken otherwise.

# Names -------------------------------------------------------------------------

test_that("a claim's description names its statement in Lean; one Lean cannot spell is refused", {
  withr::defer(claims_clear())
  q <- function(x) x[, .(v)]
  for (bad in c(
    "a » b",
    "« a",
    "tab\there",
    "two\nlines",
    "del\u007f",
    "c1 \u0085"
  )) {
    cnd <- expect_error(
      claim(q, bad, all(v > 0L)),
      class = "zuproof_claim_error",
      label = encodeString(bad)
    )
    expect_match(conditionMessage(cnd), "Claim.", fixed = TRUE)
  }
  expect_length(claims_of("q")$claims, 0L)
  # Spaces, letters beyond ASCII, a Lean keyword, dots, quotes and a comment
  # end are spelled in guillemets; a plain identifier as it is.
  ok <- c(
    "one row per desk",
    "été",
    "theorem",
    "a.b",
    "\"q\" -/",
    "nonneg"
  )
  for (d in ok) {
    claim(q, d, all(v > 0L))
  }
  expect_identical(
    vapply(claims_of("q")$claims, function(cl) hand_name(cl$description), ""),
    c(
      "«one row per desk»",
      "«été»",
      "«theorem»",
      "«a.b»",
      "«\"q\" -/»",
      "nonneg"
    )
  )
})

test_that("same() and same_total() refuse a second query whose name Lean cannot spell in a description", {
  # In a UTF-8 session, where R writes the name as it is.
  utf8_session()
  withr::defer(claims_clear())
  q <- function(x) x[, .(v)]
  e <- new.env()
  assign("q", q, envir = e)
  assign("q\u00bb2", q, envir = e)
  for (text in c("same(q, `q\u00bb2`)", "same_total(q, `q\u00bb2`, v)")) {
    expect_error(
      eval(parse(text = text, encoding = "UTF-8")[[1L]], e),
      class = "zuproof_claim_error",
      label = text
    )
  }
  expect_length(claims_of("q")$claims, 0L)
})

test_that("a hand proof's module is the query's name when it is a plain Lean identifier", {
  for (name in c("loss_by_desk", "Q", "risk2", "Proofs")) {
    expect_true(hand_plain(name), label = name)
  }
  for (name in c(
    "loss.by.desk",
    "pkg::q",
    "fun",
    "theorem",
    "été",
    "_x",
    "x'",
    "1x",
    "my q",
    "",
    NA_character_
  )) {
    expect_false(hand_plain(name), label = encodeString(name))
  }
})

test_that("a name too long for Lake's build files of its module is not plain (#39)", {
  # Lake writes `<name>.olean.private.hash` for the alias and the proof
  # file, 19 bytes beyond the name, and a file name has at most 255.
  expect_identical(hand_name_max, 255L - nchar(".olean.private.hash"))
  for (n in c(1L, hand_name_max - 1L, hand_name_max)) {
    expect_true(hand_plain(strrep("z", n)), label = n)
  }
  for (n in c(hand_name_max + 1L, 250L, 251L, 10000L)) {
    expect_false(hand_plain(strrep("z", n)), label = n)
  }
  # So check() writes no alias for one: the file name would be too long
  # at 251 (`<name>.lean`), and Lake's would be from 237 on.
  project <- withr::local_tempdir()
  for (n in c(hand_name_max + 1L, 250L, 251L)) {
    expect_null(hand_alias_write(project, strrep("z", n), "Qabc"), label = n)
  }
  expect_false(dir.exists(file.path(project, "Checks")))
  at <- hand_alias_write(project, strrep("z", hand_name_max), "Qabc")
  expect_identical(basename(at), paste0(strrep("z", hand_name_max), ".lean"))
  expect_true(file.exists(at))
  # A description has no such limit: a long plain one is still found bare
  # in a proof file.
  long <- strrep("d", 300L)
  expect_true(hand_mentions(
    sprintf("theorem Proof.%s : Claim.%s := by", long, long),
    long
  ))
  # Nor is a proof file read for a long query name.
  expect_null(hand_file(
    list(dir = project, proofs = paste0("Proofs.", strrep("z", 251L))),
    strrep("z", 251L)
  ))
})

test_that("Claims.lean declares each claim's statement as Claim.<description>, and its exact reading's", {
  withr::defer(claims_clear())
  loss_by_desk <- risk_query()
  claim(loss_by_desk, "loss is never negative", all(is.na(loss) | loss >= 0))
  claim(loss_by_desk, "no desk is NA", all(!is.na(desk)))
  claim(loss_by_desk, "nonneg", all(loss >= 0 | is.na(loss)))
  x <- check_claims_lean(loss_by_desk, "loss_by_desk", risk_schema())
  files <- check_files(x$tr, x$claims, "Qrisk", 10L, 1L)
  text <- files[["Claims.lean"]]
  for (i in seq_along(x$claims$claims)) {
    cl <- x$claims$claims[[i]]
    name <- hand_name(cl$claim$description)
    # The statement ProofN proves, and the one ExactN proves on the exact
    # reading, word for word.
    expect_true(
      grepl(
        paste0(
          "abbrev Claim.",
          name,
          " : Prop :=\n    ",
          cl$statement,
          "\n"
        ),
        text,
        fixed = TRUE
      ),
      label = name
    )
    expect_true(
      grepl(
        paste0("    ", cl$statement, " := by\n"),
        files[[sprintf("Proof%d.lean", i)]],
        fixed = TRUE
      )
    )
    expect_true(
      grepl(
        paste0(
          "abbrev Claim.",
          name,
          ".exact : Prop :=\n    ",
          cl$exact$statement,
          "\n"
        ),
        text,
        fixed = TRUE
      ),
      label = name
    )
  }
  # No hand proof without check(lean = ): no probe, no Hand modules.
  expect_false(any(grepl("^Hand", names(files))))
})

test_that("check() writes Checks/<query>.lean, which imports the query's claims, for a plain name", {
  project <- withr::local_tempdir()
  hand_alias_write(project, "loss_by_desk", "Qabc")
  path <- file.path(project, "Checks", "loss_by_desk.lean")
  expect_true(file.exists(path))
  expect_identical(
    readLines(path, encoding = "UTF-8")[[2L]],
    "import Checks.Qabc.Claims"
  )
  # A name a module cannot have: nothing written.
  hand_alias_write(project, "loss.by.desk", "Qdef")
  hand_alias_write(project, "pkg::q", "Qdef")
  expect_identical(
    list.files(file.path(project, "Checks")),
    "loss_by_desk.lean"
  )
  # A name that differs only in case, on a file system that does not tell
  # them apart: the file takes the name of the query checked last, which is
  # the one it imports.
  hand_alias_write(project, "Loss_by_desk", "Qghi")
  files <- list.files(file.path(project, "Checks"))
  expect_true("Loss_by_desk.lean" %in% files)
  expect_identical(
    readLines(
      file.path(project, "Checks", "Loss_by_desk.lean"),
      encoding = "UTF-8"
    )[[2L]],
    "import Checks.Qghi.Claims"
  )
})

test_that("a directory of hand proofs alone is a lean directory, and the lakefile reads Proofs/", {
  dir <- local_proofs()
  lib <- user_lean(dir)
  expect_identical(lib$modules, character())
  expect_identical(lib$proofs, "Proofs.loss_by_desk")
  # Files under Proofs/ that are not module names are left out.
  writeLines("x", file.path(dir, "Proofs", "my proof.lean"))
  writeLines("x", file.path(dir, "Proofs", ".hidden.lean"))
  expect_identical(user_lean(dir)$proofs, "Proofs.loss_by_desk")
  # Still refused: a directory with no module at all.
  empty <- withr::local_tempdir()
  dir.create(file.path(empty, "Proofs"))
  expect_error(user_lean(empty), class = "zuproof_type_error")
  # The lakefile: no User library without modules, and Proofs/ as a library
  # of its own, from the same directory.
  withr::local_options(zuproof.lean_path = "/opt/lean dir")
  plain <- lean_lakefile()
  lakefile <- lean_lakefile(list(
    dir = "/home/u/my lean é",
    roots = character(),
    proofs = "Proofs.loss_by_desk"
  ))
  expect_identical(
    substring(lakefile, nchar(plain) + 1L),
    paste0(
      "\n[[lean_lib]]\nname = \"UserProofs\"\n",
      "srcDir = \"/home/u/my lean é\"\nglobs = [\"Proofs.+\"]\n"
    )
  )
  both <- lean_lakefile(list(
    dir = "/u",
    roots = "Risk",
    proofs = "Proofs.loss_by_desk"
  ))
  expect_match(both, "name = \"User\"\n", fixed = TRUE)
  expect_match(both, "name = \"UserProofs\"\n", fixed = TRUE)
})

test_that("a file that does not build is read for the claims it names", {
  text <- c(
    "theorem Proof.«no desk is NA» : Claim.«no desk is NA» := by",
    "  sorry",
    "theorem Proof.nonneg : Claim.nonneg := by simp",
    "-- nonnegative, not_nonneg and nonneg' are other names",
    # Comments are left out, and a description that is not a plain
    # identifier is a name only in guillemets.
    "-- todo: Proof.«one row per desk», negative",
    "/- Proof.«one row per desk»",
    "   negative -/",
    "def note := \"one row per desk\""
  )
  descriptions <- c(
    "no desk is NA",
    "nonneg",
    "one row per desk",
    "NA",
    "negative"
  )
  expect_identical(
    hand_mentions(text, descriptions),
    c(TRUE, TRUE, FALSE, FALSE, FALSE)
  )
  # A plain name in guillemets is the same Lean name.
  expect_identical(
    hand_mentions("theorem Proof.«nonneg» : True := trivial", "nonneg"),
    TRUE
  )
  expect_identical(hand_mentions(character(), "nonneg"), FALSE)
})

# check() with a stand-in for lake ----------------------------------------------

test_that("check() tries a hand proof before the script, and reports it proven or broken (#9)", {
  skip_on_os("windows") # scripted_lake() is a shell script
  # The report prints the names in guillemets as they are.
  utf8_session()
  withr::defer(claims_clear())
  dir <- withr::local_tempdir()
  withr::local_envvar(R_USER_CACHE_DIR = file.path(dir, "cache"))
  withr::local_options(zuproof.elan_home = dir)
  user <- local_proofs(list(
    q = proof_file(
      "q",
      c(
        "theorem Proof.«v positive» : Claim.«v positive» := by",
        "  sorry"
      )
    )
  ))
  s <- zutable::schema(v = int32)
  q <- function(x) x[v > 0L, .(v)]
  claim(q, "v positive", all(v > 0L))
  claim(q, "one row per v", !anyDuplicated(v))
  proof2 <- list(
    output = "info: x.lean:1:0: 'q.claim2_holds' does not depend on any axioms"
  )
  steps <- function(r) {
    sub(
      "^Checks[./]Q[0-9a-f]+[./]",
      "",
      vapply(r$log, function(l) l$args[[2L]], "")
    )
  }
  # Proven by hand: no script for that claim; the other has no hand proof.
  scripted_lake(
    dir,
    list(
      "build ZuProof" = list(),
      "build *.Claims" = list(),
      "lean */Hands.lean" = list(
        output = c("#zuproof hand 1 float", "#zuproof hand 2 none")
      ),
      "build *.Hand1" = list(
        output = "info: x.lean:1:0: 'q.claim1_hand' depends on axioms: [sorryAx]"
      ),
      "build *.Proof2" = proof2
    )
  )
  r <- check(q, s, seed = 1L, lean = user)
  expect_identical(
    steps(r),
    c("ZuProof", "Claims", "Hands.lean", "Hand1", "Proof2")
  )
  expect_identical(unname(r$status), c("proven", "proven"))
  cl <- r$claims[[1L]]
  expect_identical(cl$hand$status, "proven")
  expect_identical(cl$hand$theorem, "q.Proof.«v positive»")
  expect_identical(cl$reading, "float")
  expect_identical(cl$axioms, "sorryAx")
  expect_null(r$claims[[2L]]$hand)
  expect_identical(r$proofs$file, "Proofs/q.lean")
  out <- utils::capture.output(print(r))
  at <- grep("^  v positive", out)
  expect_match(out[[at]], "proven by hand$")
  expect_identical(out[[at + 1L]], "    axioms: sorryAx")
  expect_match(out[[grep("one row per v", out, fixed = TRUE)]], "proven$")
  # Broken, the statement changed: tier 2, no script.
  scripted_lake(
    dir,
    list(
      "build ZuProof" = list(),
      "build *.Claims" = list(),
      "lean */Hands.lean" = list(
        output = c("#zuproof hand 1 other", "#zuproof hand 2 none")
      ),
      "lean */Test1.lean" = list(output = "#zuproof tested 1"),
      "build *.Proof2" = proof2
    )
  )
  r <- check(q, s, seed = 1L, lean = user)
  expect_identical(
    steps(r),
    c("ZuProof", "Claims", "Hands.lean", "Test1.lean", "Proof2")
  )
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "broken")
  expect_identical(cl$hand$status, "broken")
  expect_identical(cl$hand$reason, "type")
  expect_identical(cl$tier2, "tested")
  expect_null(cl$axioms)
  out <- utils::capture.output(print(r))
  at <- grep("^  v positive", out)
  expect_match(out[[at]], "broken$")
  expect_true(startsWith(
    out[[at + 1L]],
    "    hand proof: q.Proof.«v positive» does not have the claim's statement"
  ))
  expect_true(any(grepl(
    "^    tested: no counterexample in 100 random tables$",
    out
  )))
  # Broken, Lean rejects the proof of the right statement.
  scripted_lake(
    dir,
    list(
      "build ZuProof" = list(),
      "build *.Claims" = list(),
      "lean */Hands.lean" = list(
        output = c("#zuproof hand 1 float", "#zuproof hand 2 none")
      ),
      "build *.Hand1" = list(
        output = c("error: Hand1.lean:9:2: type mismatch", "  more"),
        status = 1L
      ),
      "lean */Test1.lean" = list(output = "#zuproof gaveup 1"),
      "build *.Proof2" = proof2
    )
  )
  r <- check(q, s, seed = 1L, lean = user)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "broken")
  expect_identical(cl$hand$reason, "check")
  expect_identical(cl$tier2, "unknown")
  out <- utils::capture.output(print(r))
  expect_true(any(grepl("^      error: Hand1.lean:9:2: type mismatch$", out)))
  # The file does not build: the claims it names are broken, the others
  # go through the script.
  scripted_lake(
    dir,
    list(
      "build ZuProof" = list(),
      "build *.Claims" = list(),
      "lean */Hands.lean" = list(
        output = c("error: Proofs/q.lean:5:2: unsolved goals"),
        status = 1L
      ),
      "lean */Test1.lean" = list(output = "#zuproof tested 1"),
      "build *.Proof2" = proof2
    )
  )
  r <- check(q, s, seed = 1L, lean = user)
  expect_identical(
    steps(r),
    c("ZuProof", "Claims", "Hands.lean", "Test1.lean", "Proof2")
  )
  expect_identical(r$claims[[1L]]$hand$reason, "build")
  expect_false(r$proofs$built)
  expect_identical(unname(r$status), c("broken", "proven"))
  out <- utils::capture.output(print(r))
  at <- grep("^  v positive", out)
  expect_identical(
    out[[at + 1L]],
    "    hand proof: Proofs/q.lean does not build:"
  )
  expect_identical(
    out[[at + 2L]],
    "      error: Proofs/q.lean:5:2: unsolved goals"
  )
})

test_that("a probe that does not answer for every claim stops check() with a Lean error", {
  skip_on_os("windows") # scripted_lake() is a shell script
  withr::defer(claims_clear())
  dir <- withr::local_tempdir()
  withr::local_envvar(R_USER_CACHE_DIR = file.path(dir, "cache"))
  withr::local_options(zuproof.elan_home = dir)
  user <- local_proofs(list(
    q = proof_file(
      "q",
      "theorem Proof.«v positive» : Claim.«v positive» := by simp"
    )
  ))
  s <- zutable::schema(v = int32)
  q <- function(x) x[v > 0L, .(v)]
  claim(q, "v positive", all(v > 0L))
  claim(q, "one row per v", !anyDuplicated(v))
  # Claim 2's line is missing, and claim 1's is there twice: no proof
  # runs on what Lean did not say.
  for (said in list(
    "#zuproof hand 1 float",
    c("#zuproof hand 1 float", "#zuproof hand 1 none", "#zuproof hand 2 none"),
    c("#zuproof hand 1 float", "#zuproof hand 2 maybe")
  )) {
    scripted_lake(
      dir,
      list(
        "build ZuProof" = list(),
        "build *.Claims" = list(),
        "lean */Hands.lean" = list(output = said)
      )
    )
    cnd <- expect_error(
      check(q, s, seed = 1L, lean = user),
      class = "zuproof_lean_error"
    )
    expect_identical(cnd$output, said)
  }
})

test_that("a hand proof stopped at the time limit is broken, and says so (#9, D26)", {
  skip_on_os("windows") # scripted_lake() is a shell script
  withr::defer(claims_clear())
  dir <- withr::local_tempdir()
  withr::local_envvar(R_USER_CACHE_DIR = file.path(dir, "cache"))
  withr::local_options(zuproof.elan_home = dir)
  user <- local_proofs(list(
    q = proof_file(
      "q",
      "theorem Proof.«v positive» : Claim.«v positive» := by simp"
    )
  ))
  s <- zutable::schema(v = int32)
  q <- function(x) x[v > 0L, .(v)]
  claim(q, "v positive", all(v > 0L))
  # The proof's check runs past the limit.
  scripted_lake(
    dir,
    list(
      "build ZuProof" = list(),
      "build *.Claims" = list(),
      "lean */Hands.lean" = list(output = "#zuproof hand 1 float"),
      "build *.Hand1" = list(sleep = 20),
      "lean */Test1.lean" = list(output = "#zuproof tested 1")
    )
  )
  r <- check(q, s, seed = 1L, lean = user, timeout = 2)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "broken")
  expect_identical(cl$hand$reason, "stopped")
  expect_identical(cl$stopped, "hand")
  out <- utils::capture.output(print(r))
  expect_identical(
    out[[grep("^  v positive", out) + 1L]],
    "    hand proof: Lean stopped after 2 s"
  )
  # Building the file runs past it: the claims it names are broken.
  scripted_lake(
    dir,
    list(
      "build ZuProof" = list(),
      "build *.Claims" = list(),
      "lean */Hands.lean" = list(sleep = 20),
      "lean */Test1.lean" = list(output = "#zuproof tested 1")
    )
  )
  r <- check(q, s, seed = 1L, lean = user, timeout = 2)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "broken")
  expect_identical(cl$hand$reason, "stopped")
  expect_true(r$proofs$stopped)
})

# Lean --------------------------------------------------------------------------

test_that("the risk example goes through all three tiers, one claim proven by hand (Lean)", {
  local_check_env()
  dir <- local_proofs()
  if (isTRUE(l10n_info()[["UTF-8"]])) {
    expect_match(dir, "proofs é", fixed = TRUE)
  }
  before <- dir_fingerprint(dir)
  loss_by_desk <- risk_query()
  loss_total <- function(positions) {
    positions[
      where = desk != "XVA",
      select = .(
        loss = sum(ifelse(pnl_stress - pnl_base > 0, pnl_stress - pnl_base, 0))
      )
    ]
  }
  claim(loss_by_desk, "loss is never negative", all(is.na(loss) | loss >= 0))
  claim(loss_by_desk, "one row per desk", !anyDuplicated(desk))
  claim(loss_by_desk, "no desk is NA", all(!is.na(desk)))
  same_total(loss_by_desk, loss_total, loss)
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  expect_identical(
    r$status,
    c(
      `loss is never negative` = "proven",
      `one row per desk` = "proven",
      `no desk is NA` = "proven",
      `same total of loss as loss_total` = "tested"
    )
  )
  # Tier 1, the script: on the exact reading under float64_exact, and on
  # Float with no axiom.
  expect_null(r$claims[[1L]]$hand)
  expect_identical(r$claims[[1L]]$reading, "exact")
  expect_identical(
    axioms_beyond_lean(r$claims[[1L]]$axioms),
    "ZuProof.float64_exact"
  )
  expect_identical(axioms_beyond_lean(r$claims[[2L]]$axioms), character())
  # Tier 3, by hand: the axioms of the theorem Lean checked against the
  # statement, as Lean.collectAxioms finds them, and those of the user's
  # own theorem.
  cl <- r$claims[[3L]]
  expect_identical(cl$hand$status, "proven")
  expect_identical(cl$reading, "float")
  expect_identical(
    sort(cl$axioms),
    sort(project_axioms(r, "Hand3", "claim3_hand"))
  )
  expect_identical(
    sort(cl$axioms),
    sort(project_axioms(r, "Hand3", "Proof.«no desk is NA»"))
  )
  expect_identical(axioms_beyond_lean(cl$axioms), character())
  # Tier 2: tested, never shown as proven; in zutable, which sums as R
  # does (D29).
  expect_null(r$claims[[4L]]$axioms)
  out <- utils::capture.output(print(r))
  expect_match(out[[grep("^  no desk is NA", out)]], "proven by hand$")
  expect_match(
    out[[grep("same total", out, fixed = TRUE)]],
    paste0(
      "tested in zutable; R's sum\\(\\) and mean\\(\\) not modelled: ",
      "no counterexample in 100 random tables$"
    )
  )
  # The module the hand proof imports names the query's claims.
  expect_identical(
    readLines(
      file.path(r$project, "Checks", "loss_by_desk.lean"),
      encoding = "UTF-8"
    )[[2L]],
    sprintf("import Checks.%s.Claims", lean_module("loss_by_desk"))
  )
  # Nothing written in the user's directory; the build output is in the
  # project.
  expect_identical(dir_fingerprint(dir), before)
  expect_true(file.exists(file.path(
    r$project,
    ".lake",
    "build",
    "lib",
    "lean",
    "Proofs",
    "loss_by_desk.olean"
  )))
})

test_that("after a change to the query the report says broken, and Proofs/ is left byte-identical (Lean)", {
  local_check_env()
  dir <- local_proofs()
  before <- dir_fingerprint(dir)
  loss_by_desk <- risk_query()
  claim(loss_by_desk, "no desk is NA", all(!is.na(desk)))
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  expect_identical(unname(r$status), "proven")
  expect_identical(r$claims[[1L]]$hand$status, "proven")
  # A second condition in the `where`: the claim still holds, but the
  # proof, written for the query as it was, no longer goes through.
  loss_by_desk <- function(positions) {
    positions[
      where = desk != "XVA" & desk != "FX",
      select = .(
        loss = sum(ifelse(pnl_stress - pnl_base > 0, pnl_stress - pnl_base, 0))
      ),
      by = desk
    ]
  }
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "broken")
  expect_identical(cl$hand$reason, "build")
  expect_identical(cl$tier2, "tested")
  expect_false(r$proofs$built)
  out <- utils::capture.output(print(r))
  at <- grep("^  no desk is NA", out)
  expect_match(out[[at]], "broken$")
  expect_identical(
    out[[at + 1L]],
    "    hand proof: Proofs/loss_by_desk.lean does not build:"
  )
  expect_match(out[[at + 2L]], "^      error: ")
  expect_identical(dir_fingerprint(dir), before)
  # The query as it was: proven again, with Proofs/ untouched in between.
  loss_by_desk <- risk_query()
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  expect_identical(r$claims[[1L]]$hand$status, "proven")
  expect_identical(dir_fingerprint(dir), before)
})

test_that("a hand proof of the statement before it changed is broken; one that still checks is proven (Lean)", {
  local_check_env()
  # The statement written out, as it is before any assumption.
  dir <- local_proofs(list(
    loss_by_desk = proof_file(
      "loss_by_desk",
      c(
        "theorem Proof.«XVA is left out» : ∀ (t1 : ZuProof.Table Row1),",
        "    ∀ r ∈ query t1,",
        "      ZuProof.Zt.ne r.desk (some \"XVA\" : Option String) = some true := by",
        "  zuproof_auto [query]"
      )
    )
  ))
  before <- dir_fingerprint(dir)
  loss_by_desk <- risk_query()
  claim(loss_by_desk, "XVA is left out", all(desk != "XVA"))
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  expect_identical(r$claims[[1L]]$hand$status, "proven")
  # The loss computed otherwise: the statement is the same, and the proof
  # still proves it.
  loss_by_desk <- function(positions) {
    positions[
      where = desk != "XVA",
      select = .(loss = sum(pnl_stress - pnl_base)),
      by = desk
    ]
  }
  claim(loss_by_desk, "XVA is left out", all(desk != "XVA"))
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  expect_identical(r$claims[[1L]]$status, "proven")
  expect_identical(r$claims[[1L]]$hand$status, "proven")
  # An assumption makes it a hypothesis of the statement: the file still
  # builds, but its theorem no longer has the claim's statement as its type.
  assume(loss_by_desk, all(!is.na(pnl_base)))
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "broken")
  expect_identical(cl$hand$reason, "type")
  expect_true(r$proofs$built)
  expect_identical(cl$tier2, "tested")
  expect_identical(dir_fingerprint(dir), before)
})

test_that("a hand proof on the exact reading lists float64_exact, and a sorry lists sorryAx (Lean)", {
  local_check_env()
  odd <- "été \"quoted\" -/"
  dir <- local_proofs(list(
    loss_by_desk = proof_file(
      "loss_by_desk",
      c(
        paste(
          "theorem Proof.«loss is never negative» :",
          "Claim.«loss is never negative».exact := by"
        ),
        "  unfold Claim.«loss is never negative».exact",
        "  zuproof_auto [Exact.query]",
        "",
        sprintf(
          "theorem Proof.«%s» : Claim.«%s» := by",
          odd,
          odd
        ),
        "  sorry"
      )
    )
  ))
  loss_by_desk <- risk_query()
  claim(loss_by_desk, "loss is never negative", all(is.na(loss) | loss >= 0))
  claim(loss_by_desk, odd, all(!is.na(desk)))
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  expect_identical(unname(r$status), c("proven", "proven"))
  exact <- r$claims[[1L]]
  expect_identical(exact$hand$status, "proven")
  expect_identical(exact$reading, "exact")
  expect_identical(
    sort(exact$axioms),
    sort(project_axioms(r, "HandExact1", "claim1_exact_holds"))
  )
  expect_identical(axioms_beyond_lean(exact$axioms), "ZuProof.float64_exact")
  sorry <- r$claims[[2L]]
  expect_identical(sorry$hand$status, "proven")
  expect_identical(
    sort(sorry$axioms),
    sort(project_axioms(r, "Hand2", "claim2_hand"))
  )
  expect_identical(axioms_beyond_lean(sorry$axioms), "sorryAx")
  out <- utils::capture.output(print(r))
  expect_identical(
    out[[grep(odd, out, fixed = TRUE) + 1L]],
    "    axioms: sorryAx"
  )
})

test_that("a query name at Lake's limit has hand proofs, one beyond it none, and 251 characters check (#39, Lean)", {
  local_check_env()
  query <- function(x) x[v > 0L, .(v)]
  at <- strrep("z", hand_name_max)
  beyond <- strrep("z", hand_name_max + 1L)
  long <- strrep("y", 251L)
  proof <- c("theorem Proof.pos : Claim.pos := by", "  sorry")
  dir <- local_proofs(stats::setNames(
    list(proof_file(at, proof), proof_file(beyond, proof)),
    c(at, beyond)
  ))
  run <- function(name, lean = NULL) {
    assign(name, query)
    eval(substitute(
      claim(N, "pos", all(v > 0L)),
      list(N = as.name(name))
    ))
    eval(substitute(
      check(N, zutable::schema(v = int32), seed = 1L, tests = 5L, lean = L),
      list(N = as.name(name), L = lean)
    ))
  }
  # At the limit: proven by hand, with sorry. Not on Windows, where a whole
  # path has at most 260 characters and Lake's build files of so long a
  # name pass it, so the proof is broken there, with Lean's output.
  r <- run(at, dir)
  if (.Platform$OS.type == "windows") {
    expect_true(r$claims[[1L]]$hand$status %in% c("proven", "broken"))
  } else {
    expect_identical(r$claims[[1L]]$hand$status, "proven")
    expect_identical(axioms_beyond_lean(r$claims[[1L]]$axioms), "sorryAx")
  }
  # One beyond: no hand proof is read, and the script proves the claim.
  r <- run(beyond, dir)
  expect_identical(unname(r$status), "proven")
  expect_null(r$claims[[1L]]$hand)
  expect_null(r$proofs)
  expect_false(file.exists(file.path(
    r$project,
    "Checks",
    paste0(beyond, ".lean")
  )))
  # 251 characters, no lean directory: check() works, as for any name.
  r <- run(long)
  expect_identical(unname(r$status), "proven")
})

test_that("a broken hand proof of a claim that became false: the counterexample replays (Lean)", {
  local_check_env()
  dir <- local_proofs()
  # No `where`: an NA desk is a group of its own.
  loss_by_desk <- function(positions) {
    positions[,
      .(
        loss = sum(ifelse(pnl_stress - pnl_base > 0, pnl_stress - pnl_base, 0))
      ),
      by = desk
    ]
  }
  claim(loss_by_desk, "no desk is NA", all(!is.na(desk)))
  r <- check(loss_by_desk, risk_schema(), seed = 1L, lean = dir)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "false")
  expect_identical(cl$hand$status, "broken")
  expect_identical(cl$hand$reason, "build")
  expect_true(anyNA(cl$counterexample$desk))
  expect_true(cl$replay$violated)
  # Round trip, by hand: zutable's result on it has an NA desk.
  res <- loss_by_desk(zutable::as_zutable(
    cl$counterexample,
    schema = risk_schema()
  ))
  expect_true(anyNA(as.data.frame(res)$desk))
  out <- utils::capture.output(print(r))
  at <- grep("^  no desk is NA", out)
  # Tested in zutable, which sums as R does (D29).
  expect_match(
    out[[at]],
    "false, tested in zutable; R's sum\\(\\) and mean\\(\\) not modelled$"
  )
  expect_true(any(grepl(
    "^    hand proof: Proofs/loss_by_desk.lean does not build:$",
    out
  )))
})

test_that("a hand proof that mean() is the sum over the count no longer builds; the claim is tested in zutable (D29, #35, Lean)", {
  local_check_env()
  # The proof of #35, which proved it of the model's row-order mean.
  dir <- local_proofs(list(
    mean_q = proof_file(
      "mean_q",
      c(
        "theorem meanF_eq (zs : List (Option Float)) :",
        "    ZuProof.Zt.meanF zs =",
        "      ZuProof.Zt.divF (ZuProof.Zt.sumF zs)",
        "        (ZuProof.Zt.widen (ZuProof.Zt.countValues zs)) := by",
        paste(
          "  unfold ZuProof.Zt.meanF ZuProof.Zt.divF ZuProof.Zt.sumF",
          "ZuProof.Zt.widen ZuProof.Zt.countValues"
        ),
        "  cases h : zs.filterMap id with",
        "  | nil => simp",
        "  | cons y ys => simp",
        "",
        "theorem Proof.«same rows as mean_q2» : Claim.«same rows as mean_q2» := by",
        "  intro t1",
        paste(
          "  simp only [query, step2, Other1.query, Other1.step2,",
          "ZuProof.aggregateAll, List.map, meanF_eq]"
        )
      )
    )
  ))
  s <- zutable::schema(z = float64)
  mean_q <- function(x) x[, .(m = mean(z))]
  mean_q2 <- function(x) x[, .(m = sum(z) / count(z))]
  same(mean_q, mean_q2)
  # The oracle: zutable, on #35's table.
  x <- zutable::as_zutable(
    data.frame(z = c(1 / 3, 0.5, 2 / 3, 0.5, 0.001, -1.5)),
    schema = s
  )
  expect_false(same_rows(mean_q(x), mean_q2(x)))
  r <- check(mean_q, s, seed = 7L, lean = dir)
  cl <- r$claims[[1L]]
  expect_identical(cl$hand$status, "broken")
  expect_identical(cl$hand$reason, "build")
  expect_null(cl$axioms)
  # Tier 2 ran in R, on what zutable computes.
  expect_identical(
    cl$note,
    "tested in zutable; R's sum() and mean() not modelled"
  )
  out <- utils::capture.output(print(r))
  expect_false(any(grepl("proven", out, fixed = TRUE)))
  differ <- function(z) {
    t <- zutable::as_zutable(data.frame(z = z), schema = s)
    !same_rows(mean_q(t), mean_q2(t))
  }
  # The random tables draw from a pool whose sums are exact. mean()'s
  # second pass runs in a long double where R has one, and there agrees
  # with the sum over the count on every such table: the claim stays
  # broken. Without one (arm64 macOS) it moves mean(c(2, 0, 0)) by a unit,
  # and tier 2 finds the claim false (D29).
  if (differ(c(2, 0, 0))) {
    expect_identical(cl$status, "false")
    expect_identical(cl$tier2, "false")
    expect_true(differ(cl$counterexample$z))
    expect_true(cl$replay$violated)
  } else {
    expect_identical(cl$status, "broken")
    expect_identical(cl$tier2, "tested")
    expect_true(any(grepl(
      "^    tested in zutable; R's sum\\(\\) and mean\\(\\) not modelled: no counterexample",
      out
    )))
  }
})
