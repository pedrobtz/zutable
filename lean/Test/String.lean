import ZuProof

/-!
# `upper()` and `lower()` beyond ASCII (design D33, issue #60)

`zutable` maps ASCII letters itself, and every other character as the
platform's locale does (`zutable` D45). So the model maps a character
beyond ASCII through an `opaque` function, whose code leaves it as it is
and which the kernel cannot unfold: a proof holds under every locale. An
ASCII string still computes, so `decide` closes a claim about a constant.
This file passes when it builds.
-/

namespace Test.String
open ZuProof

example : Zt.upper (some "abc-XYZ 09") = some "ABC-XYZ 09" := by decide
example : Zt.lower (some "abc-XYZ 09") = some "abc-xyz 09" := by decide
example : Zt.upper none = none := by decide

/-- What a locale gives `é` is unknown, so nothing is proven of it: not by
`decide`, nor through the string's characters, which proved that `upper()`
leaves `é` as it is before the change (issue #60). -/
example : True := by
  fail_if_success
    have : Zt.upper (some "é") = some "é" := by decide
  trivial

-- The simp set is the one that proved it before; it no longer can.
set_option linter.unusedSimpArgs false in
example : True := by
  fail_if_success
    have : Zt.upper (some "é") = some "é" := by
      simp (config := { decide := true }) [Zt.upper, String.toUpper, String.toList_map,
        ← String.toList_inj]
  trivial

set_option linter.unusedSimpArgs false in
example : True := by
  fail_if_success
    have : Zt.lower (some "É") = some "É" := by
      simp (config := { decide := true }) [Zt.lower, String.toLower, String.toList_map,
        ← String.toList_inj]
  trivial

/-- Nor that `upper()` undoes `lower()`, which `zutable` does not give for
`İ` (issue #60): the ASCII letters alone. -/
example : True := by
  fail_if_success
    have : ∀ s : String, Zt.upper (Zt.lower (some s)) = Zt.upper (some s) := by
      intro s
      simp [Zt.upper, Zt.lower]
  trivial

/- The code leaves a character beyond ASCII as it is. -/
/-- info: true -/
#guard_msgs in
#eval Zt.upper (some "é") == some "é"

end Test.String
