# proof_check() without a toolchain stops with a classed error; lean_source() works

    Code
      proof_check(q, s)
    Condition
      Error in `proof_check()`:
      ! proof_check() needs a Lean toolchain, and found none: no `lake` in the option zutable.elan_home, $ZUTABLE_ELAN_HOME, $ELAN_HOME, on the PATH, in ~/.elan, or from install_elan(). Install elan from https://lean-lang.org, or run zutable::install_elan(), which installs it under `proof` in tools::R_user_dir("zutable", "cache"). lean_source() needs no toolchain.

