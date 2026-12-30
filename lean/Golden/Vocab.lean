import ZuProof
import Golden.Write

/-!
# The inputs of the Stage 2 test plans: the vocabulary

Every `zt_vocab` entry on `bool`, `int32`, `string` and `date` (design §3)
is in at least one plan. The plans are written once, in R, in
`tests/testthat/helper-golden-plans.R`, and translated by `zuproof`'s
translator into `Golden/Gen/Vocab.lean` (`tools/golden-plans.R`), which
also records the `zt_vocab` entries and signatures each plan exercises,
with the model's definition of each; `tests/testthat/test-vocab-table.R`
compares those with the name table in `R/vocabulary.R`.

Every plan reads one table `x(b, c bool, i, j int32, s, t string, d, e
date)`, the schema `tools/golden-plans.R` gives the translator. Scalar plans
are projections, one column per type the entry takes; aggregates group
`by = b`. The inputs: empty, all-`NA`, a grid that pairs
every value of each column's domain with every value of its sibling's,
and seeded random tables. Plans that can fail (`int32` overflow, a
`cast()` that cannot represent its value) also run on one-row tables at
the failure's edge: for `int32`, results at `limit - 1`, `limit` and
`limit + 1` at both ends of the range.
-/

namespace Golden.Vocab
open ZuProof

/-- The input of every Stage 2 plan. -/
structure X where
  b : Option Bool
  c : Option Bool
  i : Option Int
  j : Option Int
  s : Option String
  t : Option String
  d : Option Date
  e : Option Date
  deriving Inhabited

instance : Row X where
  columns := [{ name := "b", ty := .bool }, { name := "c", ty := .bool },
              { name := "i", ty := .int32 }, { name := "j", ty := .int32 },
              { name := "s", ty := .string }, { name := "t", ty := .string },
              { name := "d", ty := .date }, { name := "e", ty := .date }]
  cells r := [.bool r.b, .bool r.c, .int32 r.i, .int32 r.j, .string r.s, .string r.t,
              .date r.d, .date r.e]

/-- A row with every column missing, to build one-row inputs from. -/
def na : X := ⟨none, none, none, none, none, none, none, none⟩

/-! ## Inputs -/

def bools : Array (Option Bool) := #[none, some true, some false]
def ints : Array (Option Int) :=
  #[none, some (-7), some (-3), some (-1), some 0, some 1, some 2, some 5, some 12]
/-- `""`, `"NA"`, `LIKE`'s wildcards, the characters `trim()` removes, a
non-ASCII letter, and upper case below lower case in byte order. -/
def strings : Array (Option String) :=
  #[none, some "", some "a", some "B", some "ab", some "a%", some "%b", some "_",
    some " x y ", some "\tb\r\n", some "café", some "Zz", some "NA"]
/-- The epoch and the day before, leap days, the turn of a century and of
a year, a Monday and a Sunday. -/
def dates : Array (Option Date) :=
  #[none, some ⟨0⟩, some ⟨-1⟩, some ⟨Zt.daysFromCivil 2000 2 29⟩,
    some ⟨Zt.daysFromCivil 1900 3 1⟩, some ⟨Zt.daysFromCivil 2026 12 10⟩,
    some ⟨Zt.daysFromCivil 2024 12 31⟩, some ⟨Zt.daysFromCivil 2026 12 13⟩]

private def at! [Inhabited α] (xs : Array α) (k : Nat) : α := xs[k % xs.size]!

/-- Every pair of each column's domain with its sibling's: `(b, c)`,
`(i, j)`, `(s, t)` and `(d, e)` each run through all their pairs. -/
def grid : Table X :=
  (List.range (strings.size * strings.size)).map fun k =>
    { b := at! bools k, c := at! bools (k / bools.size),
      i := at! ints k, j := at! ints (k / ints.size),
      s := at! strings k, t := at! strings (k / strings.size),
      d := at! dates k, e := at! dates (k / dates.size) }

/-- The seed of the random inputs, recorded in every golden file. -/
def seed : Nat := 20261211

private def pick [Inhabited α] (xs : Array α) (gen : StdGen) : α × StdGen :=
  let (i, gen) := randNat gen 0 (xs.size - 1)
  (xs[i]!, gen)

