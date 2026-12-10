import ZuProof
import Golden.Write

/-!
# The inputs of the Stage 1 test plans

The plans themselves are written once, in R, in
`tests/testthat/helper-golden-plans.R`, and translated by `zuproof`'s
translator into `Golden/Gen/Core.lean` (`tools/golden-plans.R`); the
translation is what the goldens run.

Every plan reads one table `x(g string, v int32, f bool)`, and runs on
every input of `inputs`: empty, single-row, all-`NA`, duplicate keys, ties,
the extreme `int32` values, awkward strings, and seeded random tables.
-/

namespace Golden.Core
open ZuProof

/-- The input of every Stage 1 plan, with the columns of the schema
`tools/golden-plans.R` gives the translator. -/
structure X where
  g : Option String
  v : Option Int
  f : Option Bool
  deriving Repr, BEq, DecidableEq

instance : Row X where
  columns := [{ name := "g", ty := .string }, { name := "v", ty := .int32 },
              { name := "f", ty := .bool }]
  cells r := [.string r.g, .int32 r.v, .bool r.f]

/-! ## The inputs -/

def row (g : Option String) (v : Option Int) (f : Option Bool) : X := ⟨g, v, f⟩

def fixedInputs : List (String × Table X) := [
  ("empty", []),
  ("single", [row "a" (some 1) (some true)]),
  ("single_na", [row none none none]),
  -- Repeated keys, an NA key, a group whose v are all NA.
  ("duplicate_keys", [
    row "a" (some 1) (some true), row "b" none none, row none (some 3) (some false),
    row "a" (some 4) (some true), row "b" none (some true), row none none (some true),
    row "c" (some 0) (some false)]),
  -- Rows equal in every column.
  ("ties", [
    row "a" (some 1) (some true), row "a" (some 1) (some true),
    row "a" (some 1) (some true), row "b" (some 1) (some true)]),
  -- Sums leave int32's range; float64 holds them.
  ("int32_extremes", [
    row "a" (some int32Max) (some true), row "a" (some int32Max) (some true),
    row "b" (some int32Min) (some false), row "b" (some int32Min) (some true),
    row "c" (some int32Max) none, row "c" (some int32Min) none]),
  -- The string "NA" is not NA; "" is a key; non-ASCII and quotes survive.
  ("strings", [
    row "NA" (some 1) (some true), row none (some 2) (some true),
    row "" (some 3) (some false), row "é" (some 4) (some true),
    row "a \"q\" \\ b" (some 5) (some true), row "a" (some 6) none,
    row "é" (some (-7)) (some true)])
]

/-- The seed of the random inputs, recorded in every golden file. -/
def seed : Nat := 20261210

private def pick [Inhabited α] (xs : Array α) (gen : StdGen) : α × StdGen :=
  let (i, gen) := randNat gen 0 (xs.size - 1)
  (xs[i]!, gen)

private def gs : Array (Option String) := #[none, "a", "b", "c", "", "NA", "é"]
private def vs : Array (Option Int) :=
  #[none, some (-2), some (-1), some 0, some 1, some 2, some 3, some int32Max, some int32Min]
private def fs : Array (Option Bool) := #[none, some true, some false]

private def randomTable (gen : StdGen) : Table X × StdGen := Id.run do
  let (n, gen) := randNat gen 2 12
  let mut gen := gen
  let mut rows := #[]
  for _ in [0:n] do
    let (g, gen1) := pick gs gen
    let (v, gen2) := pick vs gen1
    let (f, gen3) := pick fs gen2
    gen := gen3
    rows := rows.push (row g v f)
  return (rows.toList, gen)

/-- Seeded random tables: small domains, so keys repeat and `NA` is
common. -/
def randomInputs (k : Nat := 4) : List (String × Table X) := Id.run do
  let mut gen := mkStdGen seed
  let mut out := #[]
  for i in [0:k] do
    let (t, gen') := randomTable gen
    gen := gen'
    out := out.push (s!"random_{i + 1}", t)
  return out.toList

def inputs : List (String × Table X) := fixedInputs ++ randomInputs

/-- The inputs as the translated plans read them. -/
def inputTables : List (String × GTable) := inputs.map fun (n, t) => (n, encode t)

end Golden.Core
