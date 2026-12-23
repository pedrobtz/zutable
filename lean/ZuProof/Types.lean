/-!
# zutable's types in the model

`zutable`'s design document (its §4.1, §7.2) decides what each type means;
this file follows it (design D4): `int32`, `float64`, `string`, `bool` and
`date`.

- `int32` is `Int`. R's `NA_integer_` takes the bit pattern of `-2^31`, so
  `zutable`'s `int32` holds `-2147483647 .. 2147483647`, symmetric.
- `float64` is Lean's `Float` (design D8); goldens compare it with a
  tolerance (design §7).
- `string` is `String`, compared by bytes (`zutable` D45).
- `bool` is `Bool`.
- `date` is `Date`, days since 1970-01-01 in the proleptic Gregorian
  calendar, as R's `Date` and DuckDB's `DATE` count them. A type of its
  own, not `Int`, so a vocabulary function can tell a date from an `int32`.
  `zutable` holds the dates within `2^31 - 2` days of the epoch (its D66):
  a computed date outside them is a value error, checked per step with
  `dateFail`.

Every column value is an `Option`: `none` is `NA` (design §5.1).
-/

namespace ZuProof

/-- The `zutable` types the model knows, by `zutable`'s names. -/
inductive Ty where
  | int32
  | float64
  | string
  | bool
  | date
  deriving Repr, DecidableEq, Inhabited

/-- `zutable`'s name for the type, as its schema prints it. -/
def Ty.name : Ty → String
  | .int32 => "int32"
  | .float64 => "float64"
  | .string => "string"
  | .bool => "bool"
  | .date => "date"

/-- The largest `int32` value `zutable` holds. -/
def int32Max : Int := 2147483647

/-- The smallest: `-2^31` is R's `NA_integer_`, so the range is symmetric. -/
def int32Min : Int := -2147483647

/-- A value `zutable`'s `int32` holds. -/
def inInt32 (v : Int) : Bool := int32Min ≤ v && v ≤ int32Max

/-- The latest date `zutable` holds, in days since 1970-01-01 (`zutable`
D66): DuckDB reads `2^31 - 1` days as infinity. -/
def dateMax : Int := 2147483646

/-- The earliest: the range is symmetric. -/
def dateMin : Int := -2147483646

/-- A day count `zutable`'s `date` holds. -/
def inDate (v : Int) : Bool := dateMin ≤ v && v ≤ dateMax

/-- A date: days since 1970-01-01. -/
structure Date where
  days : Int
  deriving Repr, DecidableEq, Inhabited, Hashable

instance : LT Date := ⟨fun a b => a.days < b.days⟩
instance : LE Date := ⟨fun a b => a.days ≤ b.days⟩
instance (a b : Date) : Decidable (a < b) := inferInstanceAs (Decidable (a.days < b.days))
instance (a b : Date) : Decidable (a ≤ b) := inferInstanceAs (Decidable (a.days ≤ b.days))

/-- Why `zutable` gives a step no result: it raises `zutable_value_error`,
or a join's `zutable_multiple_error`. The model computes exact values and
checks each step for these (design §5.1, §6). -/
inductive Failure where
  /-- An `int32` result outside `int32Min .. int32Max`. -/
  | int32Overflow
  /-- A computed date outside `dateMin .. dateMax`. -/
  | dateRange
  /-- A `cast()` whose value the target type cannot represent. -/
  | cast
  /-- A `join()` with `multiple = "error"` whose row matches several rows
  of the other table: `zutable_multiple_error`. -/
  | multiple
  deriving Repr, DecidableEq, Inhabited

/-- The failure's name, as the golden files write it. -/
def Failure.name : Failure → String
  | .int32Overflow => "int32_overflow"
  | .dateRange => "date_range"
  | .cast => "cast"
  | .multiple => "multiple"

end ZuProof
