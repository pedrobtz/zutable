import ZuProof.Types

/-!
# Strings and patterns

Strings are sequences of characters (code points); `nchar()`, `substr()`
and `like()`'s `_` count characters, not bytes. A missing operand gives a
missing result (D46).
-/

namespace ZuProof.Zt

/-- `nchar(x)`: the number of characters. -/
def nchar (x : Option String) : Option Int := do
  let s ← x
  pure s.length

/-- What `upper()` gives a character beyond ASCII: the platform's locale
decides (`zutable` D45), so the model leaves it unknown (design D33). It is
`opaque`, so a proof holds under every locale, with no axiom; its code, which
the goldens and Plausible run, leaves the character as it is. -/
opaque localeUpper : Char → Char := id

/-- What `lower()` gives a character beyond ASCII, as `localeUpper`. -/
opaque localeLower : Char → Char := id

/-- `upper()` of a character: an ASCII letter mapped, any other ASCII
character itself, the rest as the locale maps it. -/
def upperChar (c : Char) : Char :=
  if c.toNat < 128 then c.toUpper else localeUpper c

/-- `lower()` of a character, as `upperChar`. -/
def lowerChar (c : Char) : Char :=
  if c.toNat < 128 then c.toLower else localeLower c

/-- `upper(x)`: ASCII letters as `zutable` maps them in every locale, the
other characters through `localeUpper`. On an ASCII string it computes, so
`decide` evaluates it. -/
def upper (x : Option String) : Option String := do
  let s ← x
  pure (String.ofList (s.toList.map upperChar))

/-- `lower(x)`, as `upper`. -/
def lower (x : Option String) : Option String := do
  let s ← x
  pure (String.ofList (s.toList.map lowerChar))

/-- `substr(x, start, stop)`, R's: characters `start` to `stop`, counted
from 1; a `start` below 1 is 1, and `stop < start` gives `""`. -/
def substr (x : Option String) (start stop : Option Int) : Option String := do
  let s ← x
  let a ← start
  let b ← stop
  let a := max a 1
  if b < a then pure ""
  else pure (String.ofList ((s.toList.drop (a - 1).toNat).take (b - a + 1).toNat))

/-- `concat(x, ...)`, `paste0()`: `NA` when any part is `NA` (D46). -/
def concat (xs : List (Option String)) : Option String := do
  let parts ← xs.mapM id
  pure (String.join parts)

/-- The characters `trim()` removes: space, tab, carriage return, line
feed. -/
def isTrimmed (c : Char) : Bool :=
  c == ' ' || c == '\t' || c == '\r' || c == '\n'

/-- `trim(x)`: without spaces, tabs and line breaks at both ends. -/
def trim (x : Option String) : Option String := do
  let s ← x
  pure (String.ofList (((s.toList.dropWhile isTrimmed).reverse.dropWhile isTrimmed).reverse))

/-- SQL `LIKE` on characters: `%` any run, `_` one character, every other
character itself; no escape character. -/
def likeChars : List Char → List Char → Bool
  | [], [] => true
  | [], p :: ps => p == '%' && likeChars [] ps
  | _ :: _, [] => false
  | c :: cs, p :: ps =>
    if p == '%' then likeChars (c :: cs) ps || likeChars cs (p :: ps)
    else (p == '_' || p == c) && likeChars cs ps
termination_by cs ps => cs.length + ps.length

/-- `like(x, pattern)`. -/
def like (x p : Option String) : Option Bool := do
  let s ← x
  let q ← p
  pure (likeChars s.toList q.toList)

/-- `starts_with(x, prefix)`, `startsWith()`. -/
def startsWith (x p : Option String) : Option Bool := do
  let s ← x
  let q ← p
  pure (q.toList.isPrefixOf s.toList)

end ZuProof.Zt
