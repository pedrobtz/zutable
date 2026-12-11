import ZuProof.Float64
import ZuProof.Zt.Compare

/-!
# The vocabulary on `float64`

`zt_vocab`'s entries on `float64`, generic over a reading `φ` of it
(`ZuProof.F64`, design D16): at `Float` they compute what `zutable`
computes, at `Rat` they are the exact reading. A missing operand gives a
missing result (`zutable` D46); `NaN` is a value, not missing (D47).

An entry that also takes `int32` (`i + x`, `x == 1L`, `between(i, x, y)`)
has the definition of its `float64` signature, with the `int32` operand
widened by `widen`, as `zutable` widens it, exactly (`zutable` §4.3).

`sqrt`, `exp`, `log` and `^` are `Float`'s alone: their exact reading
needs the real numbers, so a claim that needs them is refused on the
exact reading and tested on `Float` (design D20).
-/

namespace ZuProof.Zt

/-- An `int32` operand of a `float64` signature, widened exactly. -/
def widen [F64 φ] (x : Option Int) : Option φ :=
  x.map F64.ofInt

/-- `x + y` on `float64`. -/
def addF [Add φ] (x y : Option φ) : Option φ := do
  let a ← x
  let b ← y
  pure (a + b)

/-- `x - y` on `float64`. -/
def subF [Sub φ] (x y : Option φ) : Option φ := do
  let a ← x
  let b ← y
  pure (a - b)

/-- `-x` on `float64`. -/
def negF [Neg φ] (x : Option φ) : Option φ :=
  x.map (- ·)

/-- `x * y` on `float64`. -/
def mulF [Mul φ] (x y : Option φ) : Option φ := do
  let a ← x
  let b ← y
  pure (a * b)

/-- `x / y` on `float64`: IEEE division on `Float` (a zero divisor gives
`Inf`, `-Inf` or `NaN`). -/
def divF [Div φ] (x y : Option φ) : Option φ := do
  let a ← x
  let b ← y
  pure (a / b)

/-- `x %/% y` on `float64`: `floor(x / y)` (`zutable` D48). -/
def intDivF [Div φ] [F64 φ] (x y : Option φ) : Option φ := do
  let a ← x
  let b ← y
  pure (F64.floor (a / b))

/-- `x %% y` on `float64`: `x - y * floor(x / y)` (`zutable` D48). -/
def modF [Sub φ] [Mul φ] [Div φ] [F64 φ] (x y : Option φ) : Option φ := do
  let a ← x
  let b ← y
  pure (a - b * F64.floor (a / b))

/-- R's `x ^ y` (`R_pow()`), which differs from C's `pow()` where an
operand is not finite or the base is zero: `1 ^ y` and `x ^ 0` are 1, `NaN`
included; `0 ^ y` is `Inf` for `y < 0`, whatever the zero's sign; a
negative base with an infinite exponent is `NaN`. -/
def rPow (x y : Float) : Float :=
  let inf : Float := 1 / 0
  if x == 1 || y == 0 then 1
  else if x == 0 then (if y > 0 then 0 else if y < 0 then inf else y)
  else if x.isFinite && y.isFinite then (if y == 2 then x * x else Float.pow x y)
  else if x.isNaN || y.isNaN then x + y
  else if !x.isFinite then
    if x > 0 then (if y < 0 then 0 else inf)
    else if y.isFinite && y.floor == y then
      (if y < 0 then 0 else if y - (y / 2).floor * 2 != 0 then x else -x)
    else 0 / 0
  else if x ≥ 0 then
    (if y > 0 then (if x ≥ 1 then inf else 0) else (if x < 1 then inf else 0))
  else 0 / 0

/-- `x ^ y` on `float64`: R's power. -/
def powF (x y : Option Float) : Option Float := do
  let a ← x
  let b ← y
  pure (rPow a b)

/-- `abs(x)` on `float64`. -/
def absF [F64 φ] (x : Option φ) : Option φ :=
  x.map F64.abs

/-- `sqrt(x)` on `float64`: `NaN` below zero. -/
def sqrtF (x : Option Float) : Option Float :=
  x.map Float.sqrt

/-- `exp(x)` on `float64`. -/
def expF (x : Option Float) : Option Float :=
  x.map Float.exp

/-- `log(x)` on `float64`: `-Inf` at zero, `NaN` below. -/
def logF (x : Option Float) : Option Float :=
  x.map Float.log

