import ZuProof
import Golden.Write

/-!
# The inputs of the Stage 6 test plans: `distinct`, `sort`, `limit`, `join()`

The plans are written once, in R, in `tests/testthat/helper-golden-plans.R`,
and translated by `zuproof`'s translator into `Golden/Gen/Steps.lean`
(`tools/golden-plans.R`).

A plan of one input reads `x(g string, v int32, b bool, d date, z float64)`
and runs on `xInputs`; a join reads `x` and `y(h string, k int32, w int32,
z float64, e date)` and runs on `pairInputs`. Both have empty tables,
repeated keys, an `NA` key, rows equal in every column (`distinct` and a
stable sort), `NaN`, both zeros and both infinities (`zutable` D47: `NaN`
with `NaN`, `-0` with `0`), text beyond ASCII, a row of `x` that matches
two rows of `y` (`multiple`), rows on either side that match nothing, and
seeded random tables. `limit = 3` meets tables of 0, 2, 3 and 4 rows.
-/

namespace Golden.Steps
open ZuProof

/-- The input of a plan of one table, and the `x` of a join. -/
structure X where
  g : Option String
  v : Option Int
  b : Option Bool
  d : Option Date
  z : Option Float
  deriving Inhabited

instance : Row X where
  columns := [{ name := "g", ty := .string }, { name := "v", ty := .int32 },
              { name := "b", ty := .bool }, { name := "d", ty := .date },
              { name := "z", ty := .float64 }]
  cells r := [.string r.g, .int32 r.v, .bool r.b, .date r.d, .float64 r.z]

/-- The `y` of a join. -/
structure Y where
  h : Option String
  k : Option Int
  w : Option Int
  z : Option Float
  e : Option Date
  deriving Inhabited

instance : Row Y where
  columns := [{ name := "h", ty := .string }, { name := "k", ty := .int32 },
              { name := "w", ty := .int32 }, { name := "z", ty := .float64 },
              { name := "e", ty := .date }]
  cells r := [.string r.h, .int32 r.k, .int32 r.w, .float64 r.z, .date r.e]

def nan : Float := 0 / 0
def inf : Float := 1 / 0

def x (g : Option String) (v : Option Int) (b : Option Bool) (d : Option Int)
    (z : Option Float) : X :=
  ⟨g, v, b, d.map Date.mk, z⟩

def y (h : Option String) (k : Option Int) (w : Option Int) (z : Option Float)
    (e : Option Int) : Y :=
  ⟨h, k, w, z, e.map Date.mk⟩

/-! ## Fixed inputs -/

/-- Repeated keys, an `NA` key twice, rows 1 and 4 (and 3 and 6) equal in
every column. -/
def xDup : Table X := [
  x "a" (some 1) (some true) (some 0) (some 1),
  x "b" (some 2) (some false) (some 1) (some 2),
  x none (some 3) (some true) none none,
  x "a" (some 1) (some true) (some 0) (some 1),
  x "c" none none (some 31) (some (-0.0)),
  x none (some 3) (some true) none none,
  x "b" (some 0) (some false) (some 1) (some nan)]

/-- Two rows of key `a` and two of `NA`, which a row of `x` matches both
of; a key `d` no row of `x` has. -/
def yDup : Table Y := [
  y "a" (some 1) (some 10) (some 1) (some 0),
  y "a" (some 2) (some 20) (some 0) (some 1),
  y none (some 3) (some 30) none none,
  y "d" (some 4) (some 40) (some nan) (some 31),
  y "b" (some 0) (some 50) (some (-0.0)) (some 1),
  y none (some 5) (some 60) (some 2) none]

/-- The float64 specials, and keys that sort apart by bytes: `""`, an
upper-case letter, text beyond ASCII. -/
def xSpecial : Table X := [
  x "" (some 1) (some true) (some (-1)) (some nan),
  x "é" (some 2) (some false) (some 59) (some (-0.0)),
  x "B" none none (some 790) (some inf),
  x "a" (some 4) (some true) none (some (-inf)),
  x none (some 5) none (some 0) (some 0),
  x "é" (some 6) (some false) (some 59) none]

/-- One row per key, so `multiple = "error"` has a result. -/
def ySpecial : Table Y := [
  y "é" (some 1) (some 1) (some nan) (some 59),
  y "" (some 2) (some 2) (some 0) none,
  y "b" (some 3) (some 3) (some inf) (some (-1)),
  y none (some 4) (some 4) none (some 0)]

