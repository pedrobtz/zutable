import ZuProof
import Golden.Gen.Core
import Plausible

/-!
# The spike's claims (roadmap Stage 1)

Claims about the Stage 1 test plans, as the translator writes them
(`Golden/Gen/Core.lean`, roadmap Stage 3), stated as Stage 4 will state them
(design §5.4, D15: a row-level claim holds when its predicate is
`some true`). Each known-true claim is closed by `zuproof_auto`, the
automatic script, and nothing else; the known-false claim is not, and
Plausible finds its counterexample. This file passes when it builds.
-/

namespace Test.Spike
open ZuProof Golden.Gen.Core

/-! ## Known true: the automatic script proves them -/

/-- `all(v >= 1L)` after `x[v >= 1L]`: a row-level claim on a filter. -/
theorem filter_ge_all_v_ge_1 :
    ∀ t, ∀ r ∈ filter_ge.query t, Zt.ge r.v (some 1) = some true := by
  zuproof_auto [filter_ge.query]

/-- `!anyDuplicated(g)` after `by = g`: one row per key. -/
theorem sum_count_by_g_one_row_per_g :
    ∀ t, ((sum_count_by_g.query t).map (·.g)).Nodup := by
  zuproof_auto [sum_count_by_g.query]

/-- The same key claim with a `where` before the `by`. -/
theorem filter_sum_count_by_g_one_row_per_g :
    ∀ t, ((filter_sum_count_by_g.query t).map (·.g)).Nodup := by
  zuproof_auto [filter_sum_count_by_g.query]

/-- `!anyDuplicated(v)` after `by = v`, an `int32` key with `NA`. -/
theorem sum_by_v_one_row_per_v :
    ∀ t, ((sum_by_v.query t).map (·.v)).Nodup := by
  zuproof_auto [sum_by_v.query]

/-- `all(n >= 1L)` after `by = g`: no group is empty. -/
theorem sum_count_by_g_all_n_ge_1 :
    ∀ t, ∀ r ∈ sum_count_by_g.query t, Zt.ge r.n (some 1) = some true := by
  zuproof_auto [sum_count_by_g.query]

/-- `all(n >= 1L)` with a `where` before the `by`. -/
theorem filter_sum_count_by_g_all_n_ge_1 :
    ∀ t, ∀ r ∈ filter_sum_count_by_g.query t, Zt.ge r.n (some 1) = some true := by
  zuproof_auto [filter_sum_count_by_g.query]

/-- `x[, .(v, key = g)]` keeps the row count. -/
theorem project_v_key_rows :
    ∀ t, (project_v_key.query t).length = t.length := by
  zuproof_auto [project_v_key.query]

/-- An aggregate without `by` gives one row, also on an empty table. -/
theorem sum_count_all_one_row :
    ∀ t, (sum_count_all.query t).length = 1 := by
  zuproof_auto [sum_count_all.query]

/-! ## Known false: the script fails, Plausible finds a counterexample -/

/-- `all(!is.na(s))` after `by = g`: false, because `sum()` over a group
whose `v` are all `NA` is `NA` (`zutable` D46). -/
def sumNeverNA (t : Table sum_count_by_g.Row1) : Bool :=
  (sum_count_by_g.query t).all fun r => r.s.isSome

/-- The automatic script does not prove the false claim. -/
example : True := by
  fail_if_success
    (have : ∀ t, sumNeverNA t = true := by zuproof_auto [sumNeverNA, sum_count_by_g.query])
  trivial

/-- It is false: one row whose `v` is `NA` is a counterexample. -/
theorem sumNeverNA_false : ¬ ∀ t, sumNeverNA t = true :=
  fun h => absurd (h [⟨some "a", none, none⟩]) (by decide)

deriving instance Plausible.Arbitrary for sum_count_by_g.Row1

instance : Plausible.Shrinkable sum_count_by_g.Row1 where
  shrink _ := []

/-- Plausible (tier 2, design §5.5) finds a counterexample: `plausible`
fails on the claim. -/
example : True := by
  fail_if_success
    (have : ∀ t : List sum_count_by_g.Row1, sumNeverNA t = true := by
      plausible (config := { randomSeed := some 20261210, quiet := true }))
  trivial

end Test.Spike
