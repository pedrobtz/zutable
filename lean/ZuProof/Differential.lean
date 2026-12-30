import ZuProof.Row
import ZuProof.RSource

/-!
# The differential test of a user translation (design §5.6, D21)

`zuproof::lean_as(f, "Risk.loss", type = ...)` claims that the R function
`f` computes the Lean definition `Risk.loss`, and the proof that uses it
rests on that claim, an axiom. Before any proof, `check()` tests it: Lean
evaluates the definition on 10000 inputs and prints them with its outputs,
and `zuproof`'s R side runs `f` on the same inputs, through `zutable`'s own
`r()`, and compares bit for bit.

The inputs are an edge grid, the cross product of each argument's edge
values (`edges`, D21's list), in order, then rows of random bits drawn
from the check's seed (`random`). The grid is cut at the number of inputs
when it is larger (four or more arguments).

What Lean prints, after `#zuproof diff <name>`, is a table as R source
(`ZuProof.RSource`), then `#zuproof end`: the arguments `a1`, `a2`, ...,
the definition's value `out`, and `fail`, true where the definition gives
no value `zutable` could hold: a check of a translated body fails (an
`int32` overflow), or an `int32` is out of range.
-/

namespace ZuProof.Differential

private def f64 (x : Float) : Cell := .float64 (some x)
private def i32 (x : Int) : Cell := .int32 (some x)
private def str (x : String) : Cell := .string (some x)
private def day (x : Int) : Cell := .date (some ⟨x⟩)

/-- The edge values of a type (design D21): `NA`, then for `float64`
`NaN`, both infinities, both zeros, `±1`, the `int32` limits, the
smallest and largest subnormals and the largest finite values; for
`int32` zero, `±1` and the limits; for `string` the empty string and text
beyond ASCII, up to a character outside the Basic Multilingual Plane; for
`date` days around the epoch and 1972's leap day, and the limits `zutable`
holds (its D66). -/
def edges : Ty → List Cell
  | .float64 => .float64 none :: List.map f64
      [0.0 / 0.0, 1.0 / 0.0, -1.0 / 0.0, 0.0, -0.0, 1.0, -1.0, 0.5, -1.5,
        2147483647.0, -2147483647.0, Float.ofBits 1, -Float.ofBits 1,
        Float.ofBits 0x000fffffffffffff, Float.ofBits 0x7fefffffffffffff,
        -Float.ofBits 0x7fefffffffffffff]
  | .int32 => .int32 none :: List.map i32
      [0, 1, -1, 2, -2, 2147483647, -2147483647, 2147483646, -2147483646]
  | .string => .string none :: List.map str
      ["", "a", "A", " ", "é", "日本", "😀", "a\tb"]
  | .bool => [.bool none, .bool (some true), .bool (some false)]
  | .date => .date none :: List.map day
      [0, -1, 1, 59, 789, 790, dateMax, dateMin]

/-- Row `i` of the cross product of `es`, the last argument varying
fastest. -/
def gridRow : List (List Cell) → Nat → List Cell
  | [], _ => []
  | e :: es, i =>
    let below := (es.map List.length).foldl (· * ·) 1
    (e.getD (i / below) (.bool none)) :: gridRow es (i % below)

/-- A random code point: any but `NUL` and the surrogates. -/
private def codePoint (g : StdGen) : Char × StdGen :=
  let (n, g) := randNat g 1 (0x10ffff - 0x800)
  let n := if n < 0xd800 then n else n + 0x800
  (Char.ofNat n, g)

/-- A random value of a type, `NA` one time in sixteen: random bits for a
`float64`, any `int32`, up to four random code points, any day an `int32`
counts. -/
def random (ty : Ty) (g : StdGen) : Cell × StdGen := Id.run do
  let (k, g) := randNat g 0 15
  if k == 0 then
    return (match ty with
      | .float64 => .float64 none | .int32 => .int32 none
      | .string => .string none | .bool => .bool none | .date => .date none, g)
  match ty with
  | .float64 =>
    let (hi, g) := randNat g 0 (2 ^ 32 - 1)
    let (lo, g) := randNat g 0 (2 ^ 32 - 1)
    return (f64 (Float.ofBits (UInt64.ofNat (hi * 2 ^ 32 + lo))), g)
  | .int32 =>
    let (n, g) := randNat g 0 (2 * 2147483647)
    return (i32 (Int.ofNat n - 2147483647), g)
  | .string =>
    let (len, g) := randNat g 0 4
    let mut g := g
    let mut cs : List Char := []
    for _ in [0:len] do
      let (c, g') := codePoint g
      cs := c :: cs
      g := g'
    return (str (String.ofList cs), g)
  | .bool =>
    let (b, g) := randNat g 0 1
    return (.bool (some (b == 1)), g)
  | .date =>
    let (n, g) := randNat g 0 (2 * dateMax).toNat
    return (day (Int.ofNat n + dateMin), g)

/-- The `n` inputs of a signature's arguments `tys`: the edge grid, cut at
`n`, then random rows from `seed`. -/
def inputs (tys : List Ty) (n seed : Nat) : List (List Cell) := Id.run do
  let es := tys.map edges
  let size := (es.map List.length).foldl (· * ·) 1
  let mut rows : Array (List Cell) := #[]
  for i in [0:min size n] do
    rows := rows.push (gridRow es i)
  let mut g := mkStdGen seed
  for _ in [rows.size:n] do
    let mut row : Array Cell := #[]
    for ty in tys do
      let (c, g') := random ty g
      row := row.push c
      g := g'
    rows := rows.push row.toList
  return rows.toList

/-- The `NA` cell of a type. -/
def na : Ty → Cell
  | .float64 => .float64 none
  | .int32 => .int32 none
  | .string => .string none
  | .bool => .bool none
  | .date => .date none

/-- An `int32` value as the definition's output: `none` (no value
`zutable` could hold) when it is out of range. -/
def int32Out (x : Option Int) : Option Cell :=
  match x with
  | some v => if inInt32 v then some (.int32 (some v)) else none
  | none => some (.int32 none)

/-- Evaluates `f`, a definition of signature `tys → out` read on cells
(`none` where it has no value), on the `n` inputs from `seed`, and prints
them with its outputs as R source (see above). -/
def run (name : String) (tys : List Ty) (out : Ty) (f : List Cell → Option Cell)
    (n seed : Nat) : IO Unit := do
  let args := (List.range tys.length).zip tys
  let columns : List Column :=
    args.map (fun (i, ty) => { name := s!"a{i + 1}", ty := ty }) ++
      [{ name := "out", ty := out }, { name := "fail", ty := .bool, nullable := false }]
  let rows := (inputs tys n seed).map fun cs =>
    match f cs with
    | some c => cs ++ [c, .bool (some false)]
    | none => cs ++ [na out, .bool (some true)]
  match RSource.rTable { columns := columns, rows := rows } 0 with
  | .ok text =>
    IO.println s!"#zuproof diff {name}"
    IO.println text
    IO.println "#zuproof end"
  | .error e => throw (IO.userError s!"the differential table of {name}: {e}")

end ZuProof.Differential
