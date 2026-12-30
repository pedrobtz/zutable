# How R values and names are spelled in the Lean source the translator
# writes (design §5.2). Each writer works per element, from the value's
# bits or code points, never through format() or print(), so the source is
# the same in every locale and under any options(OutDec, scipen, digits).

# The Lean type of each zutable type the model has (design §5.1).
lean_types <- c(
  int32 = "Int",
  float64 = "Float",
  string = "String",
  bool = "Bool",
  date = "ZuProof.Date"
)

# The Lean types of zutable types on a reading of float64 (design D16):
# "float", as Float, or "exact", as Rat.
lean_tys <- function(types, reading = "float") {
  out <- unname(lean_types[types])
  if (identical(reading, "exact")) {
    out[types == "float64"] <- "Rat"
  }
  out
}

# The identifier-like tokens of Lean v4.36.0 with ZuProof imported, and so
# Plausible, which ZuProof.Sample imports (Stage 4), from its token table
# (helper-lean-run.R reads it again in the Lean tests): a column of one of
# these names is written in guillemets, as any name that is not a plain
# ASCII identifier is.
lean_tokens <- c(
  "Prop",
  "Sort",
  "StateRefT",
  "Type",
  "abbrev",
  "add_decl_doc",
  "assert_not_exists",
  "assert_not_imported",
  "at",
  "attribute",
  "axiom",
  "bif",
  "binder_predicate",
  "break",
  "builtin_cbv_simproc",
  "builtin_cbv_simproc_decl",
  "builtin_dsimproc",
  "builtin_dsimproc_decl",
  "builtin_grind_propagator",
  "builtin_initialize",
  "builtin_simproc",
  "builtin_simproc_decl",
  "by",
  "by_elab",
  "calc",
  "catch",
  "cbv_eval",
  "cbv_simproc",
  "cbv_simproc_decl",
  "class",
  "coinductive",
  "coinductive_fixpoint",
  "continue",
  "dbg_trace",
  "declare_bitwise_int_theorems",
  "declare_bitwise_uint_theorems",
  "declare_command_config_elab",
  "declare_command_config_elab_legacy",
  "declare_config_elab",
  "declare_config_elab_legacy",
  "declare_core_config_elab",
  "declare_decidable_int_quantifiers",
  "declare_decidable_uint_quantifiers",
  "declare_int_theorems",
  "declare_simp_like_tactic",
  "declare_syntax_cat",
  "declare_term_config_elab",
  "declare_uint_theorems",
  "decreasing_by",
  "def",
  "def_eval_config_item",
  "deprecated_module",
  "deprecated_syntax",
  "deriving",
  "do",
  "docs_to_verso",
  "dsimproc",
  "dsimproc_decl",
  "elab",
  "elab_rules",
  "else",
  "end",
  "eval_prec",
  "eval_prio",
  "example",
  "exists",
  "export",
  "extends",
  "finally",
  "for",
  "forall",
  "from",
  "fun",
  "generalizing",
  "grind_annotated",
  "grind_pattern",
  "grind_propagator",
  "have",
  "haveI",
  "hiding",
  "idbg",
  "if",
  "import",
  "in",
  "include",
  "include_str",
  "inductive",
  "inductive_fixpoint",
  "inferInstanceAs",
  "infix",
  "infixl",
  "infixr",
  "init_grind_norm",
  "init_quot",
  "initialize",
  "instance",
  "leading_parser",
  "let",
  "letI",
  "let_delayed",
  "let_expr",
  "let_fun",
  "let_tmp",
  "local",
  "logNamedError",
  "logNamedErrorAt",
  "logNamedWarning",
  "logNamedWarningAt",
  "macro",
  "macro_rules",
  "match",
  "match_expr",
  "matches",
  "max_prec",
  "meta",
  "mod_cast",
  "monotonicity_by",
  "mut",
  "mutual",
  "namespace",
  "nat_lit",
  "no_index",
  "nofun",
  "nomatch",
  "noncomputable",
  "nonrec",
  "norm_cast_add_elim",
  "notation",
  "omit",
  "opaque",
  "open",
  "partial",
  "partial_fixpoint",
  "postfix",
  "prefix",
  "private",
  "protected",
  "public",
  "recall",
  "recommended_spelling",
  "register_builtin_option",
  "register_error_explanation",
  "register_option",
  "register_parser_alias",
  "register_simp_attr",
  "register_sym_dsimp",
  "register_sym_simp",
  "register_tactic_tag",
  "renaming",
  "repeat",
  "return",
  "run_cmd",
  "run_elab",
  "run_meta",
  "scoped",
  "seal",
  "section",
  "set_library_suggestions",
  "set_option",
  "show",
  "show_term",
  "show_term_elab",
  "simproc",
  "simproc_decl",
  "sorry",
  "structure",
  "suffices",
  "syntax",
  "tactic_alt",
  "tactic_extension",
  "tactic_name",
  "tactic_tag",
  "termination_by",
  "then",
  "theorem",
  "throwError",
  "throwErrorAt",
  "throwNamedError",
  "throwNamedErrorAt",
  "trailing_parser",
  "try",
  "unif_hint",
  "universe",
  "unless",
  "unlock_limits",
  "unsafe",
  "unseal",
  "until",
  "using",
  "variable",
  "where",
  "while",
  "with",
  "with_annotate_term",
  "with_weak_namespace",
  "without_expected_type"
)

