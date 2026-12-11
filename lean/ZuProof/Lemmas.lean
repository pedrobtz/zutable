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

/-- A `float64` key groups by `Zt.key64` of its value, and its column is
the value of the group's first row (`zutable` D47): whose key is the
group's. -/
theorem key64_first_group {h : α → Option Float} {t : Table α} {k : Option UInt64}
    (hk : k ∈ firstKeys (t.map (fun r => Zt.key64 (h r)))) :
    Zt.key64 (Zt.first ((group (fun r => Zt.key64 (h r)) t k).map h)) = k := by
  rw [mem_firstKeys] at hk
  obtain ⟨r, hr, rfl⟩ := List.mem_map.mp hk
  have hm := mem_group_self (key := fun r => Zt.key64 (h r)) hr
  generalize hg : group (fun r => Zt.key64 (h r)) t (Zt.key64 (h r)) = g at hm
  cases g with
  | nil => simp at hm
  | cons g0 gs =>
    have h0 : g0 ∈ group (fun r => Zt.key64 (h r)) t (Zt.key64 (h r)) := by
      rw [hg]; simp
    simp only [group, List.mem_filter, beq_iff_eq] at h0
    simp [Zt.first, h0.2]

/-- So a `float64` key column, read as keys, is the keys: what makes
`!anyDuplicated(x)` provable on `Float` for a `float64` key `x`. -/
@[zuproof] theorem map_key64_first {h : α → Option Float} {t : Table α} :
    (firstKeys (t.map (fun r => Zt.key64 (h r)))).map
      (fun k => Zt.key64 (Zt.first ((group (fun r => Zt.key64 (h r)) t k).map h))) =
    firstKeys (t.map (fun r => Zt.key64 (h r))) := by
  conv => rhs; rw [← List.map_id (firstKeys _)]
  exact List.map_congr_left (fun k hk => key64_first_group hk)

end keys

/-! ## `float64`'s exact reading (design D16)

On `Rat`, the reading's operations are `Rat`'s own, so `simp`, `omega`
and `grind` see exact arithmetic. -/

section exact

attribute [zuproof] Zt.widen Zt.addF Zt.subF Zt.mulF Zt.divF Zt.negF Zt.eqF
  Zt.neF Zt.ltF Zt.leF Zt.gtF Zt.geF Zt.betweenF Zt.absF Zt.floorF Zt.ceilingF
  Zt.isNa Zt.div

@[zuproof] theorem F64.ofInt_rat (n : Int) : (F64.ofInt n : Rat) = (n : Rat) := rfl
@[zuproof] theorem F64.eq_rat (a b : Rat) : F64.eq a b = decide (a = b) := rfl
@[zuproof] theorem F64.lt_rat (a b : Rat) : F64.lt a b = decide (a < b) := rfl
@[zuproof] theorem F64.le_rat (a b : Rat) : F64.le a b = decide (a ≤ b) := rfl
@[zuproof] theorem F64.sum_rat (xs : List Rat) : F64.sum xs = xs.sum := rfl
@[zuproof] theorem F64.floor_rat (a : Rat) : F64.floor a = (a.floor : Rat) := rfl
@[zuproof] theorem F64.ceil_rat (a : Rat) : F64.ceil a = (a.ceil : Rat) := rfl
@[zuproof] theorem F64.abs_rat (a : Rat) : F64.abs a = if a < 0 then -a else a := rfl

/-- `F64.abs`, `floor` and `ceil` on `Rat` unapplied, as a definition maps
them over an `Option` (`x.map F64.abs`, a `lean_as()` translation's, design
§5.6), where the applied lemmas do not reach. -/
@[zuproof] theorem F64.abs_rat_fun :
    (F64.abs : Rat → Rat) = fun a => if a < 0 then -a else a := rfl
@[zuproof] theorem F64.floor_rat_fun :
    (F64.floor : Rat → Rat) = fun a => (a.floor : Rat) := rfl
@[zuproof] theorem F64.ceil_rat_fun :
    (F64.ceil : Rat → Rat) = fun a => (a.ceil : Rat) := rfl

/-- Three-valued `|` is `TRUE` when one side is. -/
@[zuproof] theorem Zt.or_eq_some_true (x y : Option Bool) :
    Zt.or x y = some true ↔ x = some true ∨ y = some true := by
  rcases x with _ | _ | _ <;> rcases y with _ | _ | _ <;> simp [Zt.or]

