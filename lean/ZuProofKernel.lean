import ZuProof.Kernel

/-!
# `zuproof_kernel`

What Lean's kernel says about a claim's proof, for `check()`: see
`ZuProof.Kernel` (design §5.7).
-/

def main (args : List String) : IO UInt32 :=
  ZuProof.Kernel.main args
