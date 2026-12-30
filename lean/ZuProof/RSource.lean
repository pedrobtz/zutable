import ZuProof.Row
import ZuProof.Table

/-!
# Tables as R source

Prints a table as R source that base R reads back exactly with `parse()`:
the golden files (`tests/testthat/golden/`, `Golden.Write`) and the
counterexamples of tier 2 (design §5.5, `ZuProof.Sample`), which
`zuproof`'s R side reads with a reader that accepts these calls only.

A table is written column by column, each column a typed R vector:
`1L` and `NA_integer_` for `int32`, `TRUE` and `NA` for `bool`, string
literals with every byte outside printable ASCII escaped as `\u{...}`, and
`float64` as a whole number when it is one below `2^53` and otherwise as a
C99 hexadecimal literal (`0x1.8p+1`), which R reads without rounding.
A `date` column is `structure(c(...), class = "Date")` of its days since
1970-01-01, a base R `Date`.
-/

namespace ZuProof.RSource
open ZuProof

/-- A table ready to print. -/
structure GTable where
  columns : List Column
  rows : List (List Cell)

def encode [Row α] (t : Table α) : GTable :=
  { columns := Row.columns α, rows := t.map Row.cells }

/-- The table of row type `α` with `t`'s cells, when `t` has `α`'s schema:
the same column names and types, in order. -/
def decode (α : Type) [Row α] (t : GTable) : Except String (Table α) := do
  let want := (Row.columns α).map fun c => (c.name, c.ty.name)
  let got := t.columns.map fun c => (c.name, c.ty.name)
  if want != got then
    throw s!"the input's columns are {got}, the plan's {want}"
  t.rows.mapM fun cs =>
    match Row.ofCells cs with
    | some r => pure r
    | none => throw "a row's cells do not fit the plan's input"

private def hexDigit (n : Nat) : Char :=
  if n < 10 then Char.ofNat (48 + n) else Char.ofNat (87 + n)

/-- `n` in lowercase hexadecimal, at least `width` digits. -/
def hex (n : Nat) (width : Nat := 1) : String :=
  let rec go (fuel n : Nat) (acc : List Char) : List Char :=
    match fuel with
    | 0 => acc
    | fuel + 1 => if n == 0 then acc else go fuel (n / 16) (hexDigit (n % 16) :: acc)
  let ds := go 64 n []
  String.ofList (List.replicate (width - ds.length) '0' ++ ds)

/-- An R string literal for `s`: ASCII, with `\u{...}` escapes. -/
def rString (s : String) : String :=
  let esc (c : Char) : String :=
    match c with
    | '\\' => "\\\\"
    | '"' => "\\\""
    | '\n' => "\\n"
    | '\r' => "\\r"
    | '\t' => "\\t"
    | c =>
      if 0x20 ≤ c.toNat ∧ c.toNat < 0x7f then c.toString
      else if c.toNat ≤ 0xffff then "\\u{" ++ hex c.toNat 4 ++ "}"
      else "\\U{" ++ hex c.toNat 8 ++ "}"
  "\"" ++ String.join (s.toList.map esc) ++ "\""

/-- An R literal for a double, exact: a whole number below `2^53` in
decimal, anything else from its bits as a hexadecimal literal. -/
def rDouble (x : Float) : String :=
  let bits := x.toBits.toNat
  let neg := bits ≥ 2 ^ 63
  let sign := if neg then "-" else ""
  let e : Nat := (bits / 2 ^ 52) % 2 ^ 11
  let m : Nat := bits % 2 ^ 52
  if e == 0x7ff then
    if m == 0 then sign ++ "Inf" else "NaN"
  else if x.floor == x && x.abs < 9007199254740992.0 && !(neg && x == 0) then
    sign ++ toString x.abs.toUInt64.toNat
  else
    -- 13 hex digits of mantissa, trailing zeros dropped.
    let digits := (hex m 13).toList.reverse.dropWhile (· == '0') |>.reverse
    let frac := if digits.isEmpty then "" else "." ++ String.ofList digits
    let (lead, exp) : String × Int :=
      if e == 0 then ("0", -1022) else ("1", Int.ofNat e - 1023)
    let expStr := if exp < 0 then toString exp else "+" ++ toString exp
    sign ++ "0x" ++ lead ++ frac ++ "p" ++ expStr

def rInt (x : Int) : String := toString x ++ "L"

def rBool (b : Bool) : String := if b then "TRUE" else "FALSE"

/-- The R literal of a cell of a column of type `ty`. -/
def rCell (ty : Ty) : Cell → Except String String
  | .int32 v => if ty == .int32 then .ok (v.elim "NA_integer_" rInt) else .error "int32"
  | .float64 v => if ty == .float64 then .ok (v.elim "NA_real_" rDouble) else .error "float64"
  | .string v => if ty == .string then .ok (v.elim "NA_character_" rString) else .error "string"
  | .bool v => if ty == .bool then .ok (v.elim "NA" rBool) else .error "bool"
  | .date v => if ty == .date then .ok (v.elim "NA_real_" (toString ·.days)) else .error "date"

def rEmpty : Ty → String
  | .int32 => "integer(0)"
  | .float64 => "numeric(0)"
  | .string => "character(0)"
  | .bool => "logical(0)"
  | .date => "structure(numeric(0), class = \"Date\")"

/-- `c(...)` of one column, or the typed empty vector. -/
def rColumn (col : Column) (cells : List Cell) : Except String String := do
  if cells.isEmpty then return rEmpty col.ty
  let lits ← cells.mapM fun c =>
    (rCell col.ty c).mapError fun got =>
      s!"column {col.name} is {col.ty.name}, a cell is {got}"
  let v := "c(" ++ ", ".intercalate lits ++ ")"
  return if col.ty == .date then "structure(" ++ v ++ ", class = \"Date\")" else v

def indent (n : Nat) (s : String) : String :=
  String.ofList (List.replicate n ' ') ++ s

/-- The table as an R `list(types =, nullable =, columns =)`, indented. -/
def rTable (t : GTable) (n : Nat) : Except String String := do
  let k := t.columns.length
  for r in t.rows do
    if r.length != k then throw s!"a row has {r.length} cells, the schema {k}"
  let types := t.columns.map fun c => s!"{rString c.name} = {rString c.ty.name}"
  let nulls := t.columns.map fun c => s!"{rString c.name} = {rBool c.nullable}"
  let cols ← (List.range k).zip t.columns |>.mapM fun (i, c) => do
    let v ← rColumn c (t.rows.map fun r => r.getD i (.bool none))
    return indent (n + 4) s!"{rString c.name} = {v}"
  return "list(\n" ++
    indent (n + 2) ("types = c(" ++ ", ".intercalate types ++ "),\n") ++
    indent (n + 2) ("nullable = c(" ++ ", ".intercalate nulls ++ "),\n") ++
    indent (n + 2) ("columns = list(" ++
      (if cols.isEmpty then "" else "\n" ++ ",\n".intercalate cols ++ "\n" ++ indent (n + 2) "") ++
      ")\n") ++
    indent n ")"

end ZuProof.RSource
