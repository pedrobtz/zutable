# Fixture proofs for test-axioms.R.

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
