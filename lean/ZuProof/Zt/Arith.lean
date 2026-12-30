import ZuProof.Types
import ZuProof.Float64

/-!
# Arithmetic and rounding

`zt_vocab`'s arithmetic on `int32` and `date` (`zutable` §7.2, D46, D48).
A missing operand gives a missing result. `int32` arithmetic is exact
here: `zutable` raises a value error when a result leaves the `int32`
range, and the model checks that per step with `int32Fail` and
`ZuProof.guard` (design §5.1, §6); a date outside `zutable`'s range is a
value error too, checked with `dateFail` (design D38). `float64` results are Lean's `Float`,
which computes them with the C library, as R does (design D8); `/` is
generic over the reading of `float64` (`ZuProof.F64`), so the exact
reading has it too (design D16).
-/

namespace ZuProof.Zt

/-- The `int32` check of one value: `some .int32Overflow` when it is
present and outside the range. -/
def int32Fail (x : Option Int) : Option Failure :=
  match x with
  | some v => if inInt32 v then none else some .int32Overflow
  | none => none

/-- The date check of one value: `some .dateRange` when it is present and
outside `zutable`'s range (its D66), which `date + int32`, `date - int32`
and `date_trunc()` can leave. -/
def dateFail (x : Option Date) : Option Failure :=
  match x with
  | some v => if inDate v.days then none else some .dateRange
  | none => none

/-- `x + y` on `int32`. -/
def add (x y : Option Int) : Option Int := do
  let a ← x
  let b ← y
  pure (a + b)

/-- `x - y` on `int32`. -/
def sub (x y : Option Int) : Option Int := do
  let a ← x
  let b ← y
  pure (a - b)

/-- `-x` on `int32`; the range is symmetric, so it never overflows. -/
def neg (x : Option Int) : Option Int := do
  let a ← x
  pure (-a)

/-- `x * y` on `int32`. -/
def mul (x y : Option Int) : Option Int := do
  let a ← x
  let b ← y
  pure (a * b)

/-- `x / y` on `int32`: always `float64`, as in R; a zero divisor gives
`Inf`, `-Inf` or `NaN` on `Float`. -/
def div [F64 φ] [Div φ] (x y : Option Int) : Option φ := do
  let a ← x
  let b ← y
  pure (F64.ofInt a / F64.ofInt b)

/-- `x %/% y` on `int32`: floor division; a zero divisor gives `NA`. -/
def intDiv (x y : Option Int) : Option Int := do
  let a ← x
  let b ← y
  if b = 0 then none else pure (a.fdiv b)

/-- `x %% y` on `int32`: the remainder with the divisor's sign; a zero
divisor gives `NA`. -/
def mod (x y : Option Int) : Option Int := do
  let a ← x
  let b ← y
  if b = 0 then none else pure (a.fmod b)

/-- `x ^ y` on `int32`: `float64`, R's power, which is C's `pow()` for
finite operands (`1^y` and `x^0` are 1, `0^y` is `Inf` for `y < 0`). -/
def pow (x y : Option Int) : Option Float := do
  let a ← x
  let b ← y
  pure (Float.pow (Float.ofInt a) (Float.ofInt b))

/-- `abs(x)` on `int32`; never overflows, the range being symmetric. -/
def abs (x : Option Int) : Option Int := do
  let a ← x
  pure (a.natAbs : Int)

/-- `sqrt(x)` of `int32`: `float64`, `NaN` below zero. -/
def sqrt (x : Option Int) : Option Float := do
  let a ← x
  pure (Float.sqrt (Float.ofInt a))

/-- `exp(x)` of `int32`: `float64`. -/
def exp (x : Option Int) : Option Float := do
  let a ← x
  pure (Float.exp (Float.ofInt a))

/-- `log(x)` of `int32`: the natural logarithm, `float64`; `-Inf` at zero,
`NaN` below. -/
def log (x : Option Int) : Option Float := do
  let a ← x
  pure (Float.log (Float.ofInt a))

/-- `floor(x)` of `int32`: `x`. -/
def floor (x : Option Int) : Option Int := x

/-- `ceiling(x)` of `int32`: `x`. -/
def ceiling (x : Option Int) : Option Int := x

/-- `round(x)` of `int32`: `x`. -/
def round (x : Option Int) : Option Int := x

/-- `n / q` rounded half to even, times `q`. -/
def roundHalfEven (n : Int) (q : Nat) : Int :=
  let f := n.fdiv q
  let r := n - f * q
  if 2 * r < q then f * q
  else if 2 * r > q then (f + 1) * q
  else if f % 2 = 0 then f * q else (f + 1) * q

/-- `round(x, digits)` of `int32`, as R's: `x` for `digits >= 0`, and
for `digits < 0` the nearest multiple of `10^-digits`, ties to even
(`round(15L, -1L)` is 20, `round(25L, -1L)` is 20). An `int32` result, so
checked like the other arithmetic. -/
def roundDigits (x d : Option Int) : Option Int := do
  let a ← x
  let k ← d
  if k ≥ 0 then pure a else pure (roundHalfEven a (10 ^ k.natAbs))

/-- `d + n` for a date and an `int32`: `n` days later. -/
def dateAdd (d : Option Date) (n : Option Int) : Option Date := do
  let a ← d
  let b ← n
  pure ⟨a.days + b⟩

/-- `n + d` for an `int32` and a date. -/
def intAddDate (n : Option Int) (d : Option Date) : Option Date :=
  dateAdd d n

/-- `d - n` for a date and an `int32`: `n` days earlier. -/
def dateSub (d : Option Date) (n : Option Int) : Option Date := do
  let a ← d
  let b ← n
  pure ⟨a.days - b⟩

/-- `d - e` for two dates: the days between them, an `int32`. -/
def dateDiff (d e : Option Date) : Option Int := do
  let a ← d
  let b ← e
  pure (a.days - b.days)

end ZuProof.Zt
