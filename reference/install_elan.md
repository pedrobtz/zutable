# Install and remove the Lean toolchain zuproof manages

[`check()`](https://pedrobtz.github.io/zutable/reference/check.md) needs
`lake`, Lean's build tool, which elan, Lean's toolchain manager,
installs. `install_elan()` installs elan and the Lean release zuproof's
model needs into zuproof's cache directory,
`tools::R_user_dir("zuproof", "cache")`, and nowhere else: it does not
touch your shell profile or `PATH`. `uninstall_elan()` removes it again.

## Usage

``` r
install_elan(force = FALSE)

uninstall_elan()
```

## Arguments

- force:

  Whether to install again over an elan `install_elan()` installed
  before.

## Value

`install_elan()`: the elan directory, invisibly. `uninstall_elan()`:
whether there was one to remove, invisibly.

## Details

Nothing in zuproof installs a toolchain unless you call
`install_elan()`. Without one,
[`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
still works.

## Where check() finds Lean

[`check()`](https://pedrobtz.github.io/zutable/reference/check.md) uses
the first `lake` it finds, in this order:

1.  the `bin` directory of the option `zuproof.elan_home`, or of the
    environment variable `ZUPROOF_ELAN_HOME`;

2.  the `bin` directory of `ELAN_HOME`, elan's own setting;

3.  `lake` on the `PATH`;

4.  `~/.elan/bin`, where elan installs by default and which a GUI
    session often does not have on its `PATH`;

5.  the elan `install_elan()` installed.

## What is downloaded

elan v4.4.0, the archive for your platform from elan's GitHub releases,
checked against the SHA-256 zuproof records for it before anything runs,
then its installer, `elan-init`, with `--no-modify-path`. The installer
downloads the Lean release zuproof needs (leanprover/lean4:v4.36.0), a
few hundred megabytes. Platforms: macOS and Linux on x86_64 and ARM64,
and Windows on x86_64.

## Examples

``` r
# Not run: it downloads and installs elan and Lean.
if (FALSE) { # \dontrun{
install_elan()
uninstall_elan()
} # }
```
