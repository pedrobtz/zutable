import ZuProof.Table
import ZuProof.SimpAttr

/-!
# `r()` nodes read whole columns (design §5.6, D18)

`zutable` evaluates `r(expr, type)` once per step on whole columns: the
columns `expr` names, of the step's input table, or of a group's rows when
the node is inside an aggregate's argument (its `zt_eval_r()`). So a
level-1 node, which the translator declares as an `axiom`, is a function
from those columns to the column it computes, not a function of a row:
`r(seq_along(v), int32)` gives 1, 2, 3 for three equal `v`.

A row reads the node's value by its position in the table (or group) the
node was evaluated on. R may compute one value for every row, which
`zutable` recycles, or one per row; any other count is an error in
`zutable`, which gives no result there, so a claim proven about the
query's exact result is not at stake (design §6).

The steps here are `project`, `filter` and `guard` given the row's
position, which is all an `r()` node adds to them.
-/

namespace ZuProof

/-- The value an `r()` node's column `out` gives row `i`: its only value
when it has one, which `zutable` recycles, else its `i`-th. -/
def rCell (out : List (Option β)) (i : Nat) : Option β :=
  match out with
  | [x] => x
  | _ => out.getD i none

/-- `select` with an `r()` node: `project`, each row given its position. -/
def projectIdx (f : Nat → α → β) (t : Table α) : Table β :=
  t.mapIdx f

/-- `where` with an `r()` node: `filter`, each row given its position. -/
def filterIdx (p : Nat → α → Option Bool) (t : Table α) : Table α :=
  (t.zipIdx.filter (fun x => p x.2 x.1 == some true)).map (·.1)

/-- A step's checks where they read an `r()` node: `guard`, each row given
its position. -/
def guardIdx (fails : Nat → α → Option Failure) (t : Table α) :
    Except Failure (Table α) :=
  match t.zipIdx.findSome? (fun x => fails x.2 x.1) with
  | none => .ok t
  | some f => .error f

attribute [zuproof] projectIdx

@[zuproof] theorem length_projectIdx (f : Nat → α → β) (t : Table α) :
    (projectIdx f t).length = t.length := by
  simp [projectIdx]

/-- A row of a filtered table is a row of the input whose predicate, at
its position, is `TRUE`. -/
@[zuproof] theorem mem_filterIdx {p : Nat → α → Option Bool} {t : Table α}
    {r : α} :
    r ∈ filterIdx p t ↔ ∃ i, ∃ h : i < t.length, t[i] = r ∧ p i r = some true := by
  simp only [filterIdx, List.mem_map, List.mem_filter, List.mem_zipIdx_iff_getElem?,
    beq_iff_eq]
  constructor
  · rintro ⟨⟨x, i⟩, ⟨hx, hp⟩, rfl⟩
    have hi : i < t.length := by
      rcases Nat.lt_or_ge i t.length with h | h
      · exact h
      · simp [List.getElem?_eq_none h] at hx
    refine ⟨i, hi, ?_, hp⟩
    simp only [List.getElem?_eq_getElem hi, Option.some.injEq] at hx
    exact hx
  · rintro ⟨i, hi, rfl, hp⟩
    exact ⟨(t[i], i), ⟨by simp [List.getElem?_eq_getElem hi], hp⟩, rfl⟩

end ZuProof
