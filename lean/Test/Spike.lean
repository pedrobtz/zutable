import ZuProof
import Golden.Core
import Plausible

/-!
# The spike's claims (roadmap Stage 1)

Claims about the Stage 1 test plans, stated as Stage 4 will state them
(design §5.4, D15: a row-level claim holds when its predicate is
`some true`). Each known-true claim is closed by `zuproof_auto`, the
automatic script, and nothing else; the known-false claim is not, and
Plausible finds its counterexample. This file passes when it builds.
-/

namespace Test.Spike
open ZuProof Golden.Core

/-! ## Known true: the automatic script proves them -/

/-- `all(v >= 1L)` after `x[v >= 1L]`: a row-level claim on a filter. -/
theorem filterGe_all_v_ge_1 :
    ∀ t, ∀ r ∈ filterGe t, Zt.ge r.v (some 1) = some true := by
  zuproof_auto [filterGe]

/-- `!anyDuplicated(g)` after `by = g`: one row per key. -/
theorem sumCountByG_one_row_per_g :
    ∀ t, ((sumCountByG t).map (·.g)).Nodup := by
  zuproof_auto [sumCountByG]

/-- The same key claim with a `where` before the `by`. -/
theorem filterSumCountByG_one_row_per_g :
    ∀ t, ((filterSumCountByG t).map (·.g)).Nodup := by
  zuproof_auto [filterSumCountByG, filterF, sumCountByG]

/-- `!anyDuplicated(v)` after `by = v`, an `int32` key with `NA`. -/
theorem sumByV_one_row_per_v :
    ∀ t, ((sumByV t).map (·.v)).Nodup := by
  zuproof_auto [sumByV]

/-- `all(n >= 1L)` after `by = g`: no group is empty. -/
theorem sumCountByG_all_n_ge_1 :
    ∀ t, ∀ r ∈ sumCountByG t, Zt.ge r.n (some 1) = some true := by
  zuproof_auto [sumCountByG]

/-- `all(n >= 1L)` with a `where` before the `by`. -/
theorem filterSumCountByG_all_n_ge_1 :
    ∀ t, ∀ r ∈ filterSumCountByG t, Zt.ge r.n (some 1) = some true := by
  zuproof_auto [filterSumCountByG, filterF, sumCountByG]

/-- `x[, .(v, key = g)]` keeps the row count. -/
theorem projectVKey_rows :
    ∀ t, (projectVKey t).length = t.length := by
  zuproof_auto [projectVKey]

/-- An aggregate without `by` gives one row, also on an empty table. -/
theorem sumCountAll_one_row :
    ∀ t, (sumCountAll t).length = 1 := by
  zuproof_auto [sumCountAll]

/-! ## Known false: the script fails, Plausible finds a counterexample -/

/-- `all(!is.na(s))` after `by = g`: false, because `sum()` over a group
whose `v` are all `NA` is `NA` (`zutable` D46). -/
def sumNeverNA (t : Table X) : Bool :=
  (sumCountByG t).all fun r => r.s.isSome

/-- The automatic script does not prove the false claim. -/
example : True := by
  fail_if_success
    (have : ∀ t, sumNeverNA t = true := by zuproof_auto [sumNeverNA, sumCountByG])
  trivial

/-- It is false: one row whose `v` is `NA` is a counterexample. -/
theorem sumNeverNA_false : ¬ ∀ t, sumNeverNA t = true :=
  fun h => absurd (h [⟨some "a", none, none⟩]) (by decide)

deriving instance Plausible.Arbitrary for X

instance : Plausible.Shrinkable X where
  shrink _ := []

instance : Repr X := inferInstance

/-- Plausible (tier 2, design §5.5) finds a counterexample: `plausible`
fails on the claim. -/
example : True := by
  fail_if_success
    (have : ∀ t : List X, sumNeverNA t = true := by
      plausible (config := { randomSeed := some 20261210, quiet := true }))
  trivial

end Test.Spike
