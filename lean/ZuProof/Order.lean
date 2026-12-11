import ZuProof.Types
import ZuProof.Float64

/-!
# The order of `order`

`zutable` sorts by each key in turn (its §5.3): `NA` last in either
direction, `desc()` reversing the rest; `NaN` above every number, `-0`
tied with `0` (its D47); strings by their bytes, which for UTF-8 is the
order of code points, Lean's own `String` order (its D45); `FALSE` before
`TRUE`; dates by their days. Ties keep input order (`ZuProof.sort` is
stable).
-/

namespace ZuProof

/-- A type `order` sorts by: `lt a b` when `a` comes before `b`. -/
class SortKey (τ : Type) where
  lt : τ → τ → Bool

instance : SortKey Int := ⟨fun a b => decide (a < b)⟩
instance : SortKey Bool := ⟨fun a b => !a && b⟩
instance : SortKey String := ⟨fun a b => decide (a < b)⟩
instance : SortKey Date := ⟨fun a b => decide (a.days < b.days)⟩
/-- `zutable`'s `<` on `float64` (D47): `NaN` above every number. -/
instance : SortKey Float := ⟨F64.lt⟩
instance : SortKey Rat := ⟨F64.lt⟩

/-- One key's order of two rows' values: `NA` last, in either direction. -/
def keyCmp [SortKey τ] (desc : Bool) : Option τ → Option τ → Ordering
  | none, none => .eq
  | none, some _ => .gt
  | some _, none => .lt
  | some a, some b =>
    let c := if SortKey.lt a b then Ordering.lt
      else if SortKey.lt b a then .gt else .eq
    if desc then c.swap else c

/-- Several keys: the first that does not tie decides. -/
def lex : List Ordering → Ordering
  | [] => .eq
  | o :: os => if o == .eq then lex os else o

end ZuProof
