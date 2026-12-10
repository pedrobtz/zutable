import ZuProof
import Golden.Write

/-!
# Stage 2 test plans: the vocabulary

Every `zt_vocab` entry on `bool`, `int32`, `string` and `date` (design §3)
in at least one plan, each plan written twice by hand until Stage 3 has a
translator: here, on the model, and in
`tests/testthat/helper-golden-plans.R`, on `zutable`. `query` is the R
text of the `zutable` side; the R test checks the two name the same query,
and `entries` names the `zt_vocab` entries and signatures the plan
exercises with the model's definition of each, which
`tests/testthat/test-vocab-table.R` compares with the name table in
`R/vocabulary.R`.

Every plan reads one table `x(b, c bool, i, j int32, s, t string, d, e
date)`. Scalar plans are projections, one column per type the entry takes;
aggregates group `by = b`. The inputs: empty, all-`NA`, a grid that pairs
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

/-! ## Plans -/

/-- A column of a result. -/
def col (name : String) (ty : Ty) (nullable := true) : Column := { name, ty, nullable }

/-- A test plan: its name, its `zutable` query, the entries it
exercises, its inputs, and the model's result. -/
structure Plan where
  name : String
  query : String
  entries : List Entry
  inputs : List (String × Table X) := general
  run : Table X → Except Failure GTable

def Plan.toGPlan (p : Plan) : GPlan :=
  { name := p.name, query := p.query, entries := p.entries,
    cases := p.inputs.map fun (n, t) => (n, encode t, p.run t) }

/-- `x[, .(c₁ = e₁, ...)]`, after the step's checks. -/
def proj (cols : List (Column × (X → Cell))) (fails : X → Option Failure := fun _ => none)
    (t : Table X) : Except Failure GTable := do
  let t ← guard fails t
  pure { columns := cols.map (·.1), rows := project (fun r => cols.map (·.2 r)) t }

/-- `x[, .(c₁ = a₁, ...), by = b]`. -/
def aggB (cols : List (Column × (List X → Cell))) (t : Table X) : Except Failure GTable :=
  pure { columns := col "b" .bool :: cols.map (·.1),
         rows := aggregate (fun r => r.b) (fun k g => .bool k :: cols.map (·.2 g)) t }

/-- `x[, .(c₁ = a₁, ...)]` with aggregates and no `by`. -/
def aggAll (cols : List (Column × (List X → Cell))) (t : Table X) : Except Failure GTable :=
  pure { columns := cols.map (·.1), rows := aggregateAll (fun g => cols.map (·.2 g)) t }

/-- The first failure of a row's checks. -/
def firstFail (fs : List (Option Failure)) : Option Failure := fs.findSome? id

/-- One comparison on each of the four types: `x[, .(rb = b op c, ri = i op
j, rs = s op t, rd = d op e)]`. -/
def cmpPlan (name op : String) (lean : Lean.Name)
    (f : ∀ {τ : Type} [DecidableEq τ] [LT τ] [LE τ] [∀ a b : τ, Decidable (a < b)]
      [∀ a b : τ, Decidable (a ≤ b)], Option τ → Option τ → Option Bool) : Plan :=
  { name, query := s!"x[, .(rb = b {op} c, ri = i {op} j, rs = s {op} t, rd = d {op} e)]",
    entries := [⟨op, "T, T", lean⟩],
    run := proj [(col "rb" .bool, fun r => .bool (f r.b r.c)),
                 (col "ri" .bool, fun r => .bool (f r.i r.j)),
                 (col "rs" .bool, fun r => .bool (f r.s r.t)),
                 (col "rd" .bool, fun r => .bool (f r.d r.e))] }

