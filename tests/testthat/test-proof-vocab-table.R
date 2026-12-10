# The vocabulary name table of R/vocabulary.R (design §5.3) against its two
# oracles: zutable's ?vocabulary page, generated from zt_vocab, for which
# entries and signatures are in scope; and the vocab goldens, whose Lean
# names the Lean compiler resolved when it wrote them.

test_that("every zt_vocab entry and signature on the four types is mapped", {
  sigs <- vocab_signatures()
  in_scope <- sigs[vocab_in_scope(sigs$args), , drop = FALSE]
  # A zutable release that adds an entry or signature in scope fails here
  # until the model has it.
  expect_setequal(vocab_key(vocab_lean_table), unique(vocab_key(in_scope)))
  expect_setequal(unique(vocab_lean_table$entry), unique(sigs$entry))
  expect_false(anyDuplicated(vocab_key(vocab_lean_table)) > 0L)
})

test_that("each mapped name is the definition a golden plan exercises", {
  entries <- golden_entries()
  table <- paste(vocab_key(vocab_lean_table), vocab_lean_table$lean)
  goldens <- paste(vocab_key(entries), entries$lean)
  # Every row of the table has a golden case, through the Lean name the
  # Lean compiler resolved, and no golden names a definition the table
  # does not.
  expect_setequal(unique(goldens), table)
  expect_true(all(startsWith(vocab_lean_table$lean, "ZuProof.Zt.")))
})

test_that("the vocabulary page parses into its 52 entries and their signatures", {
  sigs <- vocab_signatures()
  expect_length(unique(sigs$entry), 52L)
  expect_identical(
    sigs[sigs$entry == "+", "args"],
    c(
      "int32, int32",
      "float64, float64",
      "int32, float64",
      "float64, int32",
      "date, int32",
      "int32, date"
    )
  )
  expect_identical(sigs[sigs$entry == "count", "args"][1:2], c("", "bool"))
  expect_identical(sigs[sigs$entry == "coalesce", "args"], "T, ...")
  expect_identical(
    sigs[sigs$entry %in% c("%in%", "case", "cast"), "args"],
    c("*", "*", "*")
  )
})

test_that("vocab_in_scope() takes operands among bool, int32, string and date", {
  expect_identical(
    vocab_in_scope(c(
      "int32, int32",
      "int32, float64",
      "T, T",
      "T, ...",
      "",
      "*",
      "timestamp",
      "string, date",
      "enum"
    )),
    c(TRUE, FALSE, TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, FALSE)
  )
})

test_that("vocab_lean_name() finds the definition for argument types", {
  expect_identical(vocab_lean_name("+", c("int32", "int32")), "ZuProof.Zt.add")
  expect_identical(
    vocab_lean_name("+", c("date", "int32")),
    "ZuProof.Zt.dateAdd"
  )
  expect_identical(vocab_lean_name("-", "int32"), "ZuProof.Zt.neg")
  expect_identical(
    vocab_lean_name("==", c("string", "string")),
    "ZuProof.Zt.eq"
  )
  expect_identical(
    vocab_lean_name("coalesce", rep("date", 3L)),
    "ZuProof.Zt.coalesce"
  )
  expect_identical(vocab_lean_name("concat", "string"), "ZuProof.Zt.concat")
  expect_identical(vocab_lean_name("count"), "ZuProof.Zt.count")
  expect_identical(vocab_lean_name("count", "date"), "ZuProof.Zt.countValues")
  expect_identical(vocab_lean_name("cast", "int32"), "ZuProof.Zt.cast")
})

test_that("vocab_lean_name() is NA outside the model", {
  # A signature out of scope, a type variable bound to two types or to
  # float64, a wrong arity, an entry zutable does not have.
  expect_identical(vocab_lean_name("+", c("float64", "float64")), NA_character_)
  expect_identical(vocab_lean_name("==", c("int32", "string")), NA_character_)
  expect_identical(
    vocab_lean_name("==", c("float64", "float64")),
    NA_character_
  )
  expect_identical(vocab_lean_name("abs", c("int32", "int32")), NA_character_)
  expect_identical(vocab_lean_name("concat", character()), NA_character_)
  expect_identical(vocab_lean_name("sd", "int32"), NA_character_)
})
