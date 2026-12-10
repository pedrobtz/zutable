/-!
# Vocabulary

One definition per `zt_vocab` entry, named by the entry, with its `NA` rule
(`zutable` D46): a missing operand gives a missing result, and aggregates
skip missing values and give `NA` over none. Stage 1 has the entries its
spike plans use; Stage 2 adds the rest of the vocabulary on `bool`,
`int32`, `string` and `date`.
-/

namespace ZuProof.Zt

/-- `==`, for the types compared exactly (`int32`, `string` by bytes,
`bool`). -/
def eq [DecidableEq τ] (x y : Option τ) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a = b))

/-- `>=` on `int32`. -/
def ge (x y : Option Int) : Option Bool := do
  let a ← x
  let b ← y
  pure (decide (a ≥ b))

/-- `sum()` of `int32`: `float64` (`zutable` §7.2), over the values that
are not missing, `NA` over none. The sum is exact before it is rounded once
to `Float`; `zutable` adds doubles, which is the same while partial sums
stay below `2^53`, as they do for fewer than `2^22` rows. -/
def sumInt32 (xs : List (Option Int)) : Option Float :=
  match xs.filterMap id with
  | [] => none
  | ys => some (Float.ofInt ys.sum)

/-- `count()`: the number of rows, never missing. -/
def count (g : List α) : Option Int :=
  some g.length

end ZuProof.Zt
