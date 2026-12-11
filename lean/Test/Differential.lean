import ZuProof

/-!
# The differential test's inputs and `r()` cells (design §5.6, D21, D18)

The inputs of a translation's differential test are the edge grid of its
argument types, crossed, then random rows, `n` in all: a grid larger than
`n` is cut there. This file checks the count on both sides of the grid's
size (`limit - 1`, `limit`, `limit + 1`, with `float64 × int32`, 17 × 10 =
170 rows) and of `check()`'s 10000, and for a grid larger than the count
(four `float64`), that the grid comes first, and that the same seed draws
the same rows. It also
checks `ZuProof.rCell`, how a row reads a level-1 node's column: by
position, one value recycled. This file passes when it builds.
-/

namespace Test.Differential
open ZuProof ZuProof.Differential

/-- Rows equal cell by cell, `Float`s by their bits (`NaN` is not `==`
itself). -/
def cellKey : Cell → String
  | .float64 v => s!"f{v.map Float.toBits}"
  | .int32 v => s!"i{v}"
  | .string v => s!"s{v}"
  | .bool v => s!"b{v}"
  | .date v => s!"d{v.map (·.days)}"

def rowsKey (rows : List (List Cell)) : List (List String) :=
  rows.map (·.map cellKey)

def two : List Ty := [.float64, .int32]

#guard (edges .float64).length * (edges .int32).length = 170
#guard (inputs two 169 7).length = 169
#guard (inputs two 170 7).length = 170
#guard (inputs two 171 7).length = 171
#guard (inputs two 9999 7).length = 9999
#guard (inputs two 10000 7).length = 10000
#guard (inputs two 10001 7).length = 10001
#guard (inputs [.float64, .float64, .float64, .float64] 10000 7).length = 10000

-- The grid first, in order, last argument fastest; the rest random.
#guard rowsKey ((inputs two 171 7).take 170) =
  rowsKey ((List.range 170).map (gridRow (two.map edges)))
#guard rowsKey ((inputs two 171 7).take 2) =
  rowsKey [[.float64 none, .int32 none], [.float64 none, .int32 (some 0)]]

-- The same seed, the same rows; another seed, other random rows.
#guard rowsKey (inputs two 400 7) = rowsKey (inputs two 400 7)
#guard rowsKey (inputs two 400 7) != rowsKey (inputs two 400 8)

-- A level-1 node's column read by position, one value recycled, and no
-- value past its end.
#guard rCell [some 1, some 2, none] 1 = (some 2 : Option Int)
#guard rCell [some 1, some 2, none] 2 = (none : Option Int)
#guard rCell [some 1, some 2] 5 = (none : Option Int)
#guard rCell [some 7] 3 = (some 7 : Option Int)
#guard rCell ([] : List (Option Int)) 0 = none

end Test.Differential
