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

/-! ## `distinct`, `order` and `limit` (`zutable` §5.3)

Clauses that run after `select` and `having`, in that order. -/

/-- `distinct = TRUE`: the first row of each value of `key`, in input
order. The translator's key is every column of the row, a `float64` as
`Zt.key64`: `zutable` compares rows as `identical()` compares values, so
`NaN` equals `NaN`, `-0` equals `0` and `NA` only `NA`. -/
def distinct [BEq κ] (key : α → κ) : Table α → Table α
  | [] => []
  | r :: rs => r :: (distinct key rs).filter fun s => !(key s == key r)

/-- `order`: the rows by `cmp` of their keys, stable, so rows whose keys
tie keep their input order (`zutable` §8.4). The translator's `cmp` is
`ZuProof.lex` of one `ZuProof.keyCmp` per key. -/
def sort (key : α → κ) (cmp : κ → κ → Ordering) (t : Table α) : Table α :=
  t.mergeSort fun a b => cmp (key a) (key b) != .gt

/-- `order` in a bracket whose `select` leaves out a column a key reads:
the key reads the select's input row and its result row, which `select`
pairs one to one (`zutable` §5.3), and the result rows are sorted. -/
def sortZip (key : α → β → κ) (cmp : κ → κ → Ordering) (u : Table α)
    (t : Table β) : Table β :=
  ((u.zip t).mergeSort fun a b => cmp (key a.1 a.2) (key b.1 b.2) != .gt).map
    Prod.snd

/-- `limit = n`: the first `n` rows. -/
def limit (n : Nat) (t : Table α) : Table α :=
  t.take n

/-- `limit = Inf`: every row. -/
def limitAll (t : Table α) : Table α :=
  t

/-! ## `join()` (`zutable` §10, D54)

Equi-joins of two tables on key columns. A key is an `Option` of the
key columns: `none` matches nothing, which is how the translator writes a
row with a missing key under `na_equal = FALSE`; under `na_equal = TRUE`
every row's key is `some` of its key columns, `NA` equal to `NA`. Pairs
come in `x`'s order, then `y`'s within a row of `x`. -/

/-- Whether two rows' keys match. -/
def keyMatch [BEq κ] : Option κ → Option κ → Bool
  | some a, some b => a == b
  | _, _ => false

/-- `join()`'s `multiple`: which of the rows a row matches it pairs with. -/
inductive Multiple where
  | all
  | first
  | last
  /-- Every match, and `zutable_multiple_error` when there are several
  (`guardMultiple`); the exact result pairs them all. -/
  | error
  deriving Repr, DecidableEq, Inhabited

/-- The matches a row pairs with under `m`. -/
def Multiple.pick (m : Multiple) (l : List β) : List β :=
  match m with
  | .first => l.take 1
  | .last => l.drop (l.length - 1)
  | _ => l

/-- The rows of `ys` the row `x` matches, in `ys`'s order. -/
def joinMatches [BEq κ] (kx : α → Option κ) (ky : β → Option κ) (x : α)
    (ys : List β) : List β :=
  ys.filter fun y => keyMatch (kx x) (ky y)

/-- `how = "inner"`: each row of `x` with each row of `y` it matches. -/
def joinInner [BEq κ] (m : Multiple) (kx : α → Option κ) (ky : β → Option κ)
    (f : α → β → γ) (xs : Table α) (ys : Table β) : Table γ :=
  xs.flatMap fun x => (m.pick (joinMatches kx ky x ys)).map (f x)

/-- `how = "left"`: the inner join, and a row of `x` that matches nothing
once, with `y`'s columns missing (`fx`). -/
def joinLeft [BEq κ] (m : Multiple) (kx : α → Option κ) (ky : β → Option κ)
    (f : α → β → γ) (fx : α → γ) (xs : Table α) (ys : Table β) : Table γ :=
  xs.flatMap fun x =>
    match m.pick (joinMatches kx ky x ys) with
    | [] => [fx x]
    | ms => ms.map (f x)

/-- `how = "right"`: the left join of `y` with `x` (`zutable` D54): rows in
`y`'s order, `multiple` per row of `y`, a row of `y` that matches nothing
with `x`'s columns missing but its keys (`fy`). -/
def joinRight [BEq κ] (m : Multiple) (kx : α → Option κ) (ky : β → Option κ)
    (f : α → β → γ) (fy : β → γ) (xs : Table α) (ys : Table β) : Table γ :=
  ys.flatMap fun y =>
    match m.pick (joinMatches ky kx y xs) with
    | [] => [fy y]
    | ms => ms.map fun x => f x y

/-- `how = "full"`: the left join, then the rows of `y` no pair has, in
`y`'s order (`zutable` D54). A row of `y` is told by its position: under
`multiple = "first"` or `"last"`, a row a row of `x` matched but did not
pick is one no pair has. -/
def joinFull [BEq κ] (m : Multiple) (kx : α → Option κ) (ky : β → Option κ)
    (f : α → β → γ) (fx : α → γ) (fy : β → γ) (xs : Table α) (ys : Table β) :
    Table γ :=
  let iys := ys.zipIdx
  let picked := xs.map fun x =>
    (x, m.pick (iys.filter fun p => keyMatch (kx x) (ky p.1)))
  let used := picked.flatMap fun p => p.2.map Prod.snd
  (picked.flatMap fun p =>
      match p.2 with
      | [] => [fx p.1]
      | ms => ms.map fun q => f p.1 q.1) ++
    (iys.filter fun p => !used.contains p.2).map fun p => fy p.1

/-- `how = "semi"`: the rows of `x` that match a row of `y`. -/
def joinSemi [BEq κ] (kx : α → Option κ) (ky : β → Option κ) (xs : Table α)
    (ys : Table β) : Table α :=
  xs.filter fun x => !(joinMatches kx ky x ys).isEmpty

/-- `how = "anti"`: the rows of `x` that match no row of `y`. -/
def joinAnti [BEq κ] (kx : α → Option κ) (ky : β → Option κ) (xs : Table α)
    (ys : Table β) : Table α :=
  xs.filter fun x => (joinMatches kx ky x ys).isEmpty

/-- The check of `multiple = "error"`: `zutable` raises
`zutable_multiple_error` when a row of `xs` matches several rows of `ys`
(of `y` several of `x` for a right join, which swaps them). -/
def guardMultiple [BEq κ] (kx : α → Option κ) (ky : β → Option κ)
    (xs : Table α) (ys : Table β) : Except Failure Unit :=
  if xs.any fun x => 1 < (joinMatches kx ky x ys).length then .error .multiple
  else .ok ()

/-! ## Rows as `identical()` compares them

`same()` claims that two queries give the same rows (design §5.4): the
same values in the same order, compared as R's `identical()` compares
vectors. -/

/-- A value as `identical()` compares it: a `float64` by `Zt.key64`, every
`NaN` alike and `-0` as `0`, `NA` apart; on the exact reading, the
rational. -/
inductive Key where
  | int32 (v : Option Int)
  | float64 (v : Option UInt64)
  | exact (v : Option Rat)
  | string (v : Option String)
  | bool (v : Option Bool)
  | date (v : Option Date)
  deriving DecidableEq

end ZuProof
