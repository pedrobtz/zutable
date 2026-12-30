import ZuProof.Lemmas

/-!
# The automatic script (design §5.5, tier 1)

A fixed script tried on every claim: unfold the query's definitions and the
model, rewrite with the model's lemmas (`simp` with the `zuproof` set), then
`omega` for integer arithmetic, `grind` for what needs a model lemma's
hypothesis (a group is never empty), or `decide`. It either closes the goal
or fails; it never leaves a claim half-proven.

`zuproof_auto [q₁, q₂]` names the definitions of the queries the claim is
about, which a generated project writes next to the claim.
-/

/-- Tier 1 of design §5.5: the query and the model unfolded, `simp`,
`omega`, `grind`, `decide`. -/
syntax "zuproof_auto" (" [" Lean.Parser.Tactic.simpLemma,* "]")? : tactic

macro_rules
  | `(tactic| zuproof_auto) => `(tactic| zuproof_auto [])
  | `(tactic| zuproof_auto [$ts,*]) => `(tactic| first
    | decide
    | (intros; simp_all [zuproof, Function.comp_def, $ts,*]; done)
    | (intros; simp_all [zuproof, Function.comp_def, $ts,*]; omega)
    | (intros; simp_all [zuproof, Function.comp_def, $ts,*]; grind))
