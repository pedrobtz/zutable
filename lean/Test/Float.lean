import ZuProof

/-!
# `Float` in the kernel, and why `float64_exact` has no laws (design D16)

In Lean v4.36.0 `Float` is a structure over an IEEE 754 model, and the
kernel evaluates its `+ - * / < ≤ sqrt ofBits`. So `decide` proves that
`2^53 + 1` rounds to `2^53`, IEEE's own test vector. An axiom with laws
about a reading `Float → Rat` (that it reads `Float.ofInt n` as `n`, or
`x + y` as the sum of the readings) then proves `False`, with
`#print axioms` naming only that axiom. `ZuProof.float64_exact` is a
reading with no laws, consistent because `fun _ => 0` satisfies it. This
file passes when it builds: if a law axiom ever returned, the second
theorem below shows what it would prove.
-/

namespace Test.Float
open ZuProof

/-- IEEE rounding, computed by the kernel: `2^53 + 1` is not a double, and
rounds to even, `2^53`. -/
theorem two_pow_53_add_one : Float.ofInt (2 ^ 53 + 1) = Float.ofInt (2 ^ 53) := by
  decide

/-- So a reading of `Float.ofInt` as its integer, a law any exact reading
would want, is inconsistent. -/
theorem law_is_false (law : ∀ n : Int, float64_exact (Float.ofInt n) = n) : False := by
  have h := law (2 ^ 53 + 1)
  rw [two_pow_53_add_one, law] at h
  have : ((2 : Int) ^ 53 : Rat) ≠ ((2 ^ 53 + 1 : Int) : Rat) := by decide
  exact this h

/-- The reading has no laws: a constant satisfies everything zuproof
assumes about it. -/
example : ∃ f : Float → Rat, ∀ x, f x = f x := ⟨fun _ => 0, fun _ => rfl⟩

end Test.Float
