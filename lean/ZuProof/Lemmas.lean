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
@[zuproof] theorem F64.mean_rat (xs : List Rat) :
    F64.mean xs = xs.sum / ((xs.length : Int) : Rat) := rfl
@[zuproof] theorem F64.sumInt_rat (xs : List Int) :
    (F64.sumInt xs : Rat) = ((xs.sum : Int) : Rat) := rfl
@[zuproof] theorem F64.meanInt_rat (xs : List Int) :
    (F64.meanInt xs : Rat) = ((xs.sum : Int) : Rat) / ((xs.length : Int) : Rat) := rfl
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

/-- `&` and `!` by their operands: a claim `all(!is.na(g))` after a join on
`g`, or `all(v > 0L & k > 0L)` after joining two filtered tables. -/
@[zuproof, grind =] theorem Zt.and_eq_some_true (x y : Option Bool) :
    Zt.and x y = some true ↔ x = some true ∧ y = some true := by
  rcases x with _ | _ | _ <;> rcases y with _ | _ | _ <;> simp [Zt.and]

@[zuproof, grind =] theorem Zt.not_eq_some_true (x : Option Bool) :
    Zt.not x = some true ↔ x = some false := by
  rcases x with _ | _ | _ <;> simp [Zt.not]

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

/-! ## `distinct`, `order`, `limit` and `join()` (Stage 6)

Each step keeps rows of its input, or pairs rows of its two inputs: what a
claim `all(p)` about its result needs. A sort keeps every row, so `simp`
rewrites through it; `limit`, `distinct` and a join keep some, so `grind`,
which the script runs after `simp`, takes a row of the result to the rows
it came from. -/

section steps

attribute [zuproof] limitAll

/- A `where` after a `select` reads the select's rows: pushed under the
map, so that two queries that filter before and after a select reach one
normal form (`same()`, design §5.4). -/
attribute [zuproof] List.filter_map

/-- A sort reorders its input: the same rows. -/
@[zuproof, grind =] theorem mem_sort {key : α → κ} {cmp : κ → κ → Ordering}
    {t : Table α} {r : α} : r ∈ sort key cmp t ↔ r ∈ t :=
  List.mem_mergeSort

/-- A sort by keys read from the select's input keeps rows of the
select's result. -/
theorem mem_of_mem_sortZip {key : α → β → κ} {cmp : κ → κ → Ordering}
    {u : Table α} {t : Table β} {r : β} (h : r ∈ sortZip key cmp u t) :
    r ∈ t := by
  simp only [sortZip, List.mem_map] at h
  obtain ⟨p, hp, rfl⟩ := h
  exact (List.of_mem_zip (List.mem_mergeSort.mp hp)).2

grind_pattern mem_of_mem_sortZip => r ∈ sortZip key cmp u t

/-- A row of a limit is a row of its input. -/
theorem mem_of_mem_limit {n : Nat} {t : Table α} {r : α} (h : r ∈ limit n t) :
    r ∈ t :=
  List.mem_of_mem_take h

grind_pattern mem_of_mem_limit => r ∈ limit n t

@[zuproof] theorem length_limit (n : Nat) (t : Table α) :
    (limit n t).length = min n t.length := by
  simp [limit]

/-- A row of `distinct` is a row of its input. -/
theorem mem_of_mem_distinct [BEq κ] {key : α → κ} {t : Table α} {r : α}
    (h : r ∈ distinct key t) : r ∈ t := by
  induction t with
  | nil => simp [distinct] at h
  | cons x xs ih =>
    simp only [distinct, List.mem_cons, List.mem_filter] at h
    rcases h with rfl | ⟨h, _⟩
    · exact List.mem_cons_self
    · exact List.mem_cons_of_mem _ (ih h)

grind_pattern mem_of_mem_distinct => r ∈ distinct key t

/-- `distinct`'s keys are each other's distinct: what makes
`!anyDuplicated()` of the columns it compares provable. -/
@[zuproof] theorem nodup_map_distinct [BEq κ] [LawfulBEq κ] (key : α → κ)
    (t : Table α) : ((distinct key t).map key).Nodup := by
  induction t with
  | nil => simp [distinct]
  | cons x xs ih =>
    simp only [distinct, List.map_cons, List.nodup_cons, List.mem_map,
      List.mem_filter]
    refine ⟨?_, ?_⟩
    · rintro ⟨s, ⟨_, hs⟩, he⟩
      simp [he] at hs
    · exact ih.sublist (List.filter_sublist.map key)

/-- Two keys match when both are a value, the same. -/
@[zuproof, grind =] theorem keyMatch_eq_true [BEq κ] [LawfulBEq κ] {a b : Option κ} :
    keyMatch a b = true ↔ ∃ v, a = some v ∧ b = some v := by
  cases a <;> cases b <;> simp [keyMatch]
  exact ⟨Eq.symm, Eq.symm⟩

