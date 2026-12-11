import Lean.Meta.Basic

/-!
# Hand proofs (design §5.5, tier 3; D27)

`check()` declares the statement of each claim about a query `q` as
`q.Claim.«<description>»`, and, where the claim has an exact reading,
`q.Claim.«<description>».exact`. A hand proof is a theorem
`q.Proof.«<description>»` in `Proofs/q.lean`, under the directory of Lean
modules `check(lean = )` reads. `probe` says which statement such a
theorem has, so that `check()` builds the module in which Lean's kernel
checks it against the statement as generated now, and prints its axioms.
The probe only chooses that module: it proves nothing.
-/

namespace ZuProof.Hand
open Lean Meta

/-- What the theorem `thm` is to the statements `stmt` and, when given,
`exact`: `none` when there is no such declaration, `float` when its type is
`stmt`, `exact` when it is `exact`, `other` when it is neither (the
statement changed since the proof was written, or it never was the
claim's). -/
def classify (thm stmt : Name) (exact : Option Name) : MetaM String := do
  match (← getEnv).find? thm with
  | none => return "none"
  | some info =>
    let same (s : Name) : MetaM Bool := do
      if !(← getEnv).contains s then
        return false
      try isDefEq info.type (mkConst s) catch _ => return false
    if ← same stmt then
      return "float"
    if let some e := exact then
      if ← same e then
        return "exact"
    return "other"

/-- Prints `#zuproof hand <i> <how>` for claim `i` of the query whose
namespace is `query`, its description `desc`, and whose exact reading has
a statement when `hasExact`: `how` is `classify`'s answer for
`query.Proof.«desc»`. -/
def probe (i : Nat) (query desc : String) (hasExact : Bool) : MetaM Unit := do
  let ns := Name.mkSimple query
  let stmt := (ns.str "Claim").str desc
  let how ← classify ((ns.str "Proof").str desc) stmt
    (if hasExact then some (stmt.str "exact") else none)
  IO.println s!"#zuproof hand {i} {how}"

end ZuProof.Hand
