import ZuProof.SimpAttr
import ZuProof.Table
import ZuProof.Zt

/-!
# Lemmas about the model

Proven once, by hand, so that the automatic script can close claims about
any plan built from these steps. Each is in the `zuproof` simp set.
-/

namespace ZuProof

attribute [zuproof] filter project aggregateAll Zt.eq Zt.ge Zt.count

variable {α β γ κ : Type}

/-- A row of a filtered table is a row of the input whose predicate is
`TRUE`. -/
@[zuproof] theorem mem_filter {p : α → Option Bool} {t : Table α} {r : α} :
    r ∈ filter p t ↔ r ∈ t ∧ p r = some true := by
  simp [filter]

@[zuproof] theorem length_project (f : α → β) (t : Table α) :
    (project f t).length = t.length := by
  simp [project]

@[zuproof] theorem length_aggregateAll (f : List α → β) (t : Table α) :
    (aggregateAll f t).length = 1 := by
  simp [aggregateAll]

section keys
variable [BEq κ] [LawfulBEq κ]

@[zuproof] theorem mem_firstKeys {l : List κ} {k : κ} :
    k ∈ firstKeys l ↔ k ∈ l := by
  induction l with
  | nil => simp [firstKeys]
  | cons x xs ih =>
    by_cases h : k = x
    · simp [firstKeys, h]
    · simp [firstKeys, ih, h]

/-- Each key appears once: what makes `!anyDuplicated(key)` provable. -/
@[zuproof] theorem nodup_firstKeys (l : List κ) : (firstKeys l).Nodup := by
  induction l with
  | nil => simp [firstKeys]
  | cons x xs ih =>
    simp only [firstKeys, List.nodup_cons, List.mem_filter]
    exact ⟨by simp, ih.filter _⟩

/-- A row is in its own group. -/
theorem mem_group_self {key : α → κ} {t : Table α} {r : α} (h : r ∈ t) :
    r ∈ group key t (key r) :=
  List.mem_filter.mpr ⟨h, by simp⟩

/-- A row's group is never empty: what makes `count() >= 1` provable.
For `grind`, which the script runs after `simp`. -/
theorem length_group_pos {key : α → κ} {t : Table α} {r : α}
    (h : r ∈ t) : 0 < (group key t (key r)).length :=
  List.length_pos_of_mem (mem_group_self h)

grind_pattern length_group_pos => r ∈ t, group key t (key r)

/-- The same after a `where`, which `simp` has turned into a row of the
input that passes the predicate. -/
theorem length_group_filter_pos {key : α → κ} {p : α → Bool} {t : Table α}
    {r : α} (h : r ∈ t) (hp : p r = true) :
    0 < (group key (t.filter p) (key r)).length :=
  length_group_pos (List.mem_filter.mpr ⟨h, hp⟩)

grind_pattern length_group_filter_pos => r ∈ t, group key (t.filter p) (key r)

omit [LawfulBEq κ] in
/-- A row of an aggregate comes from one key the input has, and its
group. -/
@[zuproof] theorem mem_aggregate {key : α → κ} {f : κ → List α → β}
    {t : Table α} {r : β} :
    r ∈ aggregate key f t ↔
      ∃ k, k ∈ firstKeys (t.map key) ∧ f k (group key t k) = r := by
  simp [aggregate]

omit [LawfulBEq κ] in
/-- A column of an aggregate, read off its keys and their groups. -/
@[zuproof] theorem map_aggregate {key : α → κ} {f : κ → List α → β}
    {g : β → γ} {t : Table α} :
    (aggregate key f t).map g =
      (firstKeys (t.map key)).map (fun k => g (f k (group key t k))) := by
  simp [aggregate]

end keys

end ZuProof
