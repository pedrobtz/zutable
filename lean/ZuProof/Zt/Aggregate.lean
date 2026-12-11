import ZuProof.Types
import ZuProof.Float64

/-!
# Aggregates

SQL's null rules (`zutable` D46): an aggregate skips missing values and
gives `NA` over none; `count()` is never missing; `first()` and `last()`
take the first and last value, missing or not. Each takes the group's
values in row order.
-/

namespace ZuProof.Zt

/-- `count()`: the number of rows, never missing. -/
def count (g : List α) : Option Int :=
  some g.length

/-- `count(x)`: the values that are not missing. -/
def countValues (xs : List (Option τ)) : Option Int :=
  some (xs.filterMap id).length

/-- `count_distinct(x)`: the distinct values that are not missing. -/
def countDistinct [BEq τ] (xs : List (Option τ)) : Option Int :=
  some (xs.filterMap id).eraseDups.length

/-- `sum()` of `int32`: `float64` (`zutable` §7.2), over the values that
are not missing, `NA` over none. The sum is exact before it is rounded once
to `Float`; `zutable` adds doubles, which is the same while partial sums
stay below `2^53`, as they do for fewer than `2^22` rows. -/
def sumInt32 [F64 φ] (xs : List (Option Int)) : Option φ :=
  match xs.filterMap id with
  | [] => none
  | ys => some (F64.ofInt ys.sum)

/-- `mean()` of `int32`: `float64`, the exact sum over the count, rounded
once; R's `mean()` and DuckDB's `avg()` agree within the tolerance. -/
def meanInt32 [F64 φ] [Div φ] (xs : List (Option Int)) : Option φ :=
  match xs.filterMap id with
  | [] => none
  | ys => some (F64.ofInt ys.sum / F64.ofInt ys.length)

/-- `min(x)`: the least value; `FALSE` for `bool` if any is `FALSE`. -/
def min [LE τ] [∀ a b : τ, Decidable (a ≤ b)] (xs : List (Option τ)) : Option τ :=
  match xs.filterMap id with
  | [] => none
  | v :: vs => some (vs.foldl (fun m x => if x ≤ m then x else m) v)

/-- `max(x)`: the greatest value. -/
def max [LE τ] [∀ a b : τ, Decidable (a ≤ b)] (xs : List (Option τ)) : Option τ :=
  match xs.filterMap id with
  | [] => none
  | v :: vs => some (vs.foldl (fun m x => if m ≤ x then x else m) v)

/-- `first(x)`: the first value, missing or not; `NA` over no rows. -/
def first (xs : List (Option τ)) : Option τ :=
  match xs with
  | [] => none
  | x :: _ => x

/-- `last(x)`: the last value, missing or not; `NA` over no rows. -/
def last (xs : List (Option τ)) : Option τ :=
  match xs.getLast? with
  | none => none
  | some x => x

/-- `any(x)`: some value is `TRUE`; `NA` over no values. -/
def any (xs : List (Option Bool)) : Option Bool :=
  match xs.filterMap id with
  | [] => none
  | vs => some (vs.any id)

/-- `all(x)`: every value is `TRUE`; `NA` over no values. -/
def all (xs : List (Option Bool)) : Option Bool :=
  match xs.filterMap id with
  | [] => none
  | vs => some (vs.all id)

end ZuProof.Zt