/-- One aggregate on each of the four types, `by = b`. -/
def aggPlan (name fn : String) (lean : Lean.Name)
    (f : ∀ {τ : Type} [DecidableEq τ] [LE τ] [∀ a b : τ, Decidable (a ≤ b)],
      List (Option τ) → Option τ) : Plan :=
  { name,
    query := s!"x[, .(rb = {fn}(c), ri = {fn}(i), rs = {fn}(s), rd = {fn}(d)), by = b]",
    entries := ["bool", "int32", "string", "date"].map (⟨fn, ·, lean⟩),
    run := aggB [(col "rb" .bool, fun g => .bool (f (g.map (·.c)))),
                 (col "ri" .int32, fun g => .int32 (f (g.map (·.i)))),
                 (col "rs" .string, fun g => .string (f (g.map (·.s)))),
                 (col "rd" .date, fun g => .date (f (g.map (·.d))))] }

def plans : List Plan := [
  -- int32 arithmetic, with the range's edges.
  { name := "add", query := "x[, .(r = i + j)]",
    entries := [⟨"+", "int32, int32", ``Zt.add⟩],
    inputs := general ++ [ij "max_minus_1" 2147483645 1, ij "max" 2147483646 1,
      ij "max_plus_1" 2147483647 1, ij "min_plus_1" (-2147483645) (-1),
      ij "min" (-2147483646) (-1), ij "min_minus_1" (-2147483647) (-1),
      ("one_row_overflows", [{ na with i := some 1, j := some 2 },
        { na with i := some 2147483647, j := some 2147483647 }])],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.add r.i r.j))]
      (fun r => Zt.int32Fail (Zt.add r.i r.j)) },
  { name := "sub", query := "x[, .(r = i - j)]",
    entries := [⟨"-", "int32, int32", ``Zt.sub⟩],
    inputs := general ++ [ij "max_minus_1" 2147483645 (-1), ij "max" 2147483646 (-1),
      ij "max_plus_1" 2147483647 (-1), ij "min_plus_1" (-2147483645) 1,
      ij "min" (-2147483646) 1, ij "min_minus_1" (-2147483647) 1],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.sub r.i r.j))]
      (fun r => Zt.int32Fail (Zt.sub r.i r.j)) },
  { name := "mul", query := "x[, .(r = i * j)]",
    entries := [⟨"*", "int32, int32", ``Zt.mul⟩],
    inputs := general ++ [ij "max_minus_1" 1073741823 2, ij "max" 2147483647 1,
      ij "max_plus_1" 1073741824 2, ij "min_plus_1" (-1073741823) 2,
      ij "min" (-2147483647) 1, ij "min_minus_1" (-1073741824) 2,
      ij "square" 46341 46341],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.mul r.i r.j))]
      (fun r => Zt.int32Fail (Zt.mul r.i r.j)) },
  { name := "neg", query := "x[, .(r = -i)]",
    entries := [⟨"-", "int32", ``Zt.neg⟩],
    inputs := general ++ [ij "max" 2147483647 0, ij "min" (-2147483647) 0],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.neg r.i))] },
  { name := "date_arith", query := "x[, .(p = d + i, q = i + d, m = d - i, n = d - e)]",
    entries := [⟨"+", "date, int32", ``Zt.dateAdd⟩, ⟨"+", "int32, date", ``Zt.intAddDate⟩,
      ⟨"-", "date, int32", ``Zt.dateSub⟩, ⟨"-", "date, date", ``Zt.dateDiff⟩],
    run := proj [(col "p" .date, fun r => .date (Zt.dateAdd r.d r.i)),
                 (col "q" .date, fun r => .date (Zt.intAddDate r.i r.d)),
                 (col "m" .date, fun r => .date (Zt.dateSub r.d r.i)),
                 (col "n" .int32, fun r => .int32 (Zt.dateDiff r.d r.e))]
      (fun r => Zt.int32Fail (Zt.dateDiff r.d r.e)) },
  { name := "div", query := "x[, .(r = i/j)]",
    entries := [⟨"/", "int32, int32", ``Zt.div⟩],
    run := proj [(col "r" .float64, fun r => .float64 (Zt.div r.i r.j))] },
  { name := "int_div", query := "x[, .(r = i%/%j)]",
    entries := [⟨"%/%", "int32, int32", ``Zt.intDiv⟩],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.intDiv r.i r.j))] },
  { name := "mod", query := "x[, .(r = i%%j)]",
    entries := [⟨"%%", "int32, int32", ``Zt.mod⟩],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.mod r.i r.j))] },
  { name := "pow", query := "x[, .(r = i^j)]",
    entries := [⟨"^", "int32, int32", ``Zt.pow⟩],
    run := proj [(col "r" .float64, fun r => .float64 (Zt.pow r.i r.j))] },
  { name := "math",
    query := "x[, .(a = abs(i), sq = sqrt(i), ex = exp(i), lg = log(i), fl = floor(i), ce = ceiling(i))]",
    entries := [⟨"abs", "int32", ``Zt.abs⟩, ⟨"sqrt", "int32", ``Zt.sqrt⟩,
      ⟨"exp", "int32", ``Zt.exp⟩, ⟨"log", "int32", ``Zt.log⟩,
      ⟨"floor", "int32", ``Zt.floor⟩, ⟨"ceiling", "int32", ``Zt.ceiling⟩],
    inputs := general ++ [ij "extremes" 2147483647 0, ij "extremes_negative" (-2147483647) 0],
    run := proj [(col "a" .int32, fun r => .int32 (Zt.abs r.i)),
                 (col "sq" .float64, fun r => .float64 (Zt.sqrt r.i)),
                 (col "ex" .float64, fun r => .float64 (Zt.exp r.i)),
                 (col "lg" .float64, fun r => .float64 (Zt.log r.i)),
                 (col "fl" .int32, fun r => .int32 (Zt.floor r.i)),
                 (col "ce" .int32, fun r => .int32 (Zt.ceiling r.i))] },
  { name := "round", query := "x[, .(r1 = round(i), r2 = round(i, j))]",
    entries := [⟨"round", "int32", ``Zt.round⟩, ⟨"round", "int32, int32", ``Zt.roundDigits⟩],
    run := proj [(col "r1" .int32, fun r => .int32 (Zt.round r.i)),
                 (col "r2" .int32, fun r => .int32 (Zt.roundDigits r.i r.j))]
      (fun r => Zt.int32Fail (Zt.roundDigits r.i r.j)) },
  -- Comparisons, on each type.
  cmpPlan "eq" "==" ``Zt.eq Zt.eq,
  cmpPlan "ne" "!=" ``Zt.ne Zt.ne,
  cmpPlan "lt" "<" ``Zt.lt Zt.lt,
  cmpPlan "le" "<=" ``Zt.le Zt.le,
  cmpPlan "gt" ">" ``Zt.gt Zt.gt,
  cmpPlan "ge" ">=" ``Zt.ge Zt.ge,
  { name := "between",
    query := "x[, .(rb = between(b, c, TRUE), ri = between(i, -3L, j), rs = between(s, \"B\", t), rd = between(d, e, d))]",
    entries := [⟨"between", "T, T, T", ``Zt.between⟩],
    run := proj [(col "rb" .bool, fun r => .bool (Zt.between r.b r.c (some true))),
                 (col "ri" .bool, fun r => .bool (Zt.between r.i (some (-3)) r.j)),
                 (col "rs" .bool, fun r => .bool (Zt.between r.s (some "B") r.t)),
                 (col "rd" .bool, fun r => .bool (Zt.between r.d r.e r.d))] },
  -- Logic and missing values.
  { name := "logic", query := "x[, .(a = b & c, o = b | c, n = !b)]",
    entries := [⟨"&", "bool, bool", ``Zt.and⟩, ⟨"|", "bool, bool", ``Zt.or⟩,
      ⟨"!", "bool", ``Zt.not⟩],
    run := proj [(col "a" .bool, fun r => .bool (Zt.and r.b r.c)),
                 (col "o" .bool, fun r => .bool (Zt.or r.b r.c)),
                 (col "n" .bool, fun r => .bool (Zt.not r.b))] },
  { name := "is_na", query := "x[, .(rb = is.na(b), ri = is.na(i), rs = is.na(s), rd = is.na(d))]",
    entries := ["bool", "int32", "string", "date"].map (⟨"is.na", ·, ``Zt.isNa⟩),
    run := proj [(col "rb" .bool false, fun r => .bool (Zt.isNa r.b)),
                 (col "ri" .bool false, fun r => .bool (Zt.isNa r.i)),
                 (col "rs" .bool false, fun r => .bool (Zt.isNa r.s)),
                 (col "rd" .bool false, fun r => .bool (Zt.isNa r.d))] },
  { name := "coalesce",
    query := "x[, .(rb = coalesce(b, c), ri = coalesce(i, j), rs = coalesce(s, t, \"z\"), rd = coalesce(d, e))]",
    entries := [⟨"coalesce", "T, ...", ``Zt.coalesce⟩],
    run := proj [(col "rb" .bool, fun r => .bool (Zt.coalesce [r.b, r.c])),
                 (col "ri" .int32, fun r => .int32 (Zt.coalesce [r.i, r.j])),
                 (col "rs" .string false, fun r => .string (Zt.coalesce [r.s, r.t, some "z"])),
                 (col "rd" .date, fun r => .date (Zt.coalesce [r.d, r.e]))] },
  { name := "ifelse",
    query := "x[, .(rb = ifelse(b, c, b), ri = ifelse(b, i, j), rs = ifelse(c, s, t), rd = ifelse(b, d, e))]",
    entries := [⟨"ifelse", "bool, T, T", ``Zt.ifelse⟩],
    run := proj [(col "rb" .bool, fun r => .bool (Zt.ifelse r.b r.c r.b)),
                 (col "ri" .int32, fun r => .int32 (Zt.ifelse r.b r.i r.j)),
                 (col "rs" .string, fun r => .string (Zt.ifelse r.c r.s r.t)),
                 (col "rd" .date, fun r => .date (Zt.ifelse r.b r.d r.e))] },
  { name := "in", query := "x[, .(ri = i %in% c(1L, 5L, -7L), rs = s %in% c(\"a\", \"\", \"NA\"))]",
    entries := [⟨"%in%", "*", ``Zt.isIn⟩],
    run := proj [(col "ri" .bool, fun r => .bool (Zt.isIn r.i [1, 5, -7])),
                 (col "rs" .bool, fun r => .bool (Zt.isIn r.s ["a", "", "NA"]))] },
  { name := "case",
    query := "x[, .(rs = case(i > 1L ~ \"big\", b ~ \"b\", .default = \"small\"), ri = case(b ~ i, c ~ j, .default = 0L))]",
    entries := [⟨"case", "*", ``Zt.case⟩],
    run := proj [(col "rs" .string, fun r => .string
                    (Zt.case [(Zt.gt r.i (some 1), some "big"), (r.b, some "b")] (some "small"))),
                 (col "ri" .int32, fun r => .int32 (Zt.case [(r.b, r.i), (r.c, r.j)] (some 0)))] },
  -- Strings and patterns.
  { name := "nchar", query := "x[, .(r = nchar(s))]",
    entries := [⟨"nchar", "string", ``Zt.nchar⟩],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.nchar r.s))] },
  { name := "upper_lower", query := "x[, .(u = upper(s), l = lower(s))]",
    entries := [⟨"upper", "string", ``Zt.upper⟩, ⟨"lower", "string", ``Zt.lower⟩],
    inputs := asciiInputs,
    run := proj [(col "u" .string, fun r => .string (Zt.upper r.s)),
                 (col "l" .string, fun r => .string (Zt.lower r.s))] },
  { name := "substr", query := "x[, .(r = substr(s, i, j))]",
    entries := [⟨"substr", "string, int32, int32", ``Zt.substr⟩],
    run := proj [(col "r" .string, fun r => .string (Zt.substr r.s r.i r.j))] },
  { name := "concat", query := "x[, .(r2 = concat(s, t), r3 = concat(s, \"-\", t))]",
    entries := [⟨"concat", "string, ...", ``Zt.concat⟩],
    run := proj [(col "r2" .string, fun r => .string (Zt.concat [r.s, r.t])),
                 (col "r3" .string, fun r => .string (Zt.concat [r.s, some "-", r.t]))] },
  { name := "trim", query := "x[, .(r = trim(s))]",
    entries := [⟨"trim", "string", ``Zt.trim⟩],
    run := proj [(col "r" .string, fun r => .string (Zt.trim r.s))] },
  { name := "like", query := "x[, .(r = like(s, t))]",
    entries := [⟨"like", "string, string", ``Zt.like⟩],
    run := proj [(col "r" .bool, fun r => .bool (Zt.like r.s r.t))] },
  { name := "starts_with", query := "x[, .(r = starts_with(s, t))]",
    entries := [⟨"starts_with", "string, string", ``Zt.startsWith⟩],
    run := proj [(col "r" .bool, fun r => .bool (Zt.startsWith r.s r.t))] },
  -- Dates.
  { name := "date_parts", query := "x[, .(y = year(d), m = month(d), dd = day(d))]",
    entries := [⟨"year", "date", ``Zt.year⟩, ⟨"month", "date", ``Zt.month⟩,
      ⟨"day", "date", ``Zt.day⟩],
    run := proj [(col "y" .int32, fun r => .int32 (Zt.year r.d)),
                 (col "m" .int32, fun r => .int32 (Zt.month r.d)),
                 (col "dd" .int32, fun r => .int32 (Zt.day r.d))] },
  { name := "date_trunc",
    query := "x[, .(y = date_trunc(\"year\", d), q = date_trunc(\"quarter\", d), m = date_trunc(\"month\", d), w = date_trunc(\"week\", d), dd = date_trunc(\"day\", d))]",
    entries := [⟨"date_trunc", "string, date", ``Zt.dateTrunc⟩],
    run := proj [(col "y" .date, fun r => .date (Zt.dateTrunc .year r.d)),
                 (col "q" .date, fun r => .date (Zt.dateTrunc .quarter r.d)),
                 (col "m" .date, fun r => .date (Zt.dateTrunc .month r.d)),
                 (col "w" .date, fun r => .date (Zt.dateTrunc .week r.d)),
                 (col "dd" .date, fun r => .date (Zt.dateTrunc .day r.d))] },
  -- cast().
  { name := "cast_bool",
    query := "x[, .(rb = cast(b, bool), ri = cast(b, int32), rf = cast(b, float64), rs = cast(b, string))]",
    entries := [⟨"cast", "*", ``Zt.cast⟩],
    run := proj [(col "rb" .bool, fun r => .bool (Zt.cast r.b)),
                 (col "ri" .int32, fun r => .int32 (Zt.cast r.b)),
                 (col "rf" .float64, fun r => .float64 (Zt.cast r.b)),
                 (col "rs" .string, fun r => .string (Zt.cast r.b))] },
  { name := "cast_int32",
    query := "x[, .(ri = cast(i, int32), rb = cast(i, bool), rf = cast(i, float64), rs = cast(i, string))]",
    entries := [⟨"cast", "*", ``Zt.cast⟩],
    inputs := general ++ [ij "extremes" 2147483647 0, ij "extremes_negative" (-2147483647) 0],
    run := proj [(col "ri" .int32, fun r => .int32 (Zt.cast r.i)),
                 (col "rb" .bool, fun r => .bool (Zt.cast r.i)),
                 (col "rf" .float64, fun r => .float64 (Zt.cast r.i)),
                 (col "rs" .string, fun r => .string (Zt.cast r.i))] },
  { name := "cast_date", query := "x[, .(rd = cast(d, date), rs = cast(d, string), rt = cast(s, string))]",
    entries := [⟨"cast", "*", ``Zt.cast⟩],
    run := proj [(col "rd" .date, fun r => .date (Zt.cast r.d)),
                 (col "rs" .string, fun r => .string (Zt.cast r.d)),
                 (col "rt" .string, fun r => .string (Zt.cast r.s))] },
  { name := "cast_string_bool", query := "x[, .(r = cast(s, bool))]",
    entries := [⟨"cast", "*", ``Zt.cast⟩],
    inputs := [("empty", []), ("single_na", [na]),
      strs "valid" [" t ", "TRUE", "False", "f", "T", "\ttrue\n"],
      strs "yes" ["yes"], strs "one" ["1"], strs "blank" [""], strs "prefix" ["tru"]],
    run := proj [(col "r" .bool, fun r => .bool (Zt.cast r.s))] (fun r => Zt.castFail Bool r.s) },
  { name := "cast_string_int32", query := "x[, .(r = cast(s, int32))]",
    entries := [⟨"cast", "*", ``Zt.cast⟩],
    inputs := [("empty", []), ("single_na", [na]),
      strs "valid" [" 12 ", "+5", "007", "-0", "\t-3\n"],
      strs "max" ["2147483647"], strs "max_plus_1" ["2147483648"],
      strs "min" ["-2147483647"], strs "min_minus_1" ["-2147483648"],
      strs "decimal" ["1.5"], strs "exponent" ["1e3"], strs "blank" [""],
      strs "letters" ["a"]],
    run := proj [(col "r" .int32, fun r => .int32 (Zt.cast r.s))] (fun r => Zt.castFail Int r.s) },
  { name := "cast_string_float64", query := "x[, .(r = cast(s, float64))]",
    entries := [⟨"cast", "*", ``Zt.cast⟩],
    inputs := [("empty", []), ("single_na", [na]),
      strs "valid" ["+1.5", "1.", ".5", "1e5", "1E+5", "-0", "  -3.75e-2\t", "0.1",
        "4.9e-324", "1.7976931348623157e308"],
      strs "special" ["inf", "-Infinity", "nan", "INF"],
      strs "hex" ["0x10"], strs "exponent_alone" ["1e"], strs "point" ["."],
      strs "too_large" ["1e400"], strs "too_small" ["1e-400"], strs "letters" ["abc"],
      strs "blank" [""]],
    run := proj [(col "r" .float64, fun r => .float64 (Zt.cast r.s))]
      (fun r => Zt.castFail Float r.s) },
  { name := "cast_string_date", query := "x[, .(r = cast(s, date))]",
    entries := [⟨"cast", "*", ``Zt.cast⟩],
    inputs := [("empty", []), ("single_na", [na]),
      strs "valid" ["2026-12-10", "2000-02-29", "1900-03-01", "1970-01-01", "1969-12-31"],
      strs "no_such_day" ["2026-02-30"], strs "short_year" ["26-01-01"],
      strs "leading_space" [" 2026-01-01"], strs "month_13" ["2026-13-01"],
      strs "one_digit_month" ["2026-1-01"]],
    run := proj [(col "r" .date, fun r => .date (Zt.cast r.s))] (fun r => Zt.castFail Date r.s) },
  -- Aggregates, by = b.
  { name := "count",
    query := "x[, .(n = count(), nb = count(c), ni = count(i), ns = count(s), nd = count(d)), by = b]",
    entries := ⟨"count", "", ``Zt.count⟩ ::
      ["bool", "int32", "string", "date"].map (⟨"count", ·, ``Zt.countValues⟩),
    run := aggB [(col "n" .int32 false, fun g => .int32 (Zt.count g)),
                 (col "nb" .int32 false, fun g => .int32 (Zt.countValues (g.map (·.c)))),
                 (col "ni" .int32 false, fun g => .int32 (Zt.countValues (g.map (·.i)))),
                 (col "ns" .int32 false, fun g => .int32 (Zt.countValues (g.map (·.s)))),
                 (col "nd" .int32 false, fun g => .int32 (Zt.countValues (g.map (·.d))))] },
  { name := "count_distinct",
    query := "x[, .(nb = count_distinct(c), ni = count_distinct(i), ns = count_distinct(s), nd = count_distinct(d)), by = b]",
    entries := ["bool", "int32", "string", "date"].map (⟨"count_distinct", ·, ``Zt.countDistinct⟩),
    run := aggB [(col "nb" .int32 false, fun g => .int32 (Zt.countDistinct (g.map (·.c)))),
                 (col "ni" .int32 false, fun g => .int32 (Zt.countDistinct (g.map (·.i)))),
                 (col "ns" .int32 false, fun g => .int32 (Zt.countDistinct (g.map (·.s)))),
                 (col "nd" .int32 false, fun g => .int32 (Zt.countDistinct (g.map (·.d))))] },
  { name := "sum_mean", query := "x[, .(sm = sum(i), mn = mean(i)), by = b]",
    entries := [⟨"sum", "int32", ``Zt.sumInt32⟩, ⟨"mean", "int32", ``Zt.meanInt32⟩],
    run := aggB [(col "sm" .float64, fun g => .float64 (Zt.sumInt32 (g.map (·.i)))),
                 (col "mn" .float64, fun g => .float64 (Zt.meanInt32 (g.map (·.i))))] },
  aggPlan "min" "min" ``Zt.min Zt.min,
  aggPlan "max" "max" ``Zt.max Zt.max,
  { name := "first",
    query := "x[, .(rb = first(c), ri = first(i), rs = first(s), rd = first(d)), by = b]",
    entries := [⟨"first", "T", ``Zt.first⟩],
    run := aggB [(col "rb" .bool, fun g => .bool (Zt.first (g.map (·.c)))),
                 (col "ri" .int32, fun g => .int32 (Zt.first (g.map (·.i)))),
                 (col "rs" .string, fun g => .string (Zt.first (g.map (·.s)))),
                 (col "rd" .date, fun g => .date (Zt.first (g.map (·.d))))] },
  { name := "last",
    query := "x[, .(rb = last(c), ri = last(i), rs = last(s), rd = last(d)), by = b]",
    entries := [⟨"last", "T", ``Zt.last⟩],
    run := aggB [(col "rb" .bool, fun g => .bool (Zt.last (g.map (·.c)))),
                 (col "ri" .int32, fun g => .int32 (Zt.last (g.map (·.i)))),
                 (col "rs" .string, fun g => .string (Zt.last (g.map (·.s)))),
                 (col "rd" .date, fun g => .date (Zt.last (g.map (·.d))))] },
  { name := "any_all", query := "x[, .(an = any(c), al = all(c)), by = b]",
    entries := [⟨"any", "bool", ``Zt.any⟩, ⟨"all", "bool", ``Zt.all⟩],
    run := aggB [(col "an" .bool, fun g => .bool (Zt.any (g.map (·.c)))),
                 (col "al" .bool, fun g => .bool (Zt.all (g.map (·.c))))] },
  -- Aggregates without by: one row, also over no rows.
  { name := "aggregate_all",
    query := "x[, .(n = count(), sm = sum(i), mn = mean(i), lo = min(s), hi = max(d), fi = first(i), la = last(s), an = any(c), al = all(c), nd = count_distinct(s))]",
    entries := [⟨"count", "", ``Zt.count⟩, ⟨"sum", "int32", ``Zt.sumInt32⟩,
      ⟨"mean", "int32", ``Zt.meanInt32⟩, ⟨"min", "string", ``Zt.min⟩, ⟨"max", "date", ``Zt.max⟩,
      ⟨"first", "T", ``Zt.first⟩, ⟨"last", "T", ``Zt.last⟩, ⟨"any", "bool", ``Zt.any⟩,
      ⟨"all", "bool", ``Zt.all⟩, ⟨"count_distinct", "string", ``Zt.countDistinct⟩],
    run := aggAll [(col "n" .int32 false, fun g => .int32 (Zt.count g)),
                   (col "sm" .float64, fun g => .float64 (Zt.sumInt32 (g.map (·.i)))),
                   (col "mn" .float64, fun g => .float64 (Zt.meanInt32 (g.map (·.i)))),
                   (col "lo" .string, fun g => .string (Zt.min (g.map (·.s)))),
                   (col "hi" .date, fun g => .date (Zt.max (g.map (·.d)))),
                   (col "fi" .int32, fun g => .int32 (Zt.first (g.map (·.i)))),
                   (col "la" .string, fun g => .string (Zt.last (g.map (·.s)))),
                   (col "an" .bool, fun g => .bool (Zt.any (g.map (·.c)))),
                   (col "al" .bool, fun g => .bool (Zt.all (g.map (·.c)))),
                   (col "nd" .int32 false, fun g => .int32 (Zt.countDistinct (g.map (·.s))))] }
]

end Golden.Vocab
