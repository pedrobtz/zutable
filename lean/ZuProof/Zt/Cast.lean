import ZuProof.Types
import ZuProof.Float64
import ZuProof.Zt.Date
import ZuProof.Zt.String

/-!
# `cast()`

`cast(x, type)` between `bool`, `int32`, `string` and `date`, from `bool`,
`int32` and `string` to `float64`, and from `float64` to `int32`
(`zutable` §4.3, D49). `float64` to `string` is not modelled: `zutable`
writes a double's shortest round-trip digits, which Lean's `Float` does
not. A value
the target cannot represent is a value error in `zutable`, never a silent
`NA`: `Cast.cast` gives `none` for it, `Zt.cast` then gives `none` as a
placeholder, and `Zt.castFail` is the step's check (`ZuProof.guard`).
-/

namespace ZuProof.Zt

/-- A conversion `cast()` allows: `none` when the value cannot be
represented. -/
class Cast (α β : Type) where
  cast : α → Option β

/-- `cast(x, type)`. A value that cannot be represented gives `none`, which
`castFail` reports as the step's failure. -/
def cast [Cast α β] (x : Option α) : Option β :=
  x.bind Cast.cast

/-- The check of one `cast()`: a value present that cannot be represented. -/
def castFail (β : Type) [Cast α β] (x : Option α) : Option Failure :=
  match x with
  | some a => if (Cast.cast a : Option β).isNone then some .cast else none
  | none => none

instance : Cast α α := ⟨some⟩

/-! ## From `bool` and `int32` -/

instance : Cast Bool Int := ⟨fun b => some (if b then 1 else 0)⟩
instance : Cast Bool Float := ⟨fun b => some (if b then 1 else 0)⟩
instance : Cast Bool String := ⟨fun b => some (if b then "true" else "false")⟩
instance : Cast Int Bool := ⟨fun v => some (v != 0)⟩
instance : Cast Int Float := ⟨fun v => some (Float.ofInt v)⟩
instance : Cast Int String := ⟨fun v => some (toString v)⟩

/-! ## From `string`

Each reads the text with spaces, tabs and line breaks trimmed, except a
date, which must be exactly `YYYY-MM-DD`. -/

private def lowerAscii (cs : List Char) : List Char := cs.map Char.toLower

private def trimmed (s : String) : List Char :=
  ((s.toList.dropWhile isTrimmed).reverse.dropWhile isTrimmed).reverse

/-- `true`, `t`, `false` or `f`, in any case. -/
instance : Cast String Bool where
  cast s :=
    match String.ofList (lowerAscii (trimmed s)) with
    | "true" | "t" => some true
    | "false" | "f" => some false
    | _ => none

/-- Decimal digits, one at least, as a number. -/
def digitsValue (cs : List Char) : Option Nat :=
  if cs.isEmpty || !cs.all Char.isDigit then none
  else some (cs.foldl (fun n c => 10 * n + (c.toNat - '0'.toNat)) 0)

/-- An optional sign: `true` for `-`. -/
def splitSign : List Char → Bool × List Char
  | '-' :: cs => (true, cs)
  | '+' :: cs => (false, cs)
  | cs => (false, cs)

/-- An optional sign and decimal digits, within the `int32` range. -/
instance : Cast String Int where
  cast s :=
    let (neg, cs) := splitSign (trimmed s)
    match digitsValue cs with
    | none => none
    | some n =>
      let v : Int := if neg then -(n : Int) else n
      if inInt32 v then some v else none

/-- A decimal number, `[+-]digits[.digits][e[+-]digits]` with a digit on
one side of the point, or `inf`, `infinity` or `nan` in any case, read to
the nearest double. A number too large or too small for a double, other
than zero, cannot be represented. -/
instance : Cast String Float where
  cast s :=
    let (neg, cs) := splitSign (trimmed s)
    let signed (x : Float) := if neg then -x else x
    match String.ofList (lowerAscii cs) with
    | "inf" | "infinity" => some (signed (1 / 0))
    | "nan" => some (0 / 0)
    | _ =>
      let (mant, rest) := cs.span (fun c => c != 'e' && c != 'E')
      let (whole, frac) := mant.span (· != '.')
      let frac := frac.drop 1
      let expo : Option Int :=
        match rest with
        | [] => some 0
        | _ :: es =>
          let (eneg, ed) := splitSign es
          (digitsValue ed).map fun n => if eneg then -(n : Int) else n
      let okMant := (mant.filter (· == '.')).length ≤ 1 &&
        (whole ++ frac).all Char.isDigit && !(whole ++ frac).isEmpty
      match okMant, expo with
      | true, some e =>
        let m := (whole ++ frac).foldl (fun n c => 10 * n + (c.toNat - '0'.toNat)) 0
        let e10 := e - frac.length
        let x := if e10 ≥ 0 then Float.ofScientific m false e10.toNat
          else Float.ofScientific m true e10.natAbs
        if m != 0 && (x == 0 || x.isInf) then none else some (signed x)
      | _, _ => none

/-- `YYYY-MM-DD`, a day the calendar has. -/
instance : Cast String Date where
  cast s :=
    match s.toList with
    | [y1, y2, y3, y4, '-', m1, m2, '-', d1, d2] =>
      match digitsValue [y1, y2, y3, y4], digitsValue [m1, m2], digitsValue [d1, d2] with
      | some y, some m, some d =>
        let days := daysFromCivil y m d
        if 1 ≤ m && m ≤ 12 && civilFromDays days == ((y : Int), (m : Int), (d : Int))
        then some ⟨days⟩ else none
      | _, _, _ => none
    | _ => none

/-! ## `float64` and its exact reading (design D16)

To `int32`, a whole number within the range. On the exact reading, an
`int32` or a `bool` reads exactly, and a number read from text reads
through `float64_exact`, as an input does. -/

instance : Cast Float Int := ⟨F64.int32?⟩
instance : Cast Rat Int := ⟨F64.int32?⟩
instance : Cast Bool Rat := ⟨fun b => some (if b then 1 else 0)⟩
instance : Cast Int Rat := ⟨fun v => some (v : Rat)⟩
noncomputable instance : Cast String Rat := ⟨fun s => (Cast.cast s : Option Float).map float64_exact⟩

/-! ## From `date` -/

private def pad (width : Nat) (n : Nat) : String :=
  let s := toString n
  String.ofList (List.replicate (width - s.length) '0') ++ s

/-- ISO 8601: `YYYY-MM-DD` for the years 0 to 9999, otherwise a sign and
six digits for the year, as `zutable` writes it. -/
def formatDate (d : Date) : String :=
  let (y, m, dd) := civilFromDays d.days
  let year := if 0 ≤ y && y ≤ 9999 then pad 4 y.toNat
    else (if y < 0 then "-" else "+") ++ pad 6 y.natAbs
  year ++ "-" ++ pad 2 m.toNat ++ "-" ++ pad 2 dd.toNat

instance : Cast Date String := ⟨fun d => some (formatDate d)⟩

end ZuProof.Zt
