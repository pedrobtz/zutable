# The vocabulary name table of R/vocabulary.R (design §5.3) against its two
# oracles: zutable's ?vocabulary page, generated from zt_vocab, for which
# entries and signatures are in scope; and the vocab goldens, whose Lean
# names the Lean compiler resolved when it wrote them.

test_that("every zt_vocab entry and signature on the five types is mapped", {
  sigs <- vocab_signatures()
  in_scope <- sigs[vocab_in_scope(sigs$args), , drop = FALSE]
  # A zutable release that adds an entry or signature in scope fails here
  # until the model has it.
  expect_setequal(vocab_key(vocab_lean_table), unique(vocab_key(in_scope)))
  expect_setequal(unique(vocab_lean_table$entry), unique(sigs$entry))
  # A signature with a type variable may have one row per set of types it
  # ranges over (`==` on float64 is not `==` on the others), and those
  # sets cover the five types once.
  key <- paste(vocab_key(vocab_lean_table), vocab_lean_table$t)
  expect_false(anyDuplicated(key) > 0L)
  for (k in unique(vocab_key(vocab_lean_table))) {
    ts <- unlist(strsplit(
      vocab_lean_table$t[vocab_key(vocab_lean_table) == k],
      ","
    ))
    expect_false(anyDuplicated(ts) > 0L, label = k)
    if (grepl("T|\\*", k)) {
      expect_setequal(ts, vocab_lean_types)
    }
  }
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

test_that("vocab_in_scope() takes operands among bool, int32, float64, string and date", {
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
      "enum",
      "float64"
    )),
    c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, FALSE, TRUE)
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
  # float64 (Stage 5a): its own definitions, generic over the reading; a
  # mixed signature takes the float64 one, its int32 operand widened.
  expect_identical(
    vocab_lean_name("+", c("float64", "float64")),
    "ZuProof.Zt.addF"
  )
  expect_identical(
    vocab_lean_name("+", c("int32", "float64")),
    "ZuProof.Zt.addF"
  )
  expect_identical(
    vocab_lean_name("==", c("float64", "float64")),
    "ZuProof.Zt.eqF"
  )
  expect_identical(
    vocab_lean_name("==", c("float64", "int32")),
    "ZuProof.Zt.eqF"
  )
  expect_identical(vocab_lean_name("%in%", "float64"), "ZuProof.Zt.isInF")
  expect_identical(vocab_lean_name("%in%", "int32"), "ZuProof.Zt.isIn")
  expect_identical(vocab_lean_name("first", "float64"), "ZuProof.Zt.first")
  expect_identical(
    vocab_lean_name("round", c("float64", "int32")),
    "ZuProof.Zt.roundDigitsF"
  )
  expect_true(vocab_lean_match("+", c("int32", "float64"))$widen)
  expect_false(vocab_lean_match("round", c("float64", "int32"))$widen)
  expect_false(vocab_lean_match("+", c("float64", "float64"))$widen)
})

test_that("vocab_lean_name() is NA outside the model", {
  # A signature out of scope, a type variable bound to two types, a wrong
  # arity, an entry zutable does not have.
  expect_identical(vocab_lean_name("+", c("timestamp", "int32")), NA_character_)
  expect_identical(vocab_lean_name("==", c("int32", "string")), NA_character_)
  expect_identical(
    vocab_lean_name("==", c("float64", "string")),
    NA_character_
  )
  expect_identical(vocab_lean_name("abs", c("int32", "int32")), NA_character_)
  expect_identical(vocab_lean_name("concat", character()), NA_character_)
  expect_identical(vocab_lean_name("sd", "int32"), NA_character_)
})
