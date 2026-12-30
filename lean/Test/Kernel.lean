import ZuProof.Kernel
import Lean.Elab.Command

/-!
# What Lean's kernel says about a proof (design §5.7, D34 to D37)

`ZuProof.Kernel.run` answers `check()`'s requests about a proof: which
statement a hand proof proves (`hand`), the axioms a theorem rests on
(`axioms`), a hand proof on the exact reading carried to every input
(`lift`), and which modules the environment imports (`module`). Each case
is checked here on fixture statements, `TK`'s, which stand in for the ones
`check()` generates, run on this file's environment. Names travel as hex:
`readable` writes the output back as text. This file passes when it builds.
-/

namespace TK

/-- A claim's statement, as `check()` declares it. -/
abbrev Claim.«n plus zero» : Prop := ∀ n : Nat, n + 0 = n

/-- The same claim's statement on the exact reading. -/
abbrev Claim.«n plus zero».exact : Prop := ∀ n : Int, n + 0 = n

/-- A second claim, with no exact reading. -/
abbrev Claim.«zero plus n» : Prop := ∀ n : Nat, 0 + n = n

/-- A third, whose proof states what the claim said before it changed. -/
abbrev Claim.changed : Prop := ∀ n : Nat, n * 1 = n ∧ 1 * n = n

/-- A fourth, which the proofs below prove by `sorry`, an axiom of the
user's, `native_decide`, and with a universe the claim does not have. -/
abbrev Claim.small : Prop := 2 < 3

theorem Proof.«n plus zero» : Claim.«n plus zero».exact := by
  intro n
  simp

/-- The statement written out rather than named: the same type. -/
theorem Proof.«zero plus n» : ∀ n : Nat, 0 + n = n := by
  intro n
  simp

theorem Proof.changed : ∀ n : Nat, n * 1 = n := by
  intro n
  simp

/-- warning: declaration uses `sorry` -/
#guard_msgs in
theorem Proof.sorried : Claim.small := sorry

axiom trust : False

theorem Proof.trusted : Claim.small := trust.elim

theorem Proof.decided : Claim.small := by native_decide

theorem Proof.universe.{u} : Claim.small ∧ Nonempty PUnit.{u} :=
  ⟨by decide, ⟨PUnit.unit⟩⟩

/-- The exact reading's claim carried to the inputs of the query, as
`LiftN.lean` states it. -/
theorem lift (hall : Claim.«n plus zero».exact) : ∀ n : Nat, (n : Int) + 0 = n :=
  fun n => hall n

end TK

namespace Test.Kernel
open Lean Elab Command ZuProof.Kernel

/-- A name as `check()` passes it: each string component the hex of its
UTF-8 bytes, joined by `.`. -/
def arg : Name → String
  | .str .anonymous s => hexOfString s
  | .str p s => arg p ++ "." ++ hexOfString s
  | _ => ""

/-- Text from its hex, or `?`. -/
def unhex (s : String) : String :=
  match bytesOfHex? s >>= String.fromUTF8? with
  | some t => t
  | none => "?"

/-- The output, its names and messages written back as text: an axiom's
name as Lean prints it, after its key's check; a message as `message`. -/
def readable (out : String) : String :=
  "\n".intercalate <| ((out.splitOn "\n").filter (· ≠ "")).map fun l =>
    match l.splitOn " " with
    | ["#zuproof", "axiom", tag, key, shown] =>
      let ok := (key.splitOn ".").all fun p => p.startsWith "s" || p.startsWith "n"
      s!"axiom {tag} {unhex shown}{if ok then "" else " (bad key)"}"
    | ["#zuproof", "message", tag, text] =>
      s!"message {tag}{if unhex text == "?" then " (not hex)" else ""}"
    | _ => l

/-- Runs `requests` on this file's environment, and prints `readable` of what
`run` printed. -/
def ask (requests : List String) : CommandElabM Unit := do
  let env ← getEnv
  let (out, _) ← IO.FS.withIsolatedStreams (run env requests)
  logInfo (readable out)

-- A proof of the exact reading's statement, asked with it.
/--
info: axiom 1 propext
#zuproof end 1 exact
#zuproof done
-/
#guard_msgs in
#eval ask ["hand", "1", arg ``TK.Proof.«n plus zero», arg ``TK.Claim.«n plus zero»,
  arg ``TK.Claim.«n plus zero».exact]