/-- `int32` at its edges: `v * 2` and `v + w` leave the range. -/
def xExtremes : Table X := [
  x "a" (some int32Max) (some true) (some 0) (some 1),
  x "b" (some int32Min) (some true) (some 1) (some 2),
  x "c" (some 1) (some true) (some 2) (some 3)]

def yExtremes : Table Y := [
  y "a" (some 1) (some 1) (some 1) (some 0),
  y "c" (some 2) (some 2) (some 2) (some 1)]

/-- Rows of no special value, for `limit` at one row fewer, as many and
one more than it keeps. -/
def xPlain : Table X := [
  x "c" (some 3) (some false) (some 2) (some 0.5),
  x "a" (some 1) (some true) (some 0) (some 1.5),
  x "b" (some 2) (some true) (some 1) (some (-2)),
  x "a" (some 4) (some false) (some 3) (some 2.5)]

/-! ## Random inputs -/

/-- The seed of the random inputs, recorded in every golden file. -/
def seed : Nat := 20261212

private def pick [Inhabited α] (xs : Array α) (gen : StdGen) : α × StdGen :=
  let (i, gen) := randNat gen 0 (xs.size - 1)
  (xs[i]!, gen)

private def keys : Array (Option String) := #[none, "a", "b", "c", "", "é"]
private def ints : Array (Option Int) := #[none, some (-1), some 0, some 1, some 2]
private def bools : Array (Option Bool) := #[none, some true, some false]
private def days : Array (Option Int) := #[none, some (-1), some 0, some 1, some 31]
private def doubles : Array (Option Float) :=
  #[none, some 0, some (-0.0), some 1, some (-1.5), some nan, some inf, some (-inf)]

private def randomX (gen : StdGen) : X × StdGen := Id.run do
  let (g, gen) := pick keys gen
  let (v, gen) := pick ints gen
  let (b, gen) := pick bools gen
  let (d, gen) := pick days gen
  let (z, gen) := pick doubles gen
  return (x g v b d z, gen)

private def randomY (gen : StdGen) : Y × StdGen := Id.run do
  let (h, gen) := pick keys gen
  let (k, gen) := pick ints gen
  let (w, gen) := pick ints gen
  let (z, gen) := pick doubles gen
  let (e, gen) := pick days gen
  return (y h k w z e, gen)

private def rows (n : Nat) (draw : StdGen → α × StdGen) (gen : StdGen) :
    List α × StdGen := Id.run do
  let mut gen := gen
  let mut out := #[]
  for _ in [0:n] do
    let (r, gen') := draw gen
    gen := gen'
    out := out.push r
  return (out.toList, gen)

/-- Seeded random pairs of 0 to 10 rows each: small domains, so keys repeat
and match. -/
def randomPairs (k : Nat := 4) : List (String × Table X × Table Y) := Id.run do
  let mut gen := mkStdGen seed
  let mut out := #[]
  for i in [0:k] do
    let (nx, gen1) := randNat gen 0 10
    let (ny, gen2) := randNat gen1 0 10
    let (tx, gen3) := rows nx randomX gen2
    let (ty, gen4) := rows ny randomY gen3
    gen := gen4
    out := out.push (s!"random_{i + 1}", tx, ty)
  return out.toList

/-! ## The cases -/

/-- The inputs of a plan of one table. -/
def xInputs : List (String × Table X) :=
  [("empty", []), ("single", xPlain.take 1), ("two", xPlain.take 2),
   ("three", xPlain.take 3), ("four", xPlain), ("duplicates", xDup),
   ("specials", xSpecial), ("extremes", xExtremes)] ++
  (randomPairs.map fun (n, tx, _) => (n, tx))

/-- The inputs of a join. -/
def pairInputs : List (String × Table X × Table Y) :=
  [("empty", [], []), ("x_empty", [], yDup), ("y_empty", xDup, []),
   ("duplicates", xDup, yDup), ("specials", xSpecial, ySpecial),
   ("extremes", xExtremes, yExtremes)] ++ randomPairs

/-- The cases of a plan whose inputs are named `args`: `x` alone, or `x`
and `y`. -/
def cases (args : List String) : List (String × List (String × GTable)) :=
  if args.length == 2 then
    pairInputs.map fun (n, tx, ty) =>
      let tables := [("x", encode tx), ("y", encode ty)]
      (n, args.filterMap fun a => (tables.lookup a).map (a, ·))
  else
    xInputs.map fun (n, t) => (n, [("x", encode t)])

end Golden.Steps
