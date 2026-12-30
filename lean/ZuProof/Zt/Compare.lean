import ZuProof.Types

/-!
# Comparison, logic and missing values

Comparisons take two values of one type (`bool`, `int32`, `string`,
`date`) and give `NA` when either is missing (D46). Strings compare by
bytes (`zutable` D45): Lean orders `String` by code points, which is the
order of their UTF-8 bytes. `FALSE` is below `TRUE`. Logic is three-valued,
as in R and SQL.
-/

namespace ZuProof.Zt

/-- `==`. -/
def eq [DecidableEq τ] (x y : Option τ) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a = b))

/-- `!=`. -/
def ne [DecidableEq τ] (x y : Option τ) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a ≠ b))

/-- `<`. -/
def lt [LT τ] [∀ a b : τ, Decidable (a < b)] (x y : Option τ) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a < b))

/-- `<=`. -/
def le [LE τ] [∀ a b : τ, Decidable (a ≤ b)] (x y : Option τ) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a ≤ b))

/-- `>`. -/
def gt [LT τ] [∀ a b : τ, Decidable (a < b)] (x y : Option τ) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a > b))

/-- `>=`. -/
def ge [LE τ] [∀ a b : τ, Decidable (a ≤ b)] (x y : Option τ) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a ≥ b))

/-- `&`, three-valued: `FALSE` wins over `NA`. -/
def and : Option Bool → Option Bool → Option Bool
  | some false, _ => some false
  | _, some false => some false
  | some true, some true => some true
  | _, _ => none

/-- `|`, three-valued: `TRUE` wins over `NA`. -/
def or : Option Bool → Option Bool → Option Bool
  | some true, _ => some true
  | _, some true => some true
  | some false, some false => some false
  | _, _ => none

/-- `!`. -/
def not (x : Option Bool) : Option Bool := do
  let a ← x
  pure (!a)

/-- `between(x, lo, hi)`: `x >= lo & x <= hi`, three-valued, as SQL's
`BETWEEN`; so a missing bound gives `FALSE` when the other comparison is
`FALSE`. -/
def between [LE τ] [∀ a b : τ, Decidable (a ≤ b)] (x lo hi : Option τ) : Option Bool :=
  and (ge x lo) (le x hi)

/-- `is.na(x)`: never missing. -/
def isNa (x : Option τ) : Option Bool :=
  some x.isNone

/-- `coalesce(x, ...)`: the first value that is not missing. -/
def coalesce (xs : List (Option τ)) : Option τ :=
  xs.findSome? id

/-- `ifelse(test, yes, no)`: a missing `test` gives `NA`, as in R. -/
def ifelse (c : Option Bool) (yes no : Option τ) : Option τ :=
  match c with
  | some true => yes
  | some false => no
  | none => none

/-- `x %in% set`, for a set of constants without `NA`; a missing `x`
gives `NA`. -/
def isIn [DecidableEq τ] (x : Option τ) (set : List τ) : Option Bool := do
  let a ← x
  pure (decide (a ∈ set))

/-- `case(c₁ ~ v₁, ..., .default = d)`: the value of the first condition
that is `TRUE`; a missing condition is skipped, as in SQL. -/
def case (arms : List (Option Bool × Option τ)) (default : Option τ) : Option τ :=
  match arms.find? (fun a => a.1 == some true) with
  | some a => a.2
  | none => default

end ZuProof.Zt
