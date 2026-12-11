# check() without a toolchain stops with a classed error; lean_source() works

    Code
      check(q, s)
    Condition
      Error in `check()`:
      ! check() needs a Lean toolchain, and found none: no `lake` in the option zuproof.elan_home, $ZUPROOF_ELAN_HOME, $ELAN_HOME, on the PATH, in ~/.elan, or from install_elan(). Install elan from https://lean-lang.org, or run zuproof::install_elan(), which installs it under tools::R_user_dir("zuproof", "cache"). lean_source() needs no toolchain.