# The root namespaces of Lean v4.36.0 with ZuProof imported, and so
# Plausible and Lean's own: every first part of a declaration's full name
# that has more after it, other than what Lean generates for a definition
# (`_simp_1`, `match_1`, `eq_1`, `proof_1`, `eq_def`, `congr_simp` and
# names from `_`), which no query's declaration takes. A query's namespace
# takes its name; one of these would add the query's declarations to
# Lean's (`StateT.run` is declared already) or change what its names
# resolve to (`Task`), so such a name is refused (zuproof#41). A Lean test
# (test-translate-lean.R) reads the list again.
lean_roots <- c(
  "Acc",
  "Add",
  "Alternative",
  "And",
  "AndOp",
  "AndThen",
  "Append",
  "Applicative",
  "Array",
  "BEq",
  "BaseIO",
  "Bind",
  "BitVec",
  "Bool",
  "Break",
  "BreakT",
  "ByteArray",
  "ByteSlice",
  "Char",
  "Classical",
  "Coe",
  "CoeDep",
  "CoeFun",
  "CoeHTC",
  "CoeHTCT",
  "CoeHead",
  "CoeOTC",
  "CoeOut",
  "CoeSort",
  "CoeT",
  "CoeTC",
  "CoeTail",
  "Complement",
  "Continue",
  "ContinueT",
  "Decidable",
  "DecidableLE",
  "DecidableLT",
  "DerivingHelpers",
  "Div",
  "DoResultBC",
  "DoResultPR",
  "DoResultPRBC",
  "DoResultSBC",
  "Dvd",
  "Dyadic",
  "Dynamic",
  "EIO",
  "EST",
  "EStateM",
  "EarlyReturn",
  "EarlyReturnT",
  "Empty",
  "EmptyCollection",
  "Eq",
  "EquivBEq",
  "Equivalence",
  "Erased",
  "Except",
  "ExceptCpsT",
  "ExceptT",
  "Exists",
  "False",
  "Fin",
  "Float",
  "Float32",
  "FloatArray",
  "ForIn",
  "ForIn'",
  "ForInStep",
  "ForM",
  "Function",
  "Functor",
  "GE",
  "GT",
  "GetElem",
  "GetElem?",
  "HAdd",
  "HAnd",
  "HAndThen",
  "HAppend",
  "HDiv",
  "HEq",
  "HMod",
  "HMul",
  "HOr",
  "HOrElse",
  "HPow",
  "HSMul",
  "HShiftLeft",
  "HShiftRight",
  "HSub",
  "HXor",
  "HasEquiv",
  "HasSSubset",
  "HasSubset",
  "Hashable",
  "HomogeneousPow",
  "IO",
  "ISize",
  "Id",
  "Iff",
  "Inhabited",
  "Insert",
  "Int",
  "Int16",
  "Int32",
  "Int64",
  "Int8",
  "IntCast",
  "Inter",
  "Inv",
  "InvImage",
  "LE",
  "LT",
  "LawfulApplicative",
  "LawfulBEq",
  "LawfulFunctor",
  "LawfulGetElem",
  "LawfulHashable",
  "LawfulMonad",
  "LawfulMonadAttach",
  "LawfulMonadLift",
  "LawfulMonadLiftT",
  "LawfulSingleton",
  "Lean",
  "List",
  "ListSlice",
  "MProd",
  "Max",
  "Membership",
  "Min",
  "Mod",
  "Monad",
  "MonadAttach",
  "MonadControl",
  "MonadControlT",
  "MonadEval",
  "MonadEvalT",
  "MonadExcept",
  "MonadExceptOf",
  "MonadFinally",
  "MonadFunctor",
  "MonadFunctorT",
  "MonadLift",
  "MonadLiftT",
  "MonadReader",
  "MonadReaderOf",
  "MonadShareCommon",
  "MonadState",
  "MonadStateOf",
  "MonadWithReader",
  "MonadWithReaderOf",
  "Mul",
  "Nat",
  "NatCast",
  "NatPow",
  "Ne",
  "NeZero",
  "Neg",
  "NonScalar",
  "Nonempty",
  "NonemptyType",
  "Not",
  "OfNat",
  "OfScientific",
  "One",
  "Option",
  "OptionT",
  "Or",
  "OrElse",
  "OrOp",
  "Ord",
  "Ordering",
  "PEmpty",
  "PLift",
  "PNonScalar",
  "PProd",
  "PSigma",
  "PSum",
  "PULift",
  "PUnit",
  "Parser",
  "PartialEquivBEq",
  "Pi",
  "Plausible",
  "Pow",
  "Prod",
  "Pure",
  "Quot",
  "Quotient",
  "RandomGen",
  "Rat",
  "ReaderT",
  "ReflBEq",
  "Relation",
  "Repr",
  "ReprAtom",
  "ReprTuple",
  "Runtime",
  "SDiff",
  "SMul",
  "ST",
  "STWorld",
  "Sep",
  "Seq",
  "SeqLeft",
  "SeqRight",
  "Setoid",
  "ShareCommon",
  "ShareCommonM",
  "ShareCommonT",
  "ShiftLeft",
  "ShiftRight",
  "Sigma",
  "Singleton",
  "SizeOf",
  "Squash",
  "StateCpsT",
  "StateRefT'",
  "StateT",
  "Std",
  "StdGen",
  "Stream",
  "String",
  "Sub",
  "Subarray",
  "SubarrayIterator",
  "Subrelation",
  "Subsingleton",
  "Substring",
  "Subtype",
  "Sum",
  "System",
  "Task",
  "Thunk",
  "ToBool",
  "ToStream",
  "ToString",
  "Trans",
  "True",
  "TypeName",
  "UInt16",
  "UInt32",
  "UInt64",
  "UInt8",
  "ULift",
  "USize",
  "Union",
  "Unit",
  "Vector",
  "Void",
  "WeaklyLawfulMonadAttach",
  "WellFounded",
  "WellFoundedRelation",
  "XorOp",
  "Zero",
  "ZuProof",
  "_private",
  "default",
  "imp",
  "instBEqOption",
  "instDecidableEqDyadic",
  "instDecidableEqFloat",
  "instDecidableEqFloat32",
  "instDecidableEqPLift",
  "instDecidableEqRat",
  "instDecidableEqSum",
  "instDecidableEqULift",
  "instDecidableEqVector",
  "instHashableRat",
  "instInhabitedBool",
  "instInhabitedForInStep",
  "instInhabitedNonScalar",
  "instInhabitedOrdering",
  "instInhabitedPNonScalar",
  "instInhabitedTask",
  "instInhabitedTrue",
  "instReprOrdering",
  "instReprSourceInfo",
  "repeatM"
)

