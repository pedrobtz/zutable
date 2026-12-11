# The axioms a proof rests on (design §5.7, D16), as Lean's kernel collects
# them for a proven claim's theorem (zuproof_kernel, kernel_read(), D35):
# the list comes from Lean, never from zuproof's own bookkeeping.

# Lean's own axioms, which classical proofs use and the report leaves out.
axioms_lean_own <- c("propext", "Classical.choice", "Quot.sound")

# What an axiom zuproof declares means, printed beside it.
axioms_gloss <- c(
  ZuProof.float64_exact = paste(
    "float64 read as exact rationals: no rounding, NaN or",
    "infinities"
  )
)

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
