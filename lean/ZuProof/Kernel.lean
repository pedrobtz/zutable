import Lean.CoreM
import Lean.Util.CollectAxioms
import Lean.Util.Path

/-!
# What Lean's kernel says about a proof (design §5.7, D34 to D37)

`check()` takes every verdict on a proof from `zuproof_kernel`, the
executable whose `main` is `ZuProof.Kernel.main`, and none from a message a
Lean file prints: a user's file can redefine any command, `#print axioms`
included (#38). The executable imports the modules `check()` built, without
running any of their code (no initializer runs, no environment extension is
loaded), then answers requests, in order:

- `axioms <tag> <c>`: the axioms the theorem `c` rests on;
- `hand <tag> <proof> <claim> <exact>`: has the kernel add the theorem
  `claim := proof`, the user's proof checked against the claim's statement
  as generated now, and when that fails and `exact` is not `-`, the theorem
  `exact := proof`, the statement of its exact reading; then the axioms of
  the theorem it added;
- `lift <tag> <proof> <exact> <lift>`: has the kernel add `exact := proof`,
  then the conclusion of `lift`, whose one hypothesis is `exact`, as `lift`
  applied to it: a hand proof on the exact reading carried to every input
  of the query; then its axioms;
- `module <tag> <m>`: whether the environment imports the module `m`
  (`ok`, else `missing`), so that `check()` has `leanchecker` replay each
  module of the user's a proof rests on.

The axioms are `Lean.collectAxioms`'s. With no environment extension
loaded it walks every declaration the theorem reaches as the kernel holds
it, rather than the per-module summaries Lean v4.36.0 stores in each
`.olean`, which a module's own code can rewrite (#38).

Names travel as hex: a name is its string components, each the hex of its
UTF-8 bytes, joined by `.`, so no argument and no output line holds text a
user wrote. Each output line starts `#zuproof`: `axiom <tag> <key> <shown>`
(`key`, the name by `nameKey`; `shown`, the hex of the name as Lean prints
it), `message <tag> <text>` (hex: why the kernel refused), `end <tag>
<status>`, and `done`, last.
-/

namespace ZuProof.Kernel
open Lean

/-- A hex digit, lowercase. -/
def hexDigit (n : Nat) : Char :=
  if n < 10 then Char.ofNat (48 + n) else Char.ofNat (87 + n)

/-- The hex of a byte string, two digits per byte. -/
def hexOfBytes (b : ByteArray) : String :=
  b.foldl (init := "") fun s x => (s.push (hexDigit (x.toNat / 16))).push (hexDigit (x.toNat % 16))

/-- The hex of a string's UTF-8 bytes. -/
def hexOfString (s : String) : String :=
  hexOfBytes s.toUTF8

/-- A lowercase hex digit's value. -/
def hexValue? (c : Char) : Option Nat :=
  if '0' ≤ c ∧ c ≤ '9' then some (c.toNat - 48)
  else if 'a' ≤ c ∧ c ≤ 'f' then some (c.toNat - 87)
  else none

/-- The bytes of `cs`, hex digits two per byte, after `acc`. -/
def bytesOfHexList : List Char → ByteArray → Option ByteArray
  | [], acc => some acc
  | a :: b :: rest, acc => do
    let hi ← hexValue? a
    let lo ← hexValue? b
    bytesOfHexList rest (acc.push (UInt8.ofNat (hi * 16 + lo)))
  | [_], _ => none

/-- The bytes a string of hex digits writes, two per byte. -/
def bytesOfHex? (s : String) : Option ByteArray :=
  bytesOfHexList s.toList ByteArray.empty

/-- A name from its argument form: each string component the hex of its
UTF-8 bytes, joined by `.`. None for anything else: an empty component, an
odd or other digit, bytes that are not UTF-8. -/
def nameOfArg? (s : String) : Option Name :=
  (s.splitOn ".").foldlM (init := Name.anonymous) fun n part => do
    let c ← String.fromUTF8? (← bytesOfHex? part)
    if c.isEmpty then none else some (n.str c)

/-- How `check()` compares a name: per component, `s` and the hex of a
string, or `n` and a number, joined by `.`. Two names have one key only
when they are the same name. -/
def nameKey : Name → String
  | .anonymous => ""
  | .str p s => join (nameKey p) ("s" ++ hexOfString s)
  | .num p k => join (nameKey p) ("n" ++ toString k)
where
  join (a b : String) : String := if a.isEmpty then b else a ++ "." ++ b

/-- Prints one output line: `#zuproof` and `parts`. -/
def say (parts : List String) : IO Unit :=
  IO.println (" ".intercalate ("#zuproof" :: parts))

/-- The axioms the constant `c` rests on, by `Lean.collectAxioms`, in
the order `#print axioms` lists them. -/
def axiomsOf (env : Environment) (c : Name) : IO (Array Name) := do
  let (axs, _) ← (collectAxioms c : CoreM (Array Name)).toIO
    { fileName := "<zuproof_kernel>", fileMap := default } { env }
  return axs.qsort Name.lt

/-- Prints the axioms of `c`, for request `tag`. -/
def sayAxioms (env : Environment) (tag : String) (c : Name) : IO Unit := do
  for a in ← axiomsOf env c do
    say ["axiom", tag, nameKey a, hexOfString (toString a)]

/-- A name not yet in `env`: `base`, or `base` numbered. -/
def fresh (env : Environment) (base : Name) : Name := Id.run do
  let mut n := base
  let mut k := 0
  while env.contains n do
    k := k + 1
    n := base.appendIndexAfter k
  return n

/-- `env` with the theorem `n : type := value`, which the kernel checked,
or the kernel's reason to refuse it. -/
def addTheorem (env : Environment) (n : Name) (type value : Expr) :
    Except Kernel.Exception Environment :=
  env.addDeclCore 0 0 (.thmDecl { name := n, levelParams := [], type, value }) none

/-- Prints why the kernel refused, for request `tag`, as hex. -/
def sayRefusal (tag : String) (e : Kernel.Exception) : IO Unit := do
  let text ← (e.toMessageData {}).toString
  say ["message", tag, hexOfString text]

/-- Whether the kernel refused because the value's type is not the
declared one. -/
def isTypeMismatch : Kernel.Exception → Bool
  | .declTypeMismatch .. => true
  | _ => false

/-- Request `hand`: the user's `proof`, which the kernel checks as a proof
of `claim`, the statement as generated now, then of `exact`, its exact
reading's, when there is one. Ends `none` (no such declaration), `float`
(a proof of `claim`), `exact` (of `exact`), `type` (of neither: its type is
another), or `check` (the kernel refused it otherwise). -/
def hand (env : Environment) (tag : String) (proof claim : Name)
    (exact : Option Name) : IO Environment := do
  if !env.contains proof then
    say ["end", tag, "none"]
    return env
  let stmts := [("float", claim)] ++ (exact.map fun e => ("exact", e)).toList
  let mut refusals := #[]
  for (how, stmt) in stmts do
    let n := fresh env (`ZuProof.Kernel.hand ++ Name.mkSimple tag)
    match addTheorem env n (mkConst stmt) (mkConst proof) with
    | .ok env' =>
      sayAxioms env' tag n
      say ["end", tag, how]
      return env'
    | .error e => refusals := refusals.push e
  if let some e := refusals[0]? then
    sayRefusal tag e
  say ["end", tag, if refusals.all isTypeMismatch then "type" else "check"]
  return env

/-- Request `lift`: the user's `proof` of `exact`, the exact reading's
statement, carried through `lift : exact → <the claim on every input of
the query>`. Ends `ok`, `missing` (no `lift`), or `check` (the kernel
refused). -/
def lift (env : Environment) (tag : String) (proof exact liftThm : Name) :
    IO Environment := do
  let some info := env.find? liftThm
    | say ["end", tag, "missing"]; return env
  let .forallE _ _ body _ := info.type
    | say ["end", tag, "check"]; return env
  let h := fresh env (`ZuProof.Kernel.liftHyp ++ Name.mkSimple tag)
  match addTheorem env h (mkConst exact) (mkConst proof) with
  | .error e =>
    sayRefusal tag e
    say ["end", tag, "check"]
    return env
  | .ok env1 =>
    let n := fresh env1 (`ZuProof.Kernel.lift ++ Name.mkSimple tag)
    match addTheorem env1 n (body.instantiate1 (mkConst h)) (mkApp (mkConst liftThm) (mkConst h)) with
    | .error e =>
      sayRefusal tag e
      say ["end", tag, "check"]
      return env1
    | .ok env2 =>
      sayAxioms env2 tag n
      say ["end", tag, "ok"]
      return env2

/-- Whether `s` can tag a request: ASCII letters and digits. -/
def isTag (s : String) : Bool :=
  !s.isEmpty && s.all fun c => c.isAlphanum && c.toNat < 128

/-- A name argument, or an error. -/
def nameArg (s : String) : IO Name :=
  match nameOfArg? s with
  | some n => pure n
  | none => throw <| IO.userError s!"zuproof_kernel: not a name: {s}"

/-- A tag argument, or an error. -/
def tagArg (s : String) : IO String :=
  if isTag s then pure s else throw <| IO.userError s!"zuproof_kernel: not a tag: {s}"

/-- Answers the requests `args`, in `env`. -/
partial def run (env : Environment) : List String → IO Unit
  | [] => say ["done"]
  | "axioms" :: tag :: c :: rest => do
    let tag ← tagArg tag
    let c ← nameArg c
    if env.contains c then
      sayAxioms env tag c
      say ["end", tag, "ok"]
    else
      say ["end", tag, "missing"]
    run env rest
  | "hand" :: tag :: proof :: claim :: exact :: rest => do
    let tag ← tagArg tag
    let exact ← if exact == "-" then pure none else some <$> nameArg exact
    let env ← hand env tag (← nameArg proof) (← nameArg claim) exact
    run env rest
  | "lift" :: tag :: proof :: exact :: liftThm :: rest => do
    let tag ← tagArg tag
    let env ← lift env tag (← nameArg proof) (← nameArg exact) (← nameArg liftThm)
    run env rest
  | "module" :: tag :: m :: rest => do
    let tag ← tagArg tag
    let m ← nameArg m
    say ["end", tag, if env.allImportedModuleNames.contains m then "ok" else "missing"]
    run env rest
  | other => throw <| IO.userError s!"zuproof_kernel: not a request: {other.take 1}"

/-- The modules to import, from the leading `import <module>` pairs of
`args`, and the requests after them. -/
partial def imports (args : List String) (acc : Array Name := #[]) :
    IO (Array Name × List String) :=
  match args with
  | "import" :: m :: rest => do imports rest (acc.push (← nameArg m))
  | rest => pure (acc, rest)

/-- `zuproof_kernel import <module> ... <request> ...`, or
`zuproof_kernel --requests <file>`, a file of the same words, one per line:
imports the modules, with Lean's search path and the one Lake sets, and
answers the requests. -/
def main (args : List String) : IO UInt32 := do
  let args ← match args with
    | ["--requests", file] => do
      let text ← IO.FS.readFile file
      pure ((text.splitOn "\n").filter (· ≠ ""))
    | _ => pure args
  let (mods, requests) ← imports args
  if mods.isEmpty then
    throw <| IO.userError "zuproof_kernel: no module to import"
  initSearchPath (← findSysroot)
  let env ← importModules (mods.map fun m => { module := m }) {} (loadExts := false)
  run env requests
  return 0

end ZuProof.Kernel
