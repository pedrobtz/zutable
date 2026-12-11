import ZuProof
import Golden.Write

/-!
# The inputs of the Stage 5a test plans: the vocabulary on `float64`

Every `zt_vocab` entry on `float64`, and every mixed `int32` and `float64`
signature, is in at least one plan. The plans are written once, in R, in
`tests/testthat/helper-golden-plans.R`, and translated by `zuproof`'s
translator into `Golden/Gen/Float64.lean` (`tools/golden-plans.R`), with
the entries each plan exercises.

Every plan reads one table `x(b bool, i, j int32, x, y float64)`. The
inputs: empty, all-`NA`, a grid that pairs every value of `x`'s domain with
every value of `y`'s (and of `i` with `j`), and seeded random tables. The
domain has `NA`, `NaN`, both infinities, `-0`, a value that is not a
binary fraction (`0.1`), the smallest subnormal and values near the top of
the range, which `zutable` D47 and D48 and R's own rounding treat apart.

Aggregates read a moderate domain: R adds `float64` in `long double` and
the model in `Float`, which agree within the goldens' tolerance unless a
sum cancels values of very different sizes (design §7). `cast(x, int32)`
runs on one-row tables at its edges.
-/

namespace Golden.Float64
open ZuProof

/-- The input of every Stage 5a plan. -/
structure X where
  b : Option Bool
  i : Option Int
  j : Option Int
  x : Option Float
  y : Option Float
  deriving Inhabited

instance : Row X where
  columns := [{ name := "b", ty := .bool }, { name := "i", ty := .int32 },
              { name := "j", ty := .int32 }, { name := "x", ty := .float64 },
              { name := "y", ty := .float64 }]
  cells r := [.bool r.b, .int32 r.i, .int32 r.j, .float64 r.x, .float64 r.y]

/-- A row with every column missing, to build one-row inputs from. -/
def na : X := ⟨none, none, none, none, none⟩

/-! ## Inputs -/

def nan : Float := 0 / 0
def inf : Float := 1 / 0

def bools : Array (Option Bool) := #[none, some true, some false]

/-- Small integers, zero and a digits count past R's `round()` shortcut. -/
def ints : Array (Option Int) :=
  #[none, some (-3), some (-1), some 0, some 1, some 2, some 7]

/-- The special values, ties for `round()`, and values at the edges of the
range: R and DuckDB treat each apart. -/
def doubles : Array (Option Float) :=
  #[none, some 0, some (-0.0), some 1, some (-1), some 0.5, some (-2.5),
    some 0.1, some 0.15, some 3, some nan, some inf, some (-inf),
    some 1e300, some (-1e300), some (Float.ofBits 1), some 2.675]

/-- The domain of the aggregates: the special values and moderate ones. -/
def moderate : Array (Option Float) :=
  #[none, some 0, some (-0.0), some 1, some (-1), some 0.5, some (-2.5),
    some 0.1, some 3, some nan, some inf, some (-inf)]

private def at! [Inhabited α] (xs : Array α) (k : Nat) : α := xs[k % xs.size]!

/-- Every pair of `x` and `y` from `dom`, and of `i` and `j`, with `b`
running through its values. -/
def grid (dom : Array (Option Float)) : Table X :=
  (List.range (dom.size * dom.size)).map fun k =>
    { b := at! bools k, i := at! ints k, j := at! ints (k / ints.size),
      x := at! dom k, y := at! dom (k / dom.size) }

/-- The seed of the random inputs, recorded in every golden file. -/
def seed : Nat := 20261211

private def pick [Inhabited α] (xs : Array α) (gen : StdGen) : α × StdGen :=
  let (i, gen) := randNat gen 0 (xs.size - 1)
  (xs[i]!, gen)

private def randomRow (dom : Array (Option Float)) (gen : StdGen) : X × StdGen := Id.run do
  let (b, gen) := pick bools gen
  let (i, gen) := pick ints gen
  let (j, gen) := pick ints gen
  let (x, gen) := pick dom gen
  let (y, gen) := pick dom gen
  return (⟨b, i, j, x, y⟩, gen)

/-- Seeded random tables of 2 to 12 rows. -/
def randomInputs (dom : Array (Option Float)) (k : Nat := 4) :
    List (String × Table X) := Id.run do
  let mut gen := mkStdGen seed
  let mut out := #[]
  for n in [0:k] do
    let (size, gen') := randNat gen 2 12
    gen := gen'
    let mut rows := #[]
    for _ in [0:size] do
      let (r, gen') := randomRow dom gen
      gen := gen'
      rows := rows.push r
    out := out.push (s!"random_{n + 1}", rows.toList)
  return out.toList

/-- The inputs of a plan on the domain `dom`. -/
def general (dom : Array (Option Float)) : List (String × Table X) :=
  [("empty", []), ("single_na", [na]), ("grid", grid dom)] ++ randomInputs dom

/-- One-row inputs, `x` set. -/
def xs (name : String) (vals : List Float) : String × Table X :=
  (name, vals.map fun v => { na with x := some v })

/-! ## The inputs of each plan -/

/-- The inputs of the plan named `plan`. -/
def inputsFor (plan : String) : List (String × Table X) :=
  match plan with
  | "count" | "sum_mean" | "min_max" | "first_last" | "by_x" | "aggregate_all" =>
      general moderate
  | "cast" => [("empty", []), ("single_na", [na]),
      xs "valid" [0, -0.0, 3, -7, 1e9],
      xs "max" [2147483647], xs "max_plus_1" [2147483648],
      xs "min" [-2147483647], xs "min_minus_1" [-2147483648],
      xs "fraction" [0.5], xs "nan" [nan], xs "inf" [inf]]
  | _ => general doubles

/-- The inputs of the plan named `plan`, as the translated plans read
them. -/
def inputTables (plan : String) : List (String × GTable) :=
  (inputsFor plan).map fun (n, t) => (n, encode t)

end Golden.Float64
