import ZuProof.Types

/-!
# Tables and plan steps

A table is a list of rows, and its order is part of its value, because
`zutable` defines the row order of every operation (`zutable` D22, §8.4).
A row is a Lean structure with one `Option` field per column, so a plan
reads as `fun r => r.desk`, as design §5.2 sketches.

Each plan step is one function, named after `zutable`'s plan node
(`filter`, `project`, `aggregate`). They are a specification, written to
be read next to `zutable`'s design and to be proven about, not to be fast.
-/

namespace ZuProof

/-- A table whose rows have type `α`; order is significant. -/
abbrev Table (α : Type) := List α

/-- `where`: keeps the rows whose predicate is `TRUE`, in input order.
`NA` is not `TRUE` (`zutable` §7.2). -/
def filter (p : α → Option Bool) (t : Table α) : Table α :=
  t.filter (fun r => p r == some true)

/-- `select` without aggregates: one output row per input row. -/
def project (f : α → β) (t : Table α) : Table β :=
  t.map f

/-- Distinct keys in order of first appearance. `none` is a key like any
other, so `NA` is one group (`zutable` §5.3). -/
def firstKeys [BEq κ] : List κ → List κ
  | [] => []
  | k :: ks => k :: (firstKeys ks).filter (fun x => !(x == k))

/-- The rows of `t` whose key is `k`, in input order. -/
def group [BEq κ] (key : α → κ) (t : Table α) (k : κ) : List α :=
  t.filter (fun r => key r == k)

/-- `select` with aggregates and `by`: one row per key, in order of first
appearance (`zutable` §8.4). `f` gets the key and its group's rows, and
puts the `by` columns first, as `zutable` does (§5.2). -/
def aggregate [BEq κ] (key : α → κ) (f : κ → List α → β) (t : Table α) :
    Table β :=
  (firstKeys (t.map key)).map fun k => f k (group key t k)

/-- `select` with aggregates and no `by`: one row, also for an empty
table, as in SQL. -/
def aggregateAll (f : List α → β) (t : Table α) : Table β :=
  [f t]

/-- `select` with aggregates, `by` and `having`: the rows of `aggregate`
whose groups pass `h`. `h` sees the group's result row and its input rows:
a name outside an aggregate reads the result, an aggregate's arguments
read the input rows (`zutable` D52, as amended by its #123). -/
def aggregateHaving [BEq κ] (key : α → κ) (f : κ → List α → β)
    (h : β → List α → Option Bool) (t : Table α) : Table β :=
  (firstKeys (t.map key)).filterMap fun k =>
    let g := group key t k
    let o := f k g
    if h o g == some true then some o else none

/-- `select` with aggregates, `having` and no `by`: the one row of
`aggregateAll`, kept when it passes `h`. -/
def aggregateAllHaving (f : List α → β) (h : β → List α → Option Bool)
    (t : Table α) : Table β :=
  let o := f t
  if h o t == some true then [o] else []

/-- The groups of `aggregate`, each key with its rows, in the same order:
what a step's checks evaluate an aggregate's group-level expressions on. -/
def groups [BEq κ] (key : α → κ) (t : Table α) : List (κ × List α) :=
  (firstKeys (t.map key)).map fun k => (k, group key t k)

/-- A step's checks: `zutable` raises a value error when one row the step
evaluates fails one (an `int32` result out of range, a `cast()` that cannot
represent its value), and the step has no result. The model's steps compute
exact values, so the checks are separate: `fails r` is the first failure on
row `r`, if any (design §5.1, §6). -/
def guard (fails : α → Option Failure) (t : Table α) : Except Failure (Table α) :=
  match t.findSome? fails with
  | none => .ok t
  | some f => .error f

/-- The first failure among a row's checks, if any. -/
def firstFail (fs : List (Option Failure)) : Option Failure := fs.findSome? id

end ZuProof