/-- `is.na()` reads `isNone` and a key under `na_equal = FALSE` reads
`isSome`: one fact, for `grind`. -/
theorem isNone_eq_not_isSome {τ : Type} (o : Option τ) :
    o.isNone = !o.isSome := by
  cases o <;> rfl

grind_pattern isNone_eq_not_isSome => o.isNone

theorem mem_of_mem_pick {m : Multiple} {l : List β} {y : β}
    (h : y ∈ m.pick l) : y ∈ l := by
  cases m with
  | first => exact List.mem_of_mem_take h
  | last => exact List.mem_of_mem_drop h
  | _ => exact h

/-- A row of a semi join is a row of `x` with a match in `y`. -/
@[zuproof] theorem mem_joinSemi [BEq κ] {kx : α → Option κ}
    {ky : β → Option κ} {xs : Table α} {ys : Table β} {r : α} :
    r ∈ joinSemi kx ky xs ys ↔
      r ∈ xs ∧ ∃ y ∈ ys, keyMatch (kx r) (ky y) = true := by
  simp [joinSemi, joinMatches, List.filter_eq_nil_iff]

/-- A row of an anti join is a row of `x` with no match in `y`. -/
@[zuproof] theorem mem_joinAnti [BEq κ] {kx : α → Option κ}
    {ky : β → Option κ} {xs : Table α} {ys : Table β} {r : α} :
    r ∈ joinAnti kx ky xs ys ↔
      r ∈ xs ∧ ∀ y ∈ ys, keyMatch (kx r) (ky y) = false := by
  simp [joinAnti, joinMatches, List.isEmpty_iff, List.filter_eq_nil_iff]

/-- A row of an inner join pairs a row of `x` with one of `y` it matches. -/
theorem mem_joinInner [BEq κ] {m : Multiple} {kx : α → Option κ}
    {ky : β → Option κ} {f : α → β → γ} {xs : Table α} {ys : Table β} {r : γ}
    (h : r ∈ joinInner m kx ky f xs ys) :
    ∃ x ∈ xs, ∃ y ∈ ys, keyMatch (kx x) (ky y) = true ∧ r = f x y := by
  simp only [joinInner, List.mem_flatMap, List.mem_map] at h
  obtain ⟨x, hx, y, hy, rfl⟩ := h
  have hy' := mem_of_mem_pick hy
  simp only [joinMatches, List.mem_filter] at hy'
  exact ⟨x, hx, y, hy'.1, hy'.2, rfl⟩

grind_pattern mem_joinInner => r ∈ joinInner m kx ky f xs ys

/-- A row of a left join pairs a row of `x` with one of `y` it matches, or
is a row of `x` alone. -/
theorem mem_joinLeft [BEq κ] {m : Multiple} {kx : α → Option κ}
    {ky : β → Option κ} {f : α → β → γ} {fx : α → γ} {xs : Table α}
    {ys : Table β} {r : γ} (h : r ∈ joinLeft m kx ky f fx xs ys) :
    ∃ x ∈ xs, (∃ y ∈ ys, keyMatch (kx x) (ky y) = true ∧ r = f x y) ∨
      r = fx x := by
  simp only [joinLeft, List.mem_flatMap] at h
  obtain ⟨x, hx, h⟩ := h
  refine ⟨x, hx, ?_⟩
  split at h
  · simp at h
    exact Or.inr h
  · simp only [List.mem_map] at h
    obtain ⟨y, hy, rfl⟩ := h
    have hy' := mem_of_mem_pick (by assumption_mod_cast : y ∈ _)
    simp only [joinMatches, List.mem_filter] at hy'
    exact Or.inl ⟨y, hy'.1, hy'.2, rfl⟩

grind_pattern mem_joinLeft => r ∈ joinLeft m kx ky f fx xs ys

/-- A row of a right join pairs a row of `y` with one of `x` it matches,
or is a row of `y` alone. -/
theorem mem_joinRight [BEq κ] {m : Multiple} {kx : α → Option κ}
    {ky : β → Option κ} {f : α → β → γ} {fy : β → γ} {xs : Table α}
    {ys : Table β} {r : γ} (h : r ∈ joinRight m kx ky f fy xs ys) :
    ∃ y ∈ ys, (∃ x ∈ xs, keyMatch (ky y) (kx x) = true ∧ r = f x y) ∨
      r = fy y := by
  simp only [joinRight, List.mem_flatMap] at h
  obtain ⟨y, hy, h⟩ := h
  refine ⟨y, hy, ?_⟩
  split at h
  · simp at h
    exact Or.inr h
  · simp only [List.mem_map] at h
    obtain ⟨x, hx, rfl⟩ := h
    have hx' := mem_of_mem_pick (by assumption_mod_cast : x ∈ _)
    simp only [joinMatches, List.mem_filter] at hx'
    exact Or.inl ⟨x, hx'.1, hx'.2, rfl⟩

