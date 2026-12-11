import ZuProof

/-!
# The hand-proof probe (design §5.5, D27)

`ZuProof.Hand.probe` tells `check()` which statement the theorem
`<query>.Proof.«<description>»` has: the claim's (`float`), its exact
reading's (`exact`), another (`other`), or that there is none (`none`).
Each case is checked here on a fixture query, `TQ`, whose statements stand
in for the ones `check()` generates. This file passes when it builds.
-/

namespace TQ

/-- A claim's statement, as `check()` declares it. -/
abbrev Claim.«n plus zero» : Prop := ∀ n : Nat, n + 0 = n

/-- The same claim's statement on the exact reading. -/
abbrev Claim.«n plus zero».exact : Prop := ∀ n : Int, n + 0 = n

/-- A second claim, with no exact reading. -/
abbrev Claim.«zero plus n» : Prop := ∀ n : Nat, 0 + n = n

/-- A third. -/
abbrev Claim.«no proof» : Prop := True

/-- A fourth, whose proof states what the claim said before it changed. -/
abbrev Claim.changed : Prop := ∀ n : Nat, n * 1 = n ∧ 1 * n = n

/-- A fifth, whose exact statement is proven, but which has none. -/
abbrev Claim.«int only» : Prop := ∀ n : Nat, n - 0 = n

theorem Proof.«n plus zero» : Claim.«n plus zero».exact := by
  intro n
  simp

/-- The statement written out rather than named: the same type. -/
theorem Proof.«zero plus n» : ∀ n : Nat, 0 + n = n := by
  intro n
  simp

theorem Proof.changed : ∀ n : Nat, n * 1 = n := by
  intro n
  simp

theorem Proof.«int only» : ∀ n : Int, n - 0 = n := by
  intro n
  simp

end TQ

/-- info: #zuproof hand 1 exact -/
#guard_msgs in
#eval ZuProof.Hand.probe 1 "TQ" "n plus zero" true

-- Asked without the exact statement, the same theorem proves neither.
/-- info: #zuproof hand 1 other -/
#guard_msgs in
#eval ZuProof.Hand.probe 1 "TQ" "n plus zero" false

/-- info: #zuproof hand 2 float -/
#guard_msgs in
#eval ZuProof.Hand.probe 2 "TQ" "zero plus n" false

/-- info: #zuproof hand 3 none -/
#guard_msgs in
#eval ZuProof.Hand.probe 3 "TQ" "no proof" false

/-- info: #zuproof hand 4 other -/
#guard_msgs in
#eval ZuProof.Hand.probe 4 "TQ" "changed" false

-- An exact statement that is not declared is not looked for.
/-- info: #zuproof hand 5 other -/
#guard_msgs in
#eval ZuProof.Hand.probe 5 "TQ" "int only" true

-- No query of that name.
/-- info: #zuproof hand 6 none -/
#guard_msgs in
#eval ZuProof.Hand.probe 6 "NoSuchQuery" "n plus zero" true