/-- A list of rationals whose sum is negative has a negative element. -/
theorem sum_neg_mem (ys : List Rat) (h : ys.sum < 0) : ∃ v ∈ ys, v < 0 := by
  induction ys with
  | nil => simp at h
  | cons y ys ih =>
    simp only [List.sum_cons] at h
    by_cases hy : y < 0
    · exact ⟨y, by simp, hy⟩
    · obtain ⟨v, hv, hv0⟩ := ih (by grind)
      exact ⟨v, by simp [hv], hv0⟩

/-- A list of rationals whose sum is positive has a positive element. -/
theorem sum_pos_mem (ys : List Rat) (h : 0 < ys.sum) : ∃ v ∈ ys, 0 < v := by
  induction ys with
  | nil => simp at h
  | cons y ys ih =>
    simp only [List.sum_cons] at h
    by_cases hy : 0 < y
    · exact ⟨y, by simp, hy⟩
    · obtain ⟨v, hv, hv0⟩ := ih (by grind)
      exact ⟨v, by simp [hv], hv0⟩

/-- The sign of an exact `sum()`: missing, or of the sign of its values
when they share one; otherwise a value of the other sign is in the group.
For `grind`, which the script runs last: "a loss is never negative" when
each row's loss is not. -/
theorem sumF_sign (xs : List (Option Rat)) :
    Zt.sumF xs = none ∨ ∃ s, Zt.sumF xs = some s ∧
      (0 ≤ s ∨ ∃ x ∈ xs, ∃ v, x = some v ∧ v < 0) ∧
      (s ≤ 0 ∨ ∃ x ∈ xs, ∃ v, x = some v ∧ 0 < v) := by
  cases h : xs.filterMap id with
  | nil => exact Or.inl (by simp [Zt.sumF, h])
  | cons y ys =>
    have mem : ∀ v, v ∈ y :: ys → ∃ x ∈ xs, ∃ w, x = some w ∧ w = v := by
      intro v hv
      rw [← h, List.mem_filterMap] at hv
      obtain ⟨x, hx, hxv⟩ := hv
      exact ⟨x, hx, v, hxv, rfl⟩
    refine Or.inr ⟨F64.sum (y :: ys), by simp [Zt.sumF, h], ?_, ?_⟩
    · by_cases hs : 0 ≤ F64.sum (y :: ys)
      · exact Or.inl hs
      · obtain ⟨v, hv, hv0⟩ := sum_neg_mem _ (Rat.not_le.mp hs)
        obtain ⟨x, hx, w, rfl, rfl⟩ := mem v hv
        exact Or.inr ⟨_, hx, w, rfl, hv0⟩
    · by_cases hs : F64.sum (y :: ys) ≤ 0
      · exact Or.inl hs
      · obtain ⟨v, hv, hv0⟩ := sum_pos_mem _ (Rat.not_le.mp hs)
        obtain ⟨x, hx, w, rfl, rfl⟩ := mem v hv
        exact Or.inr ⟨_, hx, w, rfl, hv0⟩

grind_pattern sumF_sign => Zt.sumF xs

/-- An exact value the model reads with `bind` is missing or a value: for
`grind`, which then evaluates the bind on each. On `Rat` only: on
`Float`, whose values no claim the script proves looks at, the same case
split sends `grind` searching for minutes. -/
theorem bind_cases {β : Type} (x : Option Rat) (_f : Rat → Option β) :
    x = none ∨ ∃ a, x = some a := by
  cases x <;> simp

grind_pattern bind_cases => Option.bind x _f

/-- A comparison's value by its proposition, for `grind`, which does not
take `some (decide p) ≠ some true` to `¬p` itself: "a is never negative"
on `abs()`, or a `lean_as()` definition that maps one (design §5.6). -/
theorem some_decide_cases (p : Prop) [Decidable p] :
    (p ∧ some (decide p) = some true) ∨ (¬p ∧ some (decide p) = some false) := by
  by_cases h : p <;> simp [h]

grind_pattern some_decide_cases => some (decide p)

/-- `ifelse()` by its condition, for `grind`. -/
theorem ifelse_cases {τ : Type} (c : Option Bool) (y n : Option τ) :
    (c = some true ∧ Zt.ifelse c y n = y) ∨ (c = some false ∧ Zt.ifelse c y n = n) ∨
      (c = none ∧ Zt.ifelse c y n = none) := by
  rcases c with _ | _ | _ <;> simp [Zt.ifelse]

grind_pattern ifelse_cases => Zt.ifelse c y n

end exact

end ZuProof
