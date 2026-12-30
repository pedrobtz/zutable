import Lean.Meta.Tactic.Simp.RegisterCommand

/-!
# The `zuproof` simp set

The model's definitions and lemmas that the automatic script (design §5.5,
tier 1) unfolds and rewrites with. Registered in a file of its own, because
Lean cannot use an attribute in the module that declares it.
-/

register_simp_attr zuproof
