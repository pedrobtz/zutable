# What Lean's kernel says about a proof (design §5.7, D34 to D37):
# check() reads zuproof_kernel's answer alone, in its own grammar, names in
# hex both ways (kernel_read(), kernel_name(), kernel_key()), and accepts a
# proof only on the axioms kernel_allowed() lists (zuproof#59).

test_that("names travel as the hex of their UTF-8 bytes, per component", {
  expect_identical(
    kernel_hex(c("a", "é", "«x, y»")),
    c("61", "c3a9", "c2ab782c2079c2bb")
  )
  expect_identical(
    kernel_name(c("q", "Claim", "v positive")),
    "71.436c61696d.7620706f736974697665"
  )
  # The keys zuproof_kernel writes, as lean/Test/Kernel.lean checks them.
  expect_identical(kernel_key(c("a", "b")), "s61.s62")
  expect_identical(kernel_key("a.b"), "s612e62")
  expect_identical(kernel_key("é"), "sc3a9")
  # Back from hex: only whole bytes of UTF-8, and no NUL.
  expect_identical(
    kernel_unhex(c("c3a9", "616", "6G", "", "c3", "6100", "c2ab782c2079c2bb")),
    c("é", NA, NA, NA, NA, NA, "«x, y»")
  )
})

test_that("the hex of a name does not depend on the session's locale or options", {
  names <- c("loss_by_desk", "été 1", "«weird»", "a]b, c")
  want <- kernel_hex(names)
  withr::with_locale(c(LC_CTYPE = "C", LC_COLLATE = "C"), {
    withr::with_options(list(OutDec = ",", scipen = -5, digits = 3), {
      expect_identical(kernel_hex(names), want)
      expect_identical(kernel_unhex(want), enc2utf8(names))
    })
  })
})

test_that("kernel_read() reads each request's answer, in order", {
  out <- kernel_says(list(
    h1 = list(status = "float", axioms = list("propext", c("q", "a, b]"))),
    h2 = list(status = "type", message = "(kernel) declaration type mismatch"),
    h3 = list(status = "none"),
    m1 = list(status = "ok")
  ))
  # Lines that are not answers are left out: Lake's own.
  got <- kernel_read(
    c("info: building", out[1:3], "✔ [1/1] Built x", out[-(1:3)]),
    c("h1", "h2", "h3", "m1"),
    c("hand", "hand", "hand", "module")
  )
  expect_identical(names(got), c("h1", "h2", "h3", "m1"))
  expect_identical(got$h1$status, "float")
  expect_identical(got$h1$axioms, c("propext", "q.a, b]"))
  expect_identical(
    got$h1$keys,
    c(kernel_key("propext"), kernel_key(c("q", "a, b]")))
  )
  expect_identical(got$h2$message, "(kernel) declaration type mismatch")
  expect_identical(got$h3$axioms, character())
  expect_identical(got$m1$status, "ok")
  # No request: `done` alone.
  expect_identical(
    kernel_read("#zuproof done", character(), character()),
    stats::setNames(list(), character())
  )
})

test_that("kernel_read() refuses an answer it cannot read, with a Lean error", {
  tags <- c("h1", "h2")
  kinds <- c("hand", "hand")
  good <- kernel_says(list(
    h1 = list(status = "float", axioms = list("propext")),
    h2 = list(status = "none")
  ))
  bad <- list(
    # An answer missing, twice, out of order, with a status its kind does
    # not have; no `done`; something after it.
    good[-3L],
    c(good[1:2], "#zuproof end h1 none", good[3:4]),
    c(good[3L], good[1:2], good[4L]),
    sub("end h2 none", "end h2 maybe", good, fixed = TRUE),
    sub("end h2 none", "end h2 ok", good, fixed = TRUE),
    good[-4L],
    c(good, "#zuproof end h2 none"),
    # A name or message that is not hex, or not a key; a malformed line.
    sub(kernel_hex("propext"), "propext", good, fixed = TRUE),
    sub(kernel_key("propext"), "propext", good, fixed = TRUE),
    c(good[1L], "#zuproof message h1 zz", good[-1L]),
    c(good[1L], "#zuproof message h1 61", "#zuproof message h1 62", good[-1L]),
    c("#zuproof", good),
    c(good[1L], "#zuproof axiom h1 s61", good[-1L]),
    c(good[1L], "#zuproof note h1 61", good[-1L])
  )
  for (k in seq_along(bad)) {
    cnd <- expect_error(
      kernel_read(bad[[k]], tags, kinds),
      class = "zutable_proof_lean_error",
      label = k
    )
    expect_identical(cnd$output, bad[[k]], label = k)
  }
})

test_that("a proof may rest on Lean's own axioms, float64_exact and the query's own (#59)", {
  key <- function(...) kernel_key(c(...))
  tr <- list(
    query = "peaks",
    rnodes = list(
      list(level = 1L, name = "r1"),
      list(level = 2L, name = "R.ident", fn = "ident"),
      list(level = 3L, name = NA_character_, fn = "abs")
    )
  )
  allowed <- kernel_allowed(tr)
  expect_setequal(
    allowed,
    c(
      key("propext"),
      key("Classical", "choice"),
      key("Quot", "sound"),
      key("ZuProof", "float64_exact"),
      key("peaks", "r1"),
      key("peaks", "Exact", "r1"),
      key("peaks", "R", "ident_eq")
    )
  )
  a <- list(
    axioms = c(
      "propext",
      "sorryAx",
      "peaks.R.ident_eq",
      "Shaky.trust",
      "other.r1"
    ),
    keys = c(
      key("propext"),
      key("sorryAx"),
      key("peaks", "R", "ident_eq"),
      key("Shaky", "trust"),
      key("other", "r1")
    )
  )
  expect_identical(
    kernel_unaccepted(a, allowed),
    c("sorryAx", "Shaky.trust", "other.r1")
  )
  # A name is its components: a query named "peaks.R" has no axiom of
  # peaks's, and a component holding a dot is not two.
  expect_false(key("peaks.R", "ident_eq") %in% allowed)
  expect_false(key("Quot.sound") %in% allowed)
})

test_that("the requests file names the modules to import first, one word a line", {
  expect_identical(
    kernel_requests(
      list(c("Checks", "Q1", "Claims"), c("Proofs", "q")),
      c("module", "m1", "61")
    ),
    c(
      "import",
      kernel_name(c("Checks", "Q1", "Claims")),
      "import",
      kernel_name(c("Proofs", "q")),
      "module",
      "m1",
      "61"
    )
  )
})