-- Asked without the exact statement, the same theorem proves neither.
/--
info: message 2
#zuproof end 2 type
#zuproof done
-/
#guard_msgs in
#eval ask ["hand", "2", arg ``TK.Proof.«n plus zero», arg ``TK.Claim.«n plus zero», "-"]

-- The statement written out: the claim's type, so a proof of it.
/--
info: axiom 3 propext
#zuproof end 3 float
#zuproof done
-/
#guard_msgs in
#eval ask ["hand", "3", arg ``TK.Proof.«zero plus n», arg ``TK.Claim.«zero plus n», "-"]

/--
info: #zuproof end 4 none
#zuproof done
-/
#guard_msgs in
#eval ask ["hand", "4", arg `TK.Proof.«no such», arg ``TK.Claim.«zero plus n», "-"]

-- The statement changed since the proof was written.
/--
info: message 5
#zuproof end 5 type
#zuproof done
-/
#guard_msgs in
#eval ask ["hand", "5", arg ``TK.Proof.changed, arg ``TK.Claim.changed, "-"]

-- Each axiom the kernel's theorem rests on, whatever the proof file
-- printed: `sorry`, the user's own, `native_decide`'s; and a proof the
-- kernel refuses for another reason than its type, its universe.
/--
info: axiom 6 sorryAx
#zuproof end 6 float
axiom 7 TK.trust
#zuproof end 7 float
axiom 8 TK.Proof.decided._native.native_decide.ax_1_1
#zuproof end 8 float
message 9
#zuproof end 9 check
#zuproof done
-/
#guard_msgs in
#eval ask ["hand", "6", arg ``TK.Proof.sorried, arg ``TK.Claim.small, "-",
  "hand", "7", arg ``TK.Proof.trusted, arg ``TK.Claim.small, "-",
  "hand", "8", arg ``TK.Proof.decided, arg ``TK.Claim.small, "-",
  "hand", "9", arg ``TK.Proof.universe, arg ``TK.Claim.small, "-"]

-- The exact reading's proof carried to the query's inputs; no lift; a
-- proof that is not of the exact statement.
/--
info: axiom 1 propext
#zuproof end 1 ok
#zuproof end 2 missing
message 3
#zuproof end 3 check
#zuproof done
-/
#guard_msgs in
#eval ask ["lift", "1", arg ``TK.Proof.«n plus zero», arg ``TK.Claim.«n plus zero».exact,
  arg ``TK.lift,
  "lift", "2", arg ``TK.Proof.«n plus zero», arg ``TK.Claim.«n plus zero».exact,
  arg `TK.noLift,
  "lift", "3", arg ``TK.Proof.changed, arg ``TK.Claim.«n plus zero».exact, arg ``TK.lift]

/--
info: axiom 1 TK.trust
#zuproof end 1 ok
#zuproof end 2 missing
axiom 3 propext
#zuproof end 3 ok
#zuproof end 4 ok
#zuproof end 5 missing
#zuproof done
-/
#guard_msgs in
#eval ask ["axioms", "1", arg ``TK.Proof.trusted, "axioms", "2", arg `TK.nothing,
  "axioms", "3", arg ``TK.Proof.«zero plus n»,
  "module", "4", arg `ZuProof.Kernel, "module", "5", arg `Test.Nothing]

-- Names: an argument is read back as the name it writes, and nothing
-- else is a name; keys tell names apart by component.
#guard nameOfArg? (arg ``TK.Claim.«n plus zero».exact) == some ``TK.Claim.«n plus zero».exact
#guard nameOfArg? (hexOfString "a.b") == some (Name.mkSimple "a.b")
#guard nameOfArg? "" == none
#guard nameOfArg? "61." == none
#guard nameOfArg? "6" == none
#guard nameOfArg? "6g" == none
#guard nameOfArg? "4A" == none
#guard nameOfArg? "c3" == none
#guard nameKey `a.b == "s61.s62"
#guard nameKey (Name.mkSimple "a.b") == "s612e62"
#guard nameKey (Name.mkNum `a 3) == "s61.n3"
#guard nameKey (Name.mkSimple "é") == "sc3a9"
#guard isTag "h12" && !isTag "" && !isTag "a b" && !isTag "é"

end Test.Kernel
