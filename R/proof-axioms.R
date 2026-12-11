# The axioms a proof rests on (design §5.7, D16): what Lean's
# `#print axioms` prints for a proven claim's theorem, read as a set. The
# list comes from Lean, never from zuproof's own bookkeeping.

# Lean's own axioms, which classical proofs use and the report leaves out.
axioms_lean_own <- c("propext", "Classical.choice", "Quot.sound")

# What an axiom zuproof declares means, printed beside it.
axioms_gloss <- c(
  ZuProof.float64_exact = paste(
    "float64 read as exact rationals: no rounding, NaN or",
    "infinities"
  )
)

# The axioms `#print axioms` printed, in `output` (the lines Lean or Lake
# printed), for the theorem whose last name component is `theorem`: a
# character vector, in Lean's order, empty when it depends on none. Lake
# prints the message after `info: <file>:<line>:<col>: `, and Lean breaks
# a long list after each comma. The last message about `theorem` counts: a
# query's name, which is the theorem's namespace, may hold the message's
# own words, a library's axiom names do not. Output with no such message,
# or a list zuproof cannot read, is a `zuproof_lean_error`.
axioms_read <- function(output, theorem) {
  fail <- function(why) {
    zuproof_abort(
      "lean",
      paste(
        c(
          sprintf("Lean's #print axioms of `%s` %s:", theorem, why),
          utils::tail(output, 40L)
        ),
        collapse = "\n"
      ),
      output = output
    )
  }
  text <- enc2utf8(paste(gsub("\r", "", output, fixed = TRUE), collapse = "\n"))
  marks <- function(words) {
    paste0(c(".", "'"), theorem, words)
  }
  depends <- marks("' depends on axioms: [")
  at_dep <- axioms_last(text, depends)
  at_none <- axioms_last(text, marks("' does not depend on any axioms"))
  if (is.na(at_dep) && is.na(at_none)) {
    fail("is not in what it printed")
  }
  if (is.na(at_dep) || (!is.na(at_none) && at_none > at_dep)) {
    return(character())
  }
  cp <- utf8ToInt(substring(text, at_dep + nchar(depends[[1L]])))
  if (anyNA(cp)) {
    fail("is not valid text")
  }
  # The names, split at commas and ended by `]`, outside guillemets.
  items <- character()
  start <- 1L
  inside <- FALSE
  closed <- FALSE
  for (i in seq_along(cp)) {
    c <- cp[[i]]
    if (inside) {
      inside <- c != 0xbbL
    } else if (c == 0xabL) {
      inside <- TRUE
    } else if (c == 0x2cL || c == 0x5dL) {
      items <- c(items, trimws(intToUtf8(cp[seq_len(i - start) + start - 1L])))
      start <- i + 1L
      if (c == 0x5dL) {
        closed <- TRUE
        break
      }
    }
  }
  if (!closed) {
    fail("has a list with no end")
  }
  if (!all(nzchar(items))) {
    fail("has a list with an empty name")
  }
  items
}

# The start of the last occurrence of any of `patterns` in `text`, NA when
# none occurs.
axioms_last <- function(text, patterns) {
  at <- unlist(lapply(patterns, function(p) {
    m <- gregexpr(p, text, fixed = TRUE)[[1L]]
    m[m > 0L]
  }))
  if (length(at)) max(at) else NA_integer_
}

# The axioms beyond Lean's own, in order: what the report lists.
axioms_beyond_lean <- function(axioms) {
  axioms[!axioms %in% axioms_lean_own]
}

# The report's text for the axioms beyond Lean's own: each name, with its
# meaning when zuproof declares it, `glosses` (named by axiom) adding the
# meanings of a query's own axioms, its r() nodes'.
axioms_describe <- function(axioms, glosses = character()) {
  if (!length(axioms)) {
    return("none beyond Lean's own")
  }
  gloss <- unname(c(axioms_gloss, glosses)[axioms])
  paste(
    ifelse(is.na(gloss), axioms, sprintf("%s (%s)", axioms, gloss)),
    collapse = ", "
  )
}