# Refuses `name` as a query's name when its namespace would be one Lean
# already has (lean_roots), with a `zutable_proof_unsupported_error` of kind
# "name".
lean_check_query_name <- function(name, call = NULL) {
  if (name %in% lean_roots) {
    zt_proof_abort(
      "unsupported",
      sprintf(
        paste(
          "the query's name `%s` is a namespace of Lean's, where its Lean",
          "declarations would go: give the query another name"
        ),
        name
      ),
      kind = "name",
      name = name,
      .call = call
    )
  }
  invisible(name)
}

# Names Lean declares inside every structure it is given: a field may not
# take one (the constructor is named `mk`).
lean_structure_names <- c(
  "mk",
  "rec",
  "recOn",
  "casesOn",
  "noConfusion",
  "noConfusionType",
  "ctorIdx",
  "below",
  "brecOn",
  "binductionOn",
  "ibelow"
)

# The code points of a string, NULL when it is not valid text: bytes, text
# that is not UTF-8, or non-ASCII text in the native encoding of a locale
# that is neither UTF-8 nor latin1, where it has no meaning.
lean_code_points <- function(x) {
  enc <- Encoding(x)
  if (identical(enc, "bytes")) {
    return(NULL)
  }
  l10n <- l10n_info()
  if (
    identical(enc, "unknown") &&
      !isTRUE(l10n[["UTF-8"]]) &&
      !isTRUE(l10n[["Latin-1"]]) &&
      any(charToRaw(x) > as.raw(0x7f))
  ) {
    return(NULL)
  }
  # Text that is UTF-8 already, marked or native, is checked as it is:
  # enc2utf8() in R before 4.3.0 rewrites each invalid byte as "<ff>",
  # which is valid, so a check after it accepted "\xff\xfe" (zutable#148).
  if (
    (identical(enc, "UTF-8") ||
      (identical(enc, "unknown") && isTRUE(l10n[["UTF-8"]]))) &&
      !validUTF8(x)
  ) {
    return(NULL)
  }
  x <- enc2utf8(x)
  if (!validUTF8(x)) {
    return(NULL)
  }
  cp <- utf8ToInt(x)
  if (anyNA(cp) || any(cp >= 0xd800 & cp <= 0xdfff)) NULL else cp
}

