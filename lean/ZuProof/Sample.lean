import Plausible
import ZuProof.Row
import ZuProof.Table
import ZuProof.RSource

/-!
# Random tables, for tier 2 (design §5.5)

When the automatic script cannot prove a claim, `zuproof` tests it with
Plausible on random input tables. The generators here draw each column's
values from a small pool, so a table of a few rows already has `NA`s,
duplicate keys, ties and groups that a `where` empties; a NOT NULL column
never gets `NA`. A translated input row gets its `Plausible.Arbitrary`
instance from these, one generator per column (`R/claims.R` writes it).

A `Sample` is a table as Plausible draws and shrinks it. It prints as R
source (`ZuProof.RSource`), so the counterexample Plausible reports is the
input table, ready for `zuproof`'s R side to read back and run through
`zutable` (the round trip of design §5.5).
-/

namespace ZuProof.Sample
open Plausible

/-- A cell of a column: `NA` one time in four when the column is
nullable, else a value of `g`. -/
def cell (nullable : Bool) (g : Gen α) : Gen (Option α) := do
  if nullable then
    let k ← Gen.elements [0, 1, 2, 3] (by decide)
    if k == 0 then return none
  return some (← g)

/-- `int32` values: zero, both signs and repeats, far from the range's
ends, so random tables tie and repeat keys rather than overflow. -/
def int32 (nullable : Bool) : Gen (Option Int) :=
  cell nullable (Gen.elements [-2, -1, 0, 1, 2, 3] (by decide))

/-- `float64` values: small ones, both zeros, `NaN`, both infinities and
values near the top of the range, so random tables reach what the exact
reading leaves out (design D20). -/
def float64 (nullable : Bool) : Gen (Option Float) :=
  cell nullable (Gen.elements
    [-1.5, 0.0, -0.0, 0.5, 1.0, 2.0, 0.0 / 0.0, 1.0 / 0.0, -1.0 / 0.0, 1e300, -1e300]
    (by decide))

/-- Short strings, the empty one included. -/
def string (nullable : Bool) : Gen (Option String) :=
  cell nullable (Gen.elements ["", "a", "b", "c"] (by decide))

def bool (nullable : Bool) : Gen (Option Bool) :=
  cell nullable (Gen.elements [true, false] (by decide))

/-- Days around the epoch, a month end and a leap year's February. -/
def date (nullable : Bool) : Gen (Option Date) :=
  cell nullable (Gen.elements [⟨-1⟩, ⟨0⟩, ⟨1⟩, ⟨31⟩, ⟨59⟩, ⟨790⟩] (by decide))

end ZuProof.Sample

namespace ZuProof
open Plausible

/-- An input table as Plausible draws it: a list of rows, which shrinks by
dropping rows. It prints as R source, the table `ZuProof.RSource` writes. -/
structure Sample (α : Type) where
  rows : List α

instance [Row α] : Repr (Sample α) where
  reprPrec s _ :=
    match RSource.rTable (RSource.encode s.rows) 0 with
    | .ok text => .text text
    | .error e => .text s!"ERROR {e}"

instance [Arbitrary α] : Arbitrary (Sample α) where
  arbitrary := Sample.mk <$> Gen.listOf Arbitrary.arbitrary

instance [Shrinkable α] : Shrinkable (Sample α) where
  shrink s := (Shrinkable.shrink s.rows).map Sample.mk

/-- Prints what Plausible found for claim `claim`, in the lines
`zuproof`'s R side reads (`R/check.R`):

- `#zuproof tested <claim>`: no counterexample;
- `#zuproof gaveup <claim> <n>`: too few tables met the claim's
  hypotheses (NOT NULL columns, `assume()`);
- `#zuproof false <claim> <shrinks>`, then each of the counterexample's
  variables after a line `#zuproof var` (an input `t1` as `t1 := <R
  source>`), then `#zuproof end`. -/
def Sample.report (claim : String) (result : IO (TestResult p)) : IO Unit := do
  match ← result with
  | .success _ => IO.println s!"#zuproof tested {claim}"
  | .gaveUp n => IO.println s!"#zuproof gaveup {claim} {n}"
  | .failure _ xs n =>
    IO.println s!"#zuproof false {claim} {n}"
    for x in xs do
      IO.println "#zuproof var"
      IO.println x
    IO.println "#zuproof end"

/-- An input table as R source, as `Sample`'s `Repr` writes it. -/
def Sample.rsource [Row α] (s : Sample α) : String :=
  match RSource.rTable (RSource.encode s.rows) 0 with
  | .ok text => text
  | .error e => s!"ERROR {e}"

/-- Draws `n` samples of a query's inputs with `g`, as Plausible draws
them for a claim: from `seed`, at the sizes Plausible's `checkIO` gives
with `maxSize`. Prints each sample in the lines `zuproof`'s R side reads
when it tests a query with an `r()` node it does not model in `zutable`
itself (tier 2 in R, design D19): `#zuproof sample <k>`, then each input
after `#zuproof var` as `t1 := <R source>`, then `#zuproof end`. -/
def Sample.tables (n seed : Nat) (g : Gen (List (String × String)))
    (maxSize : Nat := 30) : IO Unit := do
  let samples ← runRandWith seed (do
    let mut out : Array (List (String × String)) := #[]
    for k in [0:n] do
      out := out.push (← g.resize fun _ => k * maxSize / n)
    return out)
  for (s, k) in samples.toList.zipIdx 1 do
    IO.println s!"#zuproof sample {k}"
    for (name, text) in s do
      IO.println "#zuproof var"
      IO.println s!"{name} := {text}"
    IO.println "#zuproof end"

end ZuProof
