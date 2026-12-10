import ZuProof
import Golden.Write

/-!
# Stage 1 test plans

Each plan is written twice by hand until Stage 3 has a translator: here,
on the model, and in `tests/testthat/helper-golden-plans.R`, on `zutable`.
`query` is the R text of the `zutable` side; the R test checks the two
name the same query.

Every plan reads one table `x(g string, v int32, f bool)`, and runs on
every input of `inputs`: empty, single-row, all-`NA`, duplicate keys, ties,
the extreme `int32` values, awkward strings, and seeded random tables.
-/

namespace Golden.Core
open ZuProof

/-- The input of every Stage 1 plan. -/
structure X where
  g : Option String
  v : Option Int
  f : Option Bool
  deriving Repr, BEq, DecidableEq

instance : Row X where
  columns := [{ name := "g", ty := .string }, { name := "v", ty := .int32 },
              { name := "f", ty := .bool }]
  cells r := [.string r.g, .int32 r.v, .bool r.f]

/-- `x[, .(v, key = g)]`. -/
structure VKey where
  v : Option Int
  key : Option String
  deriving Repr, BEq

instance : Row VKey where
  columns := [{ name := "v", ty := .int32 }, { name := "key", ty := .string }]
  cells r := [.int32 r.v, .string r.key]

/-- `by = g` with `s = sum(v)` and `n = count()`. -/
structure GSN where
  g : Option String
  s : Option Float
  n : Option Int

instance : Row GSN where
  columns := [{ name := "g", ty := .string }, { name := "s", ty := .float64 },
              { name := "n", ty := .int32, nullable := false }]
  cells r := [.string r.g, .float64 r.s, .int32 r.n]

/-- No `by`, `s = sum(v)` and `n = count()`. -/
structure SN where
  s : Option Float
  n : Option Int

instance : Row SN where
  columns := [{ name := "s", ty := .float64 },
              { name := "n", ty := .int32, nullable := false }]
  cells r := [.float64 r.s, .int32 r.n]

/-- `by = f` with `n = count()`. -/
structure FN where
  f : Option Bool
  n : Option Int

instance : Row FN where
  columns := [{ name := "f", ty := .bool },
              { name := "n", ty := .int32, nullable := false }]
  cells r := [.bool r.f, .int32 r.n]

/-- `by = v` with `s = sum(v)`. -/
structure VS where
  v : Option Int
  s : Option Float

instance : Row VS where
  columns := [{ name := "v", ty := .int32 }, { name := "s", ty := .float64 }]
  cells r := [.int32 r.v, .float64 r.s]

/-! ## The plans, on the model -/

/-- `x[where = f]` -/
def filterF : Table X → Table X :=
  filter (fun r => r.f)

/-- `x[v >= 1L]` -/
def filterGe : Table X → Table X :=
  filter (fun r => Zt.ge r.v (some 1))

/-- `x[g == "a"]` -/
def filterEq : Table X → Table X :=
  filter (fun r => Zt.eq r.g (some "a"))

/-- `x[, .(v, key = g)]` -/
def projectVKey : Table X → Table VKey :=
  project (fun r => { v := r.v, key := r.g })

/-- `x[, .(s = sum(v), n = count()), by = g]` -/
def sumCountByG : Table X → Table GSN :=
  aggregate (fun r => r.g) fun k grp =>
    { g := k, s := Zt.sumInt32 (grp.map (·.v)), n := Zt.count grp }

/-- `x[, .(s = sum(v), n = count())]` -/
def sumCountAll : Table X → Table SN :=
  aggregateAll fun grp => { s := Zt.sumInt32 (grp.map (·.v)), n := Zt.count grp }

/-- `x[, .(n = count()), by = f]` -/
def countByF : Table X → Table FN :=
  aggregate (fun r => r.f) fun k grp => { f := k, n := Zt.count grp }

/-- `x[, .(s = sum(v)), by = v]` -/
def sumByV : Table X → Table VS :=
  aggregate (fun r => r.v) fun k grp => { v := k, s := Zt.sumInt32 (grp.map (·.v)) }

/-- `x[f, .(s = sum(v), n = count()), by = g]`: `where`, then `by`. -/
def filterSumCountByG : Table X → Table GSN :=
  sumCountByG ∘ filterF

/-- A plan as the generator runs it: its name, its `zutable` query, and
the model's result, ready to print. -/
structure Plan where
  name : String
  query : String
  run : Table X → GTable

def plans : List Plan := [
  ⟨"filter_f", "x[where = f]", encode ∘ filterF⟩,
  ⟨"filter_ge", "x[v >= 1L]", encode ∘ filterGe⟩,
  ⟨"filter_eq", "x[g == \"a\"]", encode ∘ filterEq⟩,
  ⟨"project_v_key", "x[, .(v, key = g)]", encode ∘ projectVKey⟩,
  ⟨"sum_count_by_g", "x[, .(s = sum(v), n = count()), by = g]", encode ∘ sumCountByG⟩,
  ⟨"sum_count_all", "x[, .(s = sum(v), n = count())]", encode ∘ sumCountAll⟩,
  ⟨"count_by_f", "x[, .(n = count()), by = f]", encode ∘ countByF⟩,
  ⟨"sum_by_v", "x[, .(s = sum(v)), by = v]", encode ∘ sumByV⟩,
  ⟨"filter_sum_count_by_g", "x[f, .(s = sum(v), n = count()), by = g]",
    encode ∘ filterSumCountByG⟩
]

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

end Golden.Core