# A Lean identifier for the name `x`: as it is when it is a plain ASCII
# identifier and no keyword, otherwise in guillemets. `what` names it in a
# refusal.
lean_ident <- function(x, what) {
  cp <- lean_code_points(x)
  if (
    is.null(cp) ||
      !length(cp) ||
      any(cp < 0x20 | (cp >= 0x7f & cp < 0xa0)) ||
      any(cp == 0xab | cp == 0xbb)
  ) {
    zt_proof_abort(
      "unsupported",
      sprintf(
        "%s %s cannot be a Lean name: it is empty, not valid text, or holds a control character or a guillemet",
        what,
        encodeString(x, quote = "`")
      ),
      name = x
    )
  }
  letter <- (cp >= 0x41 & cp <= 0x5a) | (cp >= 0x61 & cp <= 0x7a)
  plain <- letter[[1L]] &&
    all(letter | (cp >= 0x30 & cp <= 0x39) | cp == 0x5f)
  if (plain && !intToUtf8(cp) %in% lean_tokens) {
    intToUtf8(cp)
  } else {
    paste0("\u00ab", intToUtf8(cp), "\u00bb")
  }
}

# The Lean field names of a schema's columns, by position: each column's
# name, unless Lean reserves it in a structure, then with primes added
# until it is free.
lean_fields <- function(names) {
  out <- names
  for (i in seq_along(names)) {
    f <- names[[i]]
    while (f %in% lean_structure_names || f %in% out[-i]) {
      f <- paste0(f, "'")
    }
    out[[i]] <- f
  }
  vapply(out, lean_ident, "", what = "the column", USE.NAMES = FALSE)
}

# A Lean string literal: ASCII, with \" \\ \n \t \r, \xHH for other control
# characters, and \uHHHH for the rest of the Basic Multilingual Plane; a
# character past it, which Lean has no escape for, as itself (UTF-8).
lean_string <- function(x) {
  cp <- lean_code_points(x)
  if (is.null(cp)) {
    zt_proof_abort(
      "unsupported",
      "a string constant is not valid text (UTF-8, latin1 or the native encoding)",
      value = x
    )
  }
  parts <- vapply(
    cp,
    function(c) {
      if (c == 0x5c) {
        "\\\\"
      } else if (c == 0x22) {
        "\\\""
      } else if (c == 0x0a) {
        "\\n"
      } else if (c == 0x09) {
        "\\t"
      } else if (c == 0x0d) {
        "\\r"
      } else if (c < 0x20 || c == 0x7f) {
        sprintf("\\x%02x", c)
      } else if (c < 0x7f) {
        intToUtf8(c)
      } else if (c <= 0xffff) {
        sprintf("\\u%04x", c)
      } else {
        intToUtf8(c)
      }
    },
    ""
  )
  paste0("\"", paste(parts, collapse = ""), "\"")
}

# The bits of a double as 16 hexadecimal digits, most significant first.
lean_float_bits <- function(x) {
  b <- writeBin(as.double(x), raw(), size = 8L, endian = "big")
  paste(sprintf("%02x", as.integer(b)), collapse = "")
}

# A whole number as Lean writes it: decimal, negative in parentheses.
lean_whole <- function(x) {
  s <- zt_c_format(abs(x), "%.0f")
  if (x < 0) paste0("(-", s, ")") else s
}

