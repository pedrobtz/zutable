/-!
# zutable's types in the model

`zutable`'s design document (its §4.1, §7.2) decides what each type means;
this file follows it (design D4). Stage 1 covers `int32`, `float64`,
`string` and `bool`.

- `int32` is `Int`. R's `NA_integer_` takes the bit pattern of `-2^31`, so
  `zutable`'s `int32` holds `-2147483647 .. 2147483647`, symmetric.
- `float64` is Lean's `Float` (design D8); goldens compare it with a
  tolerance (design §7).
- `string` is `String`, compared by bytes (`zutable` D45).
- `bool` is `Bool`.

Every column value is an `Option`: `none` is `NA` (design §5.1).
-/

namespace ZuProof

/-- The `zutable` types the model knows, by `zutable`'s names. -/
inductive Ty where
  | int32
  | float64
  | string
  | bool
  deriving Repr, DecidableEq, Inhabited

/-- `zutable`'s name for the type, as its schema prints it. -/
def Ty.name : Ty → String
  | .int32 => "int32"
  | .float64 => "float64"
  | .string => "string"
  | .bool => "bool"

/-- The largest `int32` value `zutable` holds. -/
def int32Max : Int := 2147483647

/-- The smallest: `-2^31` is R's `NA_integer_`, so the range is symmetric. -/
def int32Min : Int := -2147483647

end ZuProof
