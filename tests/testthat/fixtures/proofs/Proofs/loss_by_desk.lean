import Checks.loss_by_desk

/-!
# Hand proofs about `loss_by_desk` (design §1, roadmap Stage 7)

The risk example's claim that no desk is `NA`, which zuproof's automatic
script does not prove. `check(loss_by_desk, ..., lean = <this directory>)`
declares the claim's statement as `loss_by_desk.Claim.«no desk is NA»`, and
checks that the theorem below proves it as generated now.
-/

namespace loss_by_desk

/-- `where desk != "XVA"` keeps a row only when the comparison is `TRUE`,
and `NA != "XVA"` is `NA`: no group, and so no result row, has an `NA`
desk. -/
theorem Proof.«no desk is NA» : Claim.«no desk is NA» := by
  intro t1 r hr
  simp only [query, step2, step3, ZuProof.mem_aggregate, ZuProof.mem_firstKeys,
    List.mem_map, ZuProof.mem_filter] at hr
  obtain ⟨k, ⟨r0, ⟨_, hne⟩, rfl⟩, rfl⟩ := hr
  cases h : r0.desk with
  | none => simp [h, ZuProof.Zt.ne] at hne
  | some d => simp [ZuProof.Zt.not, ZuProof.Zt.isNa]

end loss_by_desk