grind_pattern mem_joinRight => r ∈ joinRight m kx ky f fy xs ys

/-- A row of a full join is a pair, a row of `x` alone or a row of `y`
alone. -/
theorem mem_joinFull [BEq κ] {m : Multiple} {kx : α → Option κ}
    {ky : β → Option κ} {f : α → β → γ} {fx : α → γ} {fy : β → γ}
    {xs : Table α} {ys : Table β} {r : γ}
    (h : r ∈ joinFull m kx ky f fx fy xs ys) :
    (∃ x ∈ xs, (∃ y ∈ ys, keyMatch (kx x) (ky y) = true ∧ r = f x y) ∨
      r = fx x) ∨ ∃ y ∈ ys, r = fy y := by
  simp only [joinFull, List.mem_append, List.mem_flatMap, List.mem_map,
    List.mem_filter] at h
  rcases h with ⟨p, ⟨x, hx, rfl⟩, h⟩ | ⟨p, ⟨hp, _⟩, rfl⟩
  · refine Or.inl ⟨x, hx, ?_⟩
    split at h
    · simp at h
      exact Or.inr h
    · simp only [List.mem_map] at h
      obtain ⟨q, hq, rfl⟩ := h
      have hq' := mem_of_mem_pick (by assumption_mod_cast : q ∈ _)
      simp only [List.mem_filter] at hq'
      exact Or.inl ⟨q.1, (List.mem_zipIdx hq'.1).2.2 ▸ List.getElem_mem _, hq'.2, rfl⟩
  · exact Or.inr ⟨p.1, (List.mem_zipIdx hp).2.2 ▸ List.getElem_mem _, rfl⟩

grind_pattern mem_joinFull => r ∈ joinFull m kx ky f fx fy xs ys

end steps

/-! ## Where `run` gives a result

`same(q1, q2)` claims that `q2` gives a result wherever `q1` does (design
D25): `(run t).isOk = true → (Other1.run t).isOk = true`. A `run` is its
steps' checks bound in `Except`, each a `guard` or a `guardMultiple`, then
`pure` of the result, which `simp` writes as a `map`. These take
`isOk` through them, to whether every row passes its checks. -/

section run

variable {ε : Type}

@[zuproof] theorem isOk_eq_toBool (x : Except ε α) : x.isOk = x.toBool := rfl

@[zuproof] theorem toBool_pure (a : α) : (pure a : Except ε α).toBool = true :=
  rfl

@[zuproof] theorem toBool_map (f : α → β) (x : Except ε α) :
    (f <$> x).toBool = x.toBool := by
  cases x <;> rfl

/-- A check bound before a step that does not read its value. -/
@[zuproof] theorem toBool_bind_const (x : Except ε α) (y : Except ε β) :
    (x >>= fun _ => y).toBool = (x.toBool && y.toBool) := by
  cases x <;> rfl

/-- A step's checks pass when no row of its input fails one. -/
@[zuproof] theorem toBool_guard (fails : α → Option Failure) (t : Table α) :
    (guard fails t).toBool = t.all fun r => (fails r).isNone := by
  unfold guard
  cases h : t.findSome? fails with
  | none =>
    rw [List.findSome?_eq_none_iff] at h
    simp only [Except.toBool]
    symm
    simp only [List.all_eq_true]
    intro r hr
    simp [h r hr]
  | some e =>
    obtain ⟨r, hr, hf⟩ := List.exists_of_findSome?_eq_some h
    simp only [Except.toBool]
    symm
    simp only [List.all_eq_false]
    exact ⟨r, hr, by simp [hf]⟩

/-- `multiple = "error"` passes when no row matches several. -/
@[zuproof] theorem toBool_guardMultiple [BEq κ] (kx : α → Option κ)
    (ky : β → Option κ) (xs : Table α) (ys : Table β) :
    (guardMultiple kx ky xs ys).toBool =
      !(xs.any fun x => 1 < (joinMatches kx ky x ys).length) := by
  unfold guardMultiple
  cases xs.any (fun x => 1 < (joinMatches kx ky x ys).length) <;> rfl

/-- A row's checks pass when each of them does. -/
@[zuproof] theorem firstFail_isNone (fs : List (Option Failure)) :
    (firstFail fs).isNone = fs.all (·.isNone) := by
  induction fs with
  | nil => rfl
  | cons f fs ih => cases f <;> simp_all [firstFail, List.findSome?]

end run

end ZuProof
