import ZuProof.Types

/-!
# `float64` and its exact reading (design D8, D13, D16)

`zutable`'s `float64` is Lean's `Float`, which computes as R does: IEEE 754
doubles, with the C library's functions. In Lean v4.36.0 the kernel
evaluates `Float`'s arithmetic, so a claim can be proven on `Float` itself
when it does not look at values, but proofs about values are impractical.

So the model's `float64` vocabulary is written once, generic over a
*reading* of `float64`, `F64 φ`, and used twice:

- at `Float`, the query as `zutable` runs it, with `zutable`'s rules for
  `NaN` (`zutable` D47: a value, equal to itself and above every number),
  and R's rounding, power and floor division (`zutable` D48);
- at `Rat`, the exact reading (D13): the same formula over exact rationals,
  with no rounding, `NaN` or infinities. A query's `float64` inputs reach it
  through `float64_exact`, an unknown reading with no laws (D16).

The reading of division by zero over `Rat` is `0`, Lean's convention; the
exact reading is a formula, and what it leaves out (rounding, `NaN`, the
infinities, a zero divisor) tier 2 tests on `Float` (design §5.5, D20).
-/

namespace ZuProof

/-- How a proof reads a `float64` value as an exact rational (design D16):
an unknown reading with no laws. It is consistent, since `fun _ => 0`
satisfies it, and a proof that uses it holds for every reading of the
inputs. A reading with laws (`Float.ofInt n` read as `n`) would prove
`False`, because the kernel computes `Float`'s rounding (`Test.Float`). -/
axiom float64_exact : Float → Rat

/-- A reading of `zutable`'s `float64`: `Float`, as `zutable` computes, or
`Rat`, the exact reading. Arithmetic is `+ - * /` and unary `-` from Lean's
own classes; the rest is here. -/
class F64 (φ : Type) where
  /-- An `int32` as a `float64` (`zutable` widens it exactly). -/
  ofInt : Int → φ
  floor : φ → φ
  ceil : φ → φ
  /-- `round(x)`: half to even. -/
  roundEven : φ → φ
  /-- `round(x, digits)`, as R's. -/
  roundDigits : φ → Int → φ
  abs : φ → φ
  /-- `==`, `<` and `<=` in `zutable`'s order. -/
  eq : φ → φ → Bool
  lt : φ → φ → Bool
  le : φ → φ → Bool
  /-- `sum()` of values, none of them missing. -/
  sum : List φ → φ
  /-- `mean()` of values, none of them missing, at least one. -/
  mean : List φ → φ
  /-- `sum()` of `int32` values, none of them missing. -/
  sumInt : List Int → φ
  /-- `mean()` of `int32` values, none of them missing, at least one. -/
  meanInt : List Int → φ
  /-- The `int32` `cast(x, int32)` gives: a whole number within the range,
  else `none`. -/
  int32? : φ → Option Int

/-! ## `Float`: what `zutable` computes -/

namespace Float64

/-- Half to even, as R's `round(x)` and C's `nearbyint()`, keeping the
sign of a zero. -/
def roundEven (x : Float) : Float :=
  if !x.isFinite then x
  else
    let f := x.floor
    let d := x - f
    let r := if d < 0.5 then f
      else if d > 0.5 then f + 1
      else if (f / 2).floor * 2 == f then f else f + 1
    if r == 0 then x * 0 else r

/-- R's `R_pow_di(10., n)`: the power by squaring, so exact up to `10^22`. -/
def pow10 (n : Int) : Float := Id.run do
  let mut k := n.natAbs
  let mut x : Float := 10
  let mut xn : Float := 1
  for _ in [0:64] do
    if k == 0 then break
    if k % 2 == 1 then xn := xn * x
    k := k / 2
    if k != 0 then x := x * x
  return if n < 0 then 1 / xn else xn

/-- C's `logb(x)` for a finite `x` that is not zero: its binary exponent. -/
def logb (x : Float) : Float := Float.ofInt ((Float.frExp x).2 - 1)

/-- `round(x, digits)`, R's (`fround()`, R 4.0.0 and later): of the two
candidates `floor` and `ceiling` of `x` at `10^-digits`, the one closer to
`x`, and on a tie the one whose last digit is even. -/
def roundDigits (x : Float) (digits : Int) : Float :=
  if x.isNaN then x
  else if !x.isFinite || digits > 323 || x == 0 then x
  else if digits < -308 then 0
  else if digits == 0 then roundEven x
  else
    let sgn : Float := if x < 0 then -1 else 1
    let ax := if x < 0 then -x else x
    let l10x := 0.30102999566398119521 * (0.5 + logb ax)
    if l10x + Float.ofInt digits > 15 then sgn * ax
    else
      let p10 := pow10 digits
      let x10 := p10 * ax
      let i10 := x10.floor
      let xd := i10 / p10
      let xu := x10.ceil / p10
      let du := xu - ax
      let dd := ax - xd
      let odd := i10 - (i10 / 2).floor * 2 == 1
      sgn * (if du < dd || (du == dd && odd) then xu else xd)