/-- `floor(x)` on `float64`. -/
def floorF [F64 φ] (x : Option φ) : Option φ :=
  x.map F64.floor

/-- `ceiling(x)` on `float64`. -/
def ceilingF [F64 φ] (x : Option φ) : Option φ :=
  x.map F64.ceil

/-- `round(x)` on `float64`: half to even. -/
def roundF [F64 φ] (x : Option φ) : Option φ :=
  x.map F64.roundEven

/-- `round(x, digits)` on `float64`, as R's. -/
def roundDigitsF [F64 φ] (x : Option φ) (d : Option Int) : Option φ := do
  let a ← x
  let k ← d
  pure (F64.roundDigits a k)

/-- `==` on `float64`: `NaN` equals `NaN`, `-0` equals `0` (D47). -/
def eqF [F64 φ] (x y : Option φ) : Option Bool := do
  let a ← x
  let b ← y
  pure (F64.eq a b)

/-- `!=` on `float64`. -/
def neF [F64 φ] (x y : Option φ) : Option Bool := do
  let a ← x
  let b ← y
  pure (!F64.eq a b)

/-- `<` on `float64`: `NaN` is above every number (D47). -/
def ltF [F64 φ] (x y : Option φ) : Option Bool := do
  let a ← x
  let b ← y
  pure (F64.lt a b)

/-- `<=` on `float64`. -/
def leF [F64 φ] (x y : Option φ) : Option Bool := do
  let a ← x
  let b ← y
  pure (F64.le a b)

/-- `>` on `float64`. -/
def gtF [F64 φ] (x y : Option φ) : Option Bool := do
  let a ← x
  let b ← y
  pure (F64.lt b a)

/-- `>=` on `float64`. -/
def geF [F64 φ] (x y : Option φ) : Option Bool := do
  let a ← x
  let b ← y
  pure (F64.le b a)

/-- `between(x, lo, hi)` on `float64`: `x >= lo & x <= hi`, three-valued. -/
def betweenF [F64 φ] (x lo hi : Option φ) : Option Bool :=
  and (geF x lo) (leF x hi)

/-- `x %in% set` on `float64`, for a set of constants without `NA`: `==`'s
equality, so `NaN` is in a set that holds `NaN`. -/
def isInF [F64 φ] (x : Option φ) (set : List φ) : Option Bool :=
  x.map fun a => set.any (F64.eq a)

/-- The values of `xs`, each once by `eq`, in order of first appearance. -/
def distinctBy (eq : φ → φ → Bool) (xs : List φ) : List φ :=
  xs.foldl (fun acc y => if acc.any (fun a => eq a y) then acc else acc ++ [y]) []

/-- `count_distinct(x)` on `float64`: distinct by `==`'s equality, so one
`NaN` and one zero at most. -/
def countDistinctF [F64 φ] (xs : List (Option φ)) : Option Int :=
  some (distinctBy F64.eq (xs.filterMap id)).length

/-- `sum(x)` on `float64`: over the values that are not missing, `NA` over
none. On `Float` the sum is opaque (`Float64.sum`, design D29): `zutable`
adds in R's `long double` where R has one, so no proof rests on how. -/
def sumF [F64 φ] (xs : List (Option φ)) : Option φ :=
  match xs.filterMap id with
  | [] => none
  | ys => some (F64.sum ys)

/-- `mean(x)` on `float64`: `NA` over no values. On `Float` opaque, as
`sumF` (R's `mean()` is not the sum over the count); on the exact reading,
the sum over the count. -/
def meanF [F64 φ] (xs : List (Option φ)) : Option φ :=
  match xs.filterMap id with
  | [] => none
  | ys => some (F64.mean ys)

/-- `min(x)` on `float64`: in `zutable`'s order, so `NaN` only when every
value is `NaN`. -/
def minF [F64 φ] (xs : List (Option φ)) : Option φ :=
  match xs.filterMap id with
  | [] => none
  | v :: vs => some (vs.foldl (fun m x => if F64.le x m then x else m) v)

/-- `max(x)` on `float64`: `NaN` when any value is `NaN`. -/
def maxF [F64 φ] (xs : List (Option φ)) : Option φ :=
  match xs.filterMap id with
  | [] => none
  | v :: vs => some (vs.foldl (fun m x => if F64.le m x then x else m) v)

/-- A `float64` grouping key on `Float`: equal for values `zutable`
groups together (`Float64.key`). -/
def key64 (x : Option Float) : Option UInt64 :=
  x.map Float64.key

end ZuProof.Zt