# A finite double as an exact rational, from its bits (design D16): an
# odd integer times a power of two, `((m : Rat) / 2 ^ k)` or
# `((m : Rat) * 2 ^ k)`, or a whole number up to 2^53 as it is. NaN, the
# infinities and NA have no exact reading (D20): refused, kind "exact".
lean_rat <- function(x) {
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x)) {
    spelled <- if (!is.numeric(x) || length(x) != 1L) {
      "that is not one number"
    } else if (is.nan(x)) {
      "NaN"
    } else if (is.na(x)) {
      "NA"
    } else if (x > 0) {
      "Inf"
    } else {
      "-Inf"
    }
    zt_proof_abort(
      "unsupported",
      sprintf(
        paste(
          "the float64 constant %s has no exact reading: the rationals have",
          "no NaN or infinities (design D20)"
        ),
        spelled
      ),
      kind = "exact",
      value = x
    )
  }
  if (x == 0) {
    return("(0 : Rat)")
  }
  b <- as.integer(writeBin(as.double(x), raw(), size = 8L, endian = "big"))
  sign <- if (b[[1L]] >= 128L) "-" else ""
  ex <- (b[[1L]] %% 128L) * 16L + b[[2L]] %/% 16L
  frac <- (b[[2L]] %% 16L) * 2^48 + sum(b[3:8] * 2^c(40, 32, 24, 16, 8, 0))
  if (ex == 0L) {
    m <- frac
    e <- -1074L
  } else {
    m <- 2^52 + frac
    e <- ex - 1075L
  }
  while (m %% 2 == 0) {
    m <- m / 2
    e <- e + 1L
  }
  # Every number written through C's snprintf(), not sprintf(), whose
  # digits past about the 16th are wrong on Windows arm64 (zutable#137).
  if (e >= 0L && abs(x) <= 2^53) {
    return(sprintf("(%s%s : Rat)", sign, zt_c_format(abs(x), "%.0f")))
  }
  sprintf(
    "((%s%s : Rat) %s 2 ^ %d)",
    sign,
    zt_c_format(m, "%.0f"),
    if (e >= 0L) "*" else "/",
    abs(e)
  )
}

# One value, not NA, of zutable type `type`, as a Lean term of the model's
# type: `int32` as an integer, `float64` from its bits (exact, -0, NaN and
# the infinities included) or, on the exact reading, as a rational
# (lean_rat()), `date` as its days since 1970-01-01, within zutable's range.
lean_value <- function(x, type, reading = "float") {
  switch(
    type,
    int32 = {
      if (
        !is.numeric(x) || !is.finite(x) || x != trunc(x) || abs(x) > 2147483647
      ) {
        zt_proof_abort(
          "plan",
          "an int32 constant is not a whole number within +-2147483647",
          value = x
        )
      }
      lean_whole(x)
    },
    float64 = {
      if (!is.numeric(x)) {
        zt_proof_abort("plan", "a float64 constant is not a number", value = x)
      }
      if (identical(reading, "exact")) {
        return(lean_rat(x))
      }
      sprintf("(Float.ofBits 0x%s)", lean_float_bits(x))
    },
    string = {
      if (!is.character(x)) {
        zt_proof_abort("plan", "a string constant is not a string", value = x)
      }
      lean_string(x)
    },
    bool = {
      if (!is.logical(x)) {
        zt_proof_abort("plan", "a bool constant is not TRUE or FALSE", value = x)
      }
      if (x) "true" else "false"
    },
    date = {
      d <- unclass(x)
      if (!is.numeric(d) || !is.finite(d) || d != trunc(d)) {
        zt_proof_abort(
          "unsupported",
          "a date constant is not a whole number of days",
          value = x
        )
      }
      if (abs(d) > 2147483646) {
        # zutable's dates (its D66, design D38).
        zt_proof_abort(
          "plan",
          "a date constant is not within 2147483646 days of 1970-01-01",
          value = x
        )
      }
      paste0("(ZuProof.Date.mk ", lean_whole(d), ")")
    },
    zt_proof_abort(
      "unsupported",
      sprintf("a constant of type %s is not in the Lean model", type),
      type = type
    )
  )
}

# Whether element `x` is missing: NA, but not NaN, which float64 holds.
lean_is_na <- function(x, type) {
  if (identical(type, "float64")) is.na(x) && !is.nan(x) else is.na(x)
}

# One element as an `Option` of the model's type, ascribed, so that Lean
# never has to guess its type: `(some 1 : Option Int)`, `(none : Option Int)`.
lean_option <- function(x, type, reading = "float") {
  t <- lean_tys(type, reading)
  if (lean_is_na(x, type)) {
    sprintf("(none : Option %s)", t)
  } else {
    sprintf("(some %s : Option %s)", lean_value(x, type, reading), t)
  }
}

# One element as a `ZuProof.Cell` (a row's value, design §5.1).
lean_cell <- function(x, type) {
  v <- if (lean_is_na(x, type)) {
    "none"
  } else {
    paste0("(some ", lean_value(x, type), ")")
  }
  sprintf(".%s %s", type, v)
}

# Text for a Lean comment: nothing in it can close the comment.
lean_comment <- function(x) {
  gsub("-/", "- /", gsub("/-", "/ -", enc2utf8(x), fixed = TRUE), fixed = TRUE)
}