/-- `zutable`'s `==` (D47): `NaN` equals `NaN` and no number; `-0` equals
`0`. -/
def eq (a b : Float) : Bool :=
  if a.isNaN || b.isNaN then a.isNaN && b.isNaN else a == b

/-- `zutable`'s `<` (D47): `NaN` is above every number. -/
def lt (a b : Float) : Bool :=
  if a.isNaN then false else if b.isNaN then true else a < b

/-- `zutable`'s `<=`. -/
def le (a b : Float) : Bool :=
  if b.isNaN then true else if a.isNaN then false else a ≤ b

/-- A whole number within the `int32` range, as `cast(x, int32)` takes. -/
def int32? (x : Float) : Option Int :=
  if x.isFinite && x.floor == x && x.abs ≤ 2147483647 then some x.toInt64.toInt
  else none

/-- A value as a grouping key: equal keys for values `zutable` groups
together (`-0` with `0`, every `NaN` with every other), so `Option UInt64`
has the equality `zutable`'s `by` and `anyDuplicated()` use. -/
def key (x : Float) : UInt64 :=
  if x.isNaN then 0x7ff8000000000000 else if x == 0 then 0 else x.toBits

/-! `sum()` and `mean()` as `zutable` computes them (design D29): R adds in
`long double` where the platform has one, and `mean()` corrects its first
quotient with a second pass over the residuals, so the result depends on the
platform and on the order of the values. Each is `opaque`, a function of the
values in row order that the kernel cannot unfold, so a proof holds for every
summation R could do, with no axiom. The code, which the goldens run and
which agrees with R within their tolerance, adds doubles in row order; the
exact reading over `Rat` keeps the formula. -/

/-- `sum()` of values. -/
opaque sum : List Float → Float := fun xs => xs.foldl (· + ·) 0

/-- `mean()` of values. -/
opaque mean : List Float → Float := fun xs =>
  xs.foldl (· + ·) 0 / Float.ofInt xs.length

/-- `sum()` of `int32` values: its code is the exact sum, rounded once. -/
opaque sumInt : List Int → Float := fun xs => Float.ofInt xs.sum

/-- `mean()` of `int32` values: its code is the exact sum over the count,
rounded once. -/
opaque meanInt : List Int → Float := fun xs =>
  Float.ofInt xs.sum / Float.ofInt xs.length

end Float64

instance : F64 Float where
  ofInt := Float.ofInt
  floor := Float.floor
  ceil := Float.ceil
  roundEven := Float64.roundEven
  roundDigits := Float64.roundDigits
  abs := Float.abs
  eq := Float64.eq
  lt := Float64.lt
  le := Float64.le
  sum := Float64.sum
  mean := Float64.mean
  sumInt := Float64.sumInt
  meanInt := Float64.meanInt
  int32? := Float64.int32?

/-! ## `Rat`: the exact reading -/

namespace Exact

/-- Half to even, exactly. -/
def roundEven (x : Rat) : Rat :=
  let f : Rat := (x.floor : Rat)
  let d := x - f
  if d < 1 / 2 then f
  else if d > 1 / 2 then f + 1
  else if x.floor % 2 = 0 then f else f + 1

/-- `round(x, digits)`, exactly: the nearest multiple of `10^-digits`,
ties to even. -/
def roundDigits (x : Rat) (digits : Int) : Rat :=
  let p : Rat := ((10 ^ digits.natAbs : Nat) : Rat)
  if digits ≥ 0 then roundEven (x * p) / p else roundEven (x / p) * p

end Exact

instance : F64 Rat where
  ofInt n := (n : Rat)
  floor x := (x.floor : Rat)
  ceil x := (x.ceil : Rat)
  roundEven := Exact.roundEven
  roundDigits := Exact.roundDigits
  abs x := if x < 0 then -x else x
  eq a b := decide (a = b)
  lt a b := decide (a < b)
  le a b := decide (a ≤ b)
  sum xs := xs.sum
  mean xs := xs.sum / ((xs.length : Int) : Rat)
  sumInt xs := ((xs.sum : Int) : Rat)
  meanInt xs := ((xs.sum : Int) : Rat) / ((xs.length : Int) : Rat)
  int32? x := if x.den = 1 ∧ inInt32 x.num then some x.num else none

end ZuProof
