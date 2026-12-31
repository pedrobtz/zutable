# Check the claims about a query in Lean

`proof_check()` translates the query `q` into Lean, as
[`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
does, states each claim recorded about it with
[`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
as a Lean theorem, and reports how far each one got:

## Usage

``` r
proof_check(q, schema, tests = 100L, seed = NULL, lean = NULL, timeout = 120)
```

## Arguments

- q:

  The query: a function of its input tables, made of `zutable` brackets,
  as
  [`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
  takes it.

- schema:

  The schema of the query's input, from
  [`schema()`](https://pedrobtz.github.io/zutable/reference/schema.md),
  or a list of schemas named by the query's arguments.

- tests:

  The number of random tables Plausible tries on a claim the script does
  not prove: a whole number from 1.

- seed:

  The seed of Plausible's random tables, and of the random inputs of the
  translations' differential tests: a whole number from 0, or `NULL` for
  one drawn from R's random number generator. The report records it.

- lean:

  The directory of your Lean modules, which define what
  [`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
  names and hold your proofs by hand, or `NULL`: a path. `proof_check()`
  adds it to its Lake project as a library, writing nothing there; the
  build output stays in the project. A query with a
  [`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
  node imports every module in it but those under `Proofs/`, the proofs
  by hand; any other imports none. Each module's path outside `Proofs/`
  must be ASCII Lean identifiers, none `_` alone (`Risk/Loss.lean` is
  `Risk.Loss`), and its first part none of the roots Lean, Plausible and
  the Lean model's project take: `Lean`, `Init`, `Std`, `Lake`,
  `Plausible`, `ZuProof`, `Checks`, `Golden`, `Test` and `GenGolden`.

- timeout:

  The time limit of each run of Lean, in seconds: a whole number from 1,
  or `Inf` for none.

## Value

A report, of class `zutable_proof_report`, which prints the claims and
their status: a list of `query`, the query's name; `status`, each
claim's status named by its description; `claims`, per claim its
`description`, `claim`, `status`, the Lean `statement`; for a proven
claim its `reading` (`"float"` or `"exact"`) and `axioms`, the axioms
the proof rests on as Lean's kernel collects them, and for one proven on
the exact reading `tier2`, what the random tables found (with
`counterexample` and `replay` where they found one, then `false` when
`zutable` confirms it); for a claim that reads variables of the session
as `..x`, `values`, theirs when
[`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
was called; for a claim with no exact reading, `refused`, the condition
saying why; for a claim whose proof by the script rests on an axiom a
proof may not, `unaccepted`, those axioms; for a claim with a proof by
hand, `hand`: its `status` (`"proven"` or `"broken"`), `theorem`,
`file`, and for a broken one its `reason` (`"build"`, the file does not
build; `"type"`, the theorem is not the claim's statement; `"check"`,
Lean's kernel does not accept it as a proof of it; `"axioms"`, it rests
on the axioms `axioms`, which a proof may not; `"kernel"`, Lean's kernel
does not accept the modules `modules` it rests on when it checks them
again; `"stopped"`, at the time limit) and Lean's `output`, and `tier2`,
what the random tables found; for a claim whose proof by hand, proof or
test was stopped at the time limit, `stopped`, `"hand"`, `"proof"`,
`"test"` or several; and for a false claim its `counterexample` (a data
frame, or a list of them named by input for a query of several inputs)
and `replay`: `violated`, whether `zutable`'s result on it violates the
claim, and `error`, the message of the error `zutable` raised instead of
a result, if any (for
[`proof_same()`](https://pedrobtz.github.io/zutable/reference/proof_same.md),
also `raised`, the query it raised in); `note`, how the claim was tested
(in `zutable`) or proven ("proven on the exact reading only"); for a
claim tested in `zutable`, `r_error`, the first error R code raised on a
random table, of class `zutable_proof_r_error`, with the condition as
its `parent` and the table as its `input`; `assumptions`; `seed`;
`tests`; `timeout`; `translations`, per
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md) node
its `text`, `level` (1, not modelled; 2,
[`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md);
3, its body), `definition` and `inputs`, the number its differential
test ran; `glosses`, what the axioms of the
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
nodes mean, by name; `proofs`, for a query with a file of proofs by
hand, its `file`, `module`, `dir` (the directory `lean`), whether it
`built`, whether it was `stopped` at the time limit, and Lean's
`output`; and `project`, the Lake project's directory.

## Details

- **proven**: `proof_check()`'s automatic script, a fixed sequence of
  Lean tactics, proved it for every input table of the schema (tier 1).
  The report lists the axioms the proof rests on beyond Lean's own, as
  Lean's kernel collects them. A proof counts only on Lean's own axioms,
  `ZuProof.float64_exact` and the query's own: one that rests on another
  (`sorry`, `native_decide`, an `axiom` of yours) is not proven, and the
  report names it;

- **tested**: the script could not prove it, and Plausible, Lean's
  random tester, found no counterexample among `tests` random tables
  (tier 2). A tested claim is never reported as proven;

- **false**: Plausible found an input table on which the claim fails.
  The report shows it as a data frame, and `proof_check()` runs it
  through `zutable` to confirm that `zutable` also gives a result on
  which the claim fails;

- **unknown**: Plausible found too few random tables that meet the
  claim's hypotheses (NOT NULL columns,
  [`proof_assume()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)),
  or its test ran past the time limit;

- **broken**: the claim has a proof by hand (see below) that no longer
  proves its statement, and the random tables found no counterexample.
  Where they find one, the claim is **false**, and the report says the
  proof is broken too.

## Proofs by hand

A claim the script does not prove can be proven by hand, in Lean, in the
directory of Lean modules given as `lean`. `proof_check()` states each
claim about `q` as `Claim.«description»`, in the Lean namespace named
after `q`, a statement about every input table of the schema; a proof by
hand is the theorem `Proof.«description»` in `Proofs/<q>.lean`, which
imports `Checks.<q>`. For the query `loss_by_desk` and the claim "no
desk is NA":

    import Checks.loss_by_desk

    namespace loss_by_desk

    theorem Proof.«no desk is NA» : Claim.«no desk is NA» := by
      ...

    end loss_by_desk

A claim on a query that computes a `float64` has a second statement,
`Claim.«description».exact`, the claim on its exact reading, which a
proof by hand may prove instead. The guillemets may be left out of a
description that is a plain identifier, such as `nonneg`.

Only a query whose name is a plain Lean identifier (ASCII letters,
digits and `_`, from a letter, and not a Lean keyword) of at most 236
characters, so that Lean's build files of `Proofs/<q>.lean` can be named
after it, can have proofs by hand: `loss_by_desk`, not `loss.by.desk`.
On Windows, where a whole path has at most 260 characters, a long name
passes that limit sooner, and its proof is reported broken.
`proof_check()` writes nothing in `lean`: it writes the statements in
its own project, and regenerates them on every check, never the proofs.

A claim with a proof by hand is checked by it first, before the script:
Lean's kernel checks it against the claim's statement as it is now. The
claim is **proven**, reported "proven by hand", with the axioms the
proof rests on. Where Lean does not accept it, the proof is broken: the
file does not build, which breaks every claim whose name it holds, or
the theorem's type is not the claim's statement, which changed (a query
or an assumption edited) or never was. So is a proof that rests on an
axiom a proof may not (`sorryAx` where it uses `sorry`), and one whose
modules Lean's kernel does not accept when it checks them again
(`leanchecker`). The claim is then tested on random tables, and reported
**broken** with what Lean said, or **false**. A proof that still checks
after the query changed proves the new statement, and the claim is
proven.

Your Lean modules are input `proof_check()` does not trust. It never
reads a message they print: what a proof proves and the axioms it rests
on come from Lean's kernel, through an executable of the Lean model's
package that runs none of their code. The query and its claims import
them only for a
[`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
node, whose definition is there: an instance or notation in them can
then change what a claim's statement means. Lean runs a module's own
code (`#eval`, `run_cmd`) while it builds it, with your rights.

## What runs where

`proof_check()` writes a Lake project, Lean's build system, into `proof`
under `tools::R_user_dir("zutable", "cache")`, with the query, the
claims and one file per proof attempt and per test, and runs `lake`
there. The project depends on the Lean model, `ZuProof`, and on
Plausible, which the first `proof_check()` downloads and builds, with
the executable that asks Lean's kernel about each proof: a minute or so,
once. Later checks build only what changed.

Each later run of Lean, a proof attempt, the kernel's check of the
proofs, or a test, is stopped after `timeout` seconds, with the
processes it started. A proof stopped there is not proven, the report
says "stopped after `timeout` s", and the claim is tested; a test
stopped there leaves the claim unknown, with the same reason. Building
the query and its claims, and the differential test of its
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
translations, have the same limit, and running past it stops
`proof_check()` with an error of class `zutable_proof_lean_error`. The
first build, of the model and Plausible, has none.

It needs a Lean toolchain: see
[`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
for where it looks, and for how to install one. Without one it stops
with an error of class `zutable_proof_toolchain_error`;
[`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
needs none.

The first `proof_check()` fetches `ZuProof`, the Lean model, from the
`lean` directory of zutable's GitHub repository
(<https://github.com/pedrobtz/zutable>), at the commit this version of
zutable pins, and with it Plausible, so it needs the network once. The
option `zutable.lean_path` (or the environment variable
`ZUTABLE_LEAN_PATH`), the `lean` directory of a copy of that repository,
makes the project use that copy of `ZuProof` instead.

## float64

A claim on a query that computes a `float64` is tried twice. First on
Lean's `Float`, which is `zutable`'s double: a claim that does not look
at `float64` values (one row per key) is proven there with no axiom.
Then on the query's exact reading, the same formula over exact
rationals, its `float64` inputs read through the axiom
`ZuProof.float64_exact`, which the report lists. Such a proof covers the
formula, not rounding, `NaN` or the infinities, so the claim is tested
on random tables too: where they find a counterexample that `zutable`
confirms, the claim is **false**, noted "proven on the exact reading
only", and otherwise it stays proven, with what the tables found. The
exact reading has no [`sqrt()`](https://rdrr.io/r/base/MathFun.html),
[`exp()`](https://rdrr.io/r/base/Log.html),
[`log()`](https://rdrr.io/r/base/Log.html) or `^`, nor a constant that
is not finite: a claim that needs one is not proven, the report says
why, and it is tested.

[`sum()`](https://rdrr.io/r/base/sum.html) and
[`mean()`](https://rdrr.io/r/base/mean.html) of numbers are what R
computes, which adds in `long double` where the platform has one: on
`Float` the model leaves their values unknown, so a proof holds however
they are added, and a claim about the values themselves is proven on the
exact reading, if at all. A query that calls them is tested in `zutable`
itself, on random tables drawn as Plausible draws them, noted "tested in
zutable; R's sum() and mean() not modelled".

## Random tables

Each column's values come from a small set, so that a table of a few
rows already has `NA`s, duplicate keys, ties and groups a `where`
empties; a NOT NULL column has no `NA`. A counterexample is shrunk to
fewer rows before it is reported. A claim is tested on the query as
`zutable` runs it: an input on which `zutable` raises a value error (an
`int32` overflow) has no result, and no claim fails on it. A proof is
about the query's exact result, which is `zutable`'s wherever `zutable`
gives one.

## r() nodes

A query's
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
nodes are read as
[`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
describes. A translated node (a
[`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
definition, or a body of `zutable`'s vocabulary) is tested on 10000
inputs before any proof, and a difference stops `proof_check()` with an
error of class `zutable_proof_translation_error`; the report lists the
node's axiom beside each proof that uses it. A node that is not
translated is an axiom of its whole columns, one per call, and inside an
aggregate a function of the group's key too: two calls of the same R
code need not agree. A claim that does not depend on its values can
still be proven, and the others are tested in `zutable` itself, on
random tables drawn as Plausible draws them, since Lean cannot run an
axiom. Such a claim is never proven by a test, and the report notes
"tested in zutable; r() not modelled".

Where an
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
node's R code raises an error, or returns a column of the wrong length,
`zutable` gives no result, and the input counts as one on which
`zutable` raises a value error: no claim fails on it. The report keeps
the first error R code raised on a random table, and says so.

## Two queries

A
[`proof_same()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
or
[`proof_same_total()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
claim about `q` compares it with a second query, translated beside it on
the same input tables. Its proof, tests and counterexample are those of
a claim, the counterexample run through `zutable` with both queries: on
it, `zutable` gives them different rows, or raises an error in the
second query where the first gives a result.

## See also

[`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
and
[`proof_assume()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
to state what to check,
[`proof_same()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
and
[`proof_same_total()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
to compare two queries.

## Examples

``` r
# Not run: proof_check() needs a Lean toolchain (see install_elan()), fetches
# the Lean model on its first run, and takes minutes.
if (FALSE) { # \dontrun{
library(zutable)
by_desk <- function(positions) {
  positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
}
proof_claim(by_desk, "one row per desk", !anyDuplicated(desk))
proof_claim(by_desk, "every desk has a position", all(n >= 1L))
proof_check(by_desk, schema(desk = string, pnl = int32))
} # }
```