private def randomRow (gen : StdGen) : X × StdGen := Id.run do
  let (b, gen) := pick bools gen
  let (c, gen) := pick bools gen
  let (i, gen) := pick ints gen
  let (j, gen) := pick ints gen
  let (s, gen) := pick strings gen
  let (t, gen) := pick strings gen
  let (d, gen) := pick dates gen
  let (e, gen) := pick dates gen
  return (⟨b, c, i, j, s, t, d, e⟩, gen)

/-- Seeded random tables of 2 to 12 rows: groups of `b` that repeat, and
groups whose values are all missing. -/
def randomInputs (k : Nat := 4) : List (String × Table X) := Id.run do
  let mut gen := mkStdGen seed
  let mut out := #[]
  for n in [0:k] do
    let (size, gen') := randNat gen 2 12
    gen := gen'
    let mut rows := #[]
    for _ in [0:size] do
      let (r, gen') := randomRow gen
      gen := gen'
      rows := rows.push r
    out := out.push (s!"random_{n + 1}", rows.toList)
  return out.toList

/-- The inputs of every plan. -/
def general : List (String × Table X) :=
  [("empty", []), ("single_na", [na]), ("grid", grid)] ++ randomInputs

/-- The general inputs with every string ASCII, for `upper()` and
`lower()`, whose mapping of other letters is the platform's (`zutable`
D45). -/
def asciiInputs : List (String × Table X) :=
  let ascii (x : Option String) : Option String := x.map fun s =>
    String.ofList (s.toList.filter fun ch => ch.toNat < 128)
  general.map fun (n, t) => (n, t.map fun r => { r with s := ascii r.s, t := ascii r.t })

/-- One-row inputs, `i` and `j` set. -/
def ij (name : String) (i j : Int) : String × Table X :=
  (name, [{ na with i := some i, j := some j }])

/-- One-row inputs, `s` set, for the `cast()`s from `string`. -/
def strs (name : String) (vals : List String) : String × Table X :=
  (name, vals.map fun v => { na with s := some v })

/-- One-row inputs, `d` and `e` set and `i` zero, for `d - e` near the
`int32` limit. -/
def de (name : String) (d e : Int) : String × Table X :=
  (name, [{ na with d := some ⟨d⟩, e := some ⟨e⟩, i := some 0 }])

/-- One-row inputs, `d` and `e` the same date and `i` set, for
`date ± int32` near `zutable`'s date range (its D66). -/
def di (name : String) (d i : Int) : String × Table X :=
  (name, [{ na with d := some ⟨d⟩, e := some ⟨d⟩, i := some i }])

/-- One-row inputs, `d` set. -/
def dd (name : String) (d : Int) : String × Table X :=
  (name, [{ na with d := some ⟨d⟩ }])

/-- The first and last dates `zutable` holds. -/
def dateLimits : List (String × Table X) := [dd "min" dateMin, dd "max" dateMax]

/-- The empty table and one row of `NA`s. -/
def emptyAndNa : List (String × Table X) := [("empty", []), ("single_na", [na])]

/-! ## The inputs of each plan -/

/-- The inputs of the plan named `plan`: the general ones, and for a plan
that can fail, one-row tables at the failure's edge. -/
def inputsFor (plan : String) : List (String × Table X) :=
  match plan with
  | "add" => general ++ [ij "max_minus_1" 2147483645 1, ij "max" 2147483646 1,
      ij "max_plus_1" 2147483647 1, ij "min_plus_1" (-2147483645) (-1),
      ij "min" (-2147483646) (-1), ij "min_minus_1" (-2147483647) (-1),
      ("one_row_overflows", [{ na with i := some 1, j := some 2 },
        { na with i := some 2147483647, j := some 2147483647 }])]
  | "sub" => general ++ [ij "max_minus_1" 2147483645 (-1), ij "max" 2147483646 (-1),
      ij "max_plus_1" 2147483647 (-1), ij "min_plus_1" (-2147483645) 1,
      ij "min" (-2147483646) 1, ij "min_minus_1" (-2147483647) 1]
  | "mul" => general ++ [ij "max_minus_1" 1073741823 2, ij "max" 2147483647 1,
      ij "max_plus_1" 1073741824 2, ij "min_plus_1" (-1073741823) 2,
      ij "min" (-2147483647) 1, ij "min_minus_1" (-1073741824) 2,
      ij "square" 46341 46341]
  | "date_arith" => general ++ [de "max_minus_1" 1073741823 (-1073741823),
      de "max" 1073741824 (-1073741823), de "max_plus_1" 1073741824 (-1073741824),
      de "min_plus_1" (-1073741823) 1073741823, de "min" (-1073741823) 1073741824,
      de "min_minus_1" (-1073741824) 1073741824,
      di "date_max_minus_1" (dateMax - 2) 1, di "date_max" (dateMax - 1) 1,
      di "date_max_plus_1" dateMax 1, di "date_min_plus_1" (dateMin + 2) 1,
      di "date_min" (dateMin + 1) 1, di "date_min_minus_1" dateMin 1]
  | "date_parts" | "date_trunc" | "cast_date" => general ++ dateLimits
  -- The first day of the earliest whole year, quarter, month and week
  -- `zutable` holds (`dateMin` is a Thursday, -5877641-06-25), and the
  -- day before, which truncates to before `dateMin`.
  | "date_trunc_year" => emptyAndNa ++ [dd "min" (Zt.daysFromCivil (-5877640) 1 1),
      dd "min_minus_1" (Zt.daysFromCivil (-5877640) 1 1 - 1)]
  | "date_trunc_quarter" | "date_trunc_month" => emptyAndNa ++
      [dd "min" (Zt.daysFromCivil (-5877641) 7 1),
        dd "min_minus_1" (Zt.daysFromCivil (-5877641) 7 1 - 1)]
  | "date_trunc_week" => emptyAndNa ++ [dd "min" (dateMin + 4), dd "min_minus_1" (dateMin + 3)]
  | "round" => general ++ [ij "max" 2147483645 (-1), ij "max_plus_1" 2147483646 (-1),
      ij "min" (-2147483645) (-1), ij "min_minus_1" (-2147483646) (-1)]
  | "neg" => general ++ [ij "max" 2147483647 0, ij "min" (-2147483647) 0]
  | "math" | "cast_int32" =>
      general ++ [ij "extremes" 2147483647 0, ij "extremes_negative" (-2147483647) 0]
  | "upper_lower" => asciiInputs
  | "cast_string_bool" => [("empty", []), ("single_na", [na]),
      strs "valid" [" t ", "TRUE", "False", "f", "T", "\ttrue\n"],
      strs "yes" ["yes"], strs "one" ["1"], strs "blank" [""], strs "prefix" ["tru"]]
  | "cast_string_int32" => [("empty", []), ("single_na", [na]),
      strs "valid" [" 12 ", "+5", "007", "-0", "\t-3\n"],
      strs "max" ["2147483647"], strs "max_plus_1" ["2147483648"],
      strs "min" ["-2147483647"], strs "min_minus_1" ["-2147483648"],
      strs "decimal" ["1.5"], strs "exponent" ["1e3"], strs "blank" [""],
      strs "letters" ["a"]]
  | "cast_string_float64" => [("empty", []), ("single_na", [na]),
      strs "valid" ["+1.5", "1.", ".5", "1e5", "1E+5", "-0", "  -3.75e-2\t", "0.1",
        "4.9e-324", "1.7976931348623157e308"],
      strs "special" ["inf", "-Infinity", "nan", "INF"],
      strs "hex" ["0x10"], strs "exponent_alone" ["1e"], strs "point" ["."],
      strs "too_large" ["1e400"], strs "too_small" ["1e-400"], strs "letters" ["abc"],
      strs "blank" [""]]
  | "cast_string_date" => [("empty", []), ("single_na", [na]),
      strs "valid" ["2026-12-10", "2000-02-29", "1900-03-01", "1970-01-01", "1969-12-31"],
      strs "no_such_day" ["2026-02-30"], strs "short_year" ["26-01-01"],
      strs "leading_space" [" 2026-01-01"], strs "month_13" ["2026-13-01"],
      strs "one_digit_month" ["2026-1-01"]]
  | _ => general

/-- The inputs of the plan named `plan`, as the translated plans read
them. -/
def inputTables (plan : String) : List (String × GTable) :=
  (inputsFor plan).map fun (n, t) => (n, encode t)

end Golden.Vocab
