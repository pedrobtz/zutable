import ZuProof

/-!
# `sum()` and `mean()` on `Float` are opaque (design D29, issue #35)

`zutable` computes `sum()` and `mean()` as R does: in `long double` where
the platform has one, and `mean()` with a second pass over the residuals.
So no proof may rest on the model's own summation, which adds doubles in
row order: on `Float`, both are `opaque` functions of the values, whose
code (what the goldens run) is the row-order sum, and which the kernel
cannot unfold. What a proof may still use is where they are missing. The
exact reading over `Rat` (D16) keeps the formula. This file passes when it
builds.
-/

namespace Test.Aggregate
open ZuProof

/-- Missing exactly when there is no value: still provable on `Float`. -/
theorem isNone_meanF_sumF (xs : List (Option Float)) :
    (Zt.meanF xs).isNone = (Zt.sumF xs).isNone := by
  unfold Zt.meanF Zt.sumF
  split <;> simp

/-- The same for `int32`. -/
theorem isNone_meanInt32_sumInt32 (xs : List (Option Int)) :
    (Zt.meanInt32 xs : Option Float).isNone = (Zt.sumInt32 xs : Option Float).isNone := by
  unfold Zt.meanInt32 Zt.sumInt32
  split <;> simp

/-- On `Float`, `mean()` is not the sum over the count: the hand proof of
issue #35, which proved it of the row-order model, no longer goes through. -/
example : True := by
  fail_if_success
    have : ∀ zs : List (Option Float),
        Zt.meanF zs = Zt.divF (Zt.sumF zs) (Zt.widen (Zt.countValues zs)) := by
      intro zs
      unfold Zt.meanF Zt.divF Zt.sumF Zt.widen Zt.countValues
      cases h : zs.filterMap id with
      | nil => simp
      | cons y ys => simp
  trivial

/-- Nor is `mean()` of `int32` the exact sum over the count, rounded once. -/
example : True := by
  fail_if_success
    have : ∀ vs : List (Option Int), (Zt.meanInt32 vs : Option Float) =
        Zt.divF (Zt.sumInt32 vs) (Zt.widen (Zt.countValues vs)) := by
      intro vs
      unfold Zt.meanInt32 Zt.divF Zt.sumInt32 Zt.widen Zt.countValues
      cases h : vs.filterMap id with
      | nil => simp
      | cons y ys => simp
  trivial

/-- The kernel cannot compute a `Float` sum either, so `decide` proves
nothing about one. -/
example : True := by
  fail_if_success
    have : Zt.sumF [some (1 : Float), some 2] = some 3 := by decide
  trivial

example : True := by
  fail_if_success
    have : (Zt.sumInt32 [some 1, some 2] : Option Float) = some 3 := by decide
  trivial

/-- On the exact reading `mean()` is the sum over the count, as before. -/
theorem meanF_rat (zs : List (Option Rat)) :
    Zt.meanF zs = Zt.divF (Zt.sumF zs) (Zt.widen (Zt.countValues zs)) := by
  unfold Zt.meanF Zt.divF Zt.sumF Zt.widen Zt.countValues
  cases h : zs.filterMap id with
  | nil => simp
  | cons y ys => simp [F64.mean_rat, F64.sum_rat, F64.ofInt_rat]

/-- And of `int32`, the exact sum over the count. -/
theorem meanInt32_rat (vs : List (Option Int)) :
    (Zt.meanInt32 vs : Option Rat) =
      Zt.divF (Zt.sumInt32 vs) (Zt.widen (Zt.countValues vs)) := by
  unfold Zt.meanInt32 Zt.divF Zt.sumInt32 Zt.widen Zt.countValues
  cases h : vs.filterMap id with
  | nil => simp
  | cons y ys => simp [F64.meanInt_rat, F64.sumInt_rat, F64.ofInt_rat]

/- The code the goldens run is the row-order sum: `1e308 + 1e308`
overflows before `-1e308` is added, where R's `long double` does not. -/
/-- info: true -/
#guard_msgs in
#eval Zt.sumF [some (1e308 : Float), some 1e308, some (-1e308)] ==
  some (Float.ofScientific 1 false 400)

end Test.Aggregate
