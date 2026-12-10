import ZuProof.Types

/-!
# Rows as `zutable` sees them

A row is a Lean structure with one `Option` field per column (design
§5.1). `Row α` describes such a structure the way `zutable`'s schema does:
its columns, in order, with their types and nullability, and how to read a
row's cells and build a row from cells. The translator writes an instance
for every row structure it generates (design §5.2), so a table of any
generated type can be printed as R data and built from it: the golden
generator and the translator's Lean test do both.
-/

namespace ZuProof

/-- One cell: a value of one of the model's types, or `NA`. -/
inductive Cell where
  | int32 (v : Option Int)
  | float64 (v : Option Float)
  | string (v : Option String)
  | bool (v : Option Bool)
  | date (v : Option Date)

/-- A column of a schema, with `zutable`'s nullability. -/
structure Column where
  name : String
  ty : Ty
  nullable : Bool := true

/-- A row structure: its schema, its cells in the schema's order, and the
row with given cells (`none` when they do not fit the schema). -/
class Row (α : Type) where
  columns : List Column
  cells : α → List Cell
  ofCells : List Cell → Option α := fun _ => none

end ZuProof
