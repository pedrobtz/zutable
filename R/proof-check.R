#' Check the claims about a query in Lean
#'
#' `proof_check()` translates the query `q` into Lean, as [lean_source()] does,
#' states each claim recorded about it with [proof_claim()] as a Lean theorem, and
#' reports how far each one got:
#'
#' * **proven**: `proof_check()`'s automatic script, a fixed sequence of Lean
#'   tactics, proved it for every input table of the schema (tier 1). The
#'   report lists the axioms the proof rests on beyond Lean's own, as
#'   Lean's kernel collects them. A proof counts only on Lean's own
#'   axioms, `ZuProof.float64_exact` and the query's own: one that rests
#'   on another (`sorry`, `native_decide`, an `axiom` of yours) is not
#'   proven, and the report names it;
#' * **tested**: the script could not prove it, and Plausible, Lean's
#'   random tester, found no counterexample among `tests` random tables
#'   (tier 2). A tested claim is never reported as proven;
#' * **false**: Plausible found an input table on which the claim fails.
#'   The report shows it as a data frame, and `proof_check()` runs it through
#'   `zutable` to confirm that `zutable` also gives a result on which the
#'   claim fails;
#' * **unknown**: Plausible found too few random tables that meet the
#'   claim's hypotheses (NOT NULL columns, [proof_assume()]), or its test ran
#'   past the time limit;
#' * **broken**: the claim has a proof by hand (see below) that no longer
#'   proves its statement, and the random tables found no counterexample.
#'   Where they find one, the claim is **false**, and the report says the
#'   proof is broken too.
#'
#' @section Proofs by hand:
#' A claim the script does not prove can be proven by hand, in Lean, in the
#' directory of Lean modules given as `lean`. `proof_check()` states each claim
#' about `q` as `Claim.«description»`, in the Lean namespace named after
#' `q`, a statement about every input table of the schema; a proof by hand
#' is the theorem `Proof.«description»` in `Proofs/<q>.lean`, which
#' imports `Checks.<q>`. For the query `loss_by_desk` and the claim
#' "no desk is NA":
#'
#' ```
#' import Checks.loss_by_desk
#'
#' namespace loss_by_desk
#'
#' theorem Proof.«no desk is NA» : Claim.«no desk is NA» := by
#'   ...
#'
#' end loss_by_desk
#' ```
#'
#' A claim on a query that computes a `float64` has a second statement,
#' `Claim.«description».exact`, the claim on its exact reading, which a
#' proof by hand may prove instead. The guillemets may be left out of a
#' description that is a plain identifier, such as `nonneg`.
#'
#' Only a query whose name is a plain Lean identifier (ASCII letters,
#' digits and `_`, from a letter, and not a Lean keyword) of at most 236
#' characters, so that Lean's build files of `Proofs/<q>.lean` can be named
#' after it, can have proofs by hand: `loss_by_desk`, not `loss.by.desk`.
#' On Windows, where a whole path has at most 260 characters, a long name
#' passes that limit sooner, and its proof is reported broken. `proof_check()` writes nothing in
#' `lean`: it writes the statements in its own project, and regenerates
#' them on every check, never the proofs.
#'
#' A claim with a proof by hand is checked by it first, before the script:
#' Lean's kernel checks it against the claim's statement as it is now. The
#' claim is **proven**, reported "proven by hand", with the axioms the
#' proof rests on. Where Lean does not accept it, the proof is broken: the
#' file does not build, which breaks every claim whose name it holds, or
#' the theorem's type is not the claim's statement, which changed (a query
#' or an assumption edited) or never was. So is a proof that rests on an
#' axiom a proof may not (`sorryAx` where it uses `sorry`), and one whose
#' modules Lean's kernel does not accept when it checks them again
#' (`leanchecker`). The claim is then tested on random tables, and reported
#' **broken** with what Lean said, or **false**. A proof that still checks
#' after the query changed proves the new statement, and the claim is
#' proven.
#'
#' Your Lean modules are input `proof_check()` does not trust. It never reads a
#' message they print: what a proof proves and the axioms it rests on come
#' from Lean's kernel, through an executable of the Lean model's package that
#' runs none of their code. The query and its claims import them only for
#' a [lean_as()] node, whose definition is there: an instance or notation
#' in them can then change what a claim's statement means. Lean runs a
#' module's own code (`#eval`, `run_cmd`) while it builds it, with your
#' rights.
#'
#' @section What runs where:
#' `proof_check()` writes a Lake project, Lean's build system, into
#' `proof` under `tools::R_user_dir("zutable", "cache")`, with the query, the claims and
#' one file per proof attempt and per test, and runs `lake` there. The
#' project depends on the Lean model, `ZuProof`, and on Plausible,
#' which the first `proof_check()` downloads and builds, with the executable
#' that asks Lean's kernel about each proof: a minute or so, once. Later
#' checks build only what changed.
#'
#' Each later run of Lean, a proof attempt, the kernel's check of the
#' proofs, or a test, is stopped after `timeout` seconds, with the
#' processes it started. A proof stopped there is not proven, the report
#' says "stopped after `timeout` s", and the claim is tested; a test
#' stopped there leaves the claim unknown, with the same reason. Building the query and its claims, and the differential test of
#' its `r()` translations, have the same limit, and running past it stops
#' `proof_check()` with an error of class `zutable_proof_lean_error`. The first build,
#' of the model and Plausible, has none.
#'
#' It needs a Lean toolchain: see [install_elan()] for where it looks, and
#' for how to install one. Without one it stops with an error of class
#' `zutable_proof_toolchain_error`; [lean_source()] needs none.
#'
#' The first `proof_check()` fetches `ZuProof`, the Lean model, from the
#' `lean` directory of zutable's GitHub repository
#' (<https://github.com/pedrobtz/zutable>), at the commit this version of
#' zutable pins, and with it Plausible, so it needs the network once. The
#' option `zutable.lean_path` (or the environment variable
#' `ZUTABLE_LEAN_PATH`), the `lean` directory of a copy of that repository,
#' makes the project use that copy of `ZuProof` instead.
#'
#' @section float64:
#' A claim on a query that computes a `float64` is tried twice. First on
#' Lean's `Float`, which is `zutable`'s double: a claim that does not look
#' at `float64` values (one row per key) is proven there with no axiom.
#' Then on the query's exact reading, the same formula over exact
#' rationals, its `float64` inputs read through the axiom
#' `ZuProof.float64_exact`, which the report lists. Such a proof covers the
#' formula, not rounding, `NaN` or the infinities, so the claim is tested
#' on random tables too: where they find a counterexample that `zutable`
#' confirms, the claim is **false**, noted "proven on the exact reading
#' only", and otherwise it stays proven, with what the tables found. The
#' exact reading has no `sqrt()`, `exp()`, `log()` or `^`, nor a
#' constant that is not finite: a claim that needs one is not proven, the
#' report says why, and it is tested.
#'
#' `sum()` and `mean()` of numbers are what R computes, which adds in
#' `long double` where the platform has one: on `Float` the model leaves
#' their values unknown, so a proof holds however they are added, and a
#' claim about the values themselves is proven on the exact reading, if at
#' all. A query that calls them is tested in `zutable` itself, on random
#' tables drawn as Plausible draws them, noted "tested in zutable; R's
#' sum() and mean() not modelled".
#'
#' @section Random tables:
#' Each column's values come from a small set, so that a table of a few
#' rows already has `NA`s, duplicate keys, ties and groups a `where`
#' empties; a NOT NULL column has no `NA`. A counterexample is shrunk to
#' fewer rows before it is reported. A claim is tested on the query as
#' `zutable` runs it: an input on which `zutable` raises a value error (an
#' `int32` overflow) has no result, and no claim fails on it. A proof is
#' about the query's exact result, which is `zutable`'s wherever `zutable`
#' gives one.
#'
#' @section r() nodes:
#' A query's `r()` nodes are read as [lean_as()] describes. A translated
#' node (a [lean_as()] definition, or a body of `zutable`'s vocabulary) is
#' tested on 10000 inputs before any proof, and a difference stops
#' `proof_check()` with an error of class `zutable_proof_translation_error`; the report
#' lists the node's axiom beside each proof that uses it. A node that is
#' not translated is an axiom of its whole columns, one per call, and
#' inside an aggregate a function of the group's key too: two calls of the
#' same R code need not agree. A claim that does not depend on its values
#' can still be proven, and the others are tested in `zutable` itself, on
#' random tables drawn as Plausible draws them, since Lean cannot run an
#' axiom. Such a claim is never proven by a test, and the report notes
#' "tested in zutable; r() not modelled".
#'
#' Where an `r()` node's R code raises an error, or returns a column of
#' the wrong length, `zutable` gives no result, and the input counts as one
#' on which `zutable` raises a value error: no claim fails on it. The
#' report keeps the first error R code raised on a random table, and says
#' so.
#'
#' @inheritParams lean_source
#' @param tests The number of random tables Plausible tries on a claim the
#'   script does not prove: a whole number from 1.
#' @param seed The seed of Plausible's random tables, and of the random
#'   inputs of the translations' differential tests: a whole number from 0,
#'   or `NULL` for one drawn from R's random number generator. The report
#'   records it.
#' @param lean The directory of your Lean modules, which define what
#'   [lean_as()] names and hold your proofs by hand, or `NULL`: a path.
#'   `proof_check()` adds it to its Lake project as a library, writing nothing
#'   there; the build output stays in the project. A query with a
#'   [lean_as()] node imports every module in it but those under
#'   `Proofs/`, the proofs by hand; any other imports none. Each module's
#'   path outside `Proofs/` must be ASCII Lean identifiers, none `_` alone
#'   (`Risk/Loss.lean` is `Risk.Loss`), and its first part none of the
#'   roots Lean, Plausible and the Lean model's project take: `Lean`, `Init`,
#'   `Std`, `Lake`, `Plausible`, `ZuProof`, `Checks`, `Golden`, `Test` and
#'   `GenGolden`.
#' @param timeout The time limit of each run of Lean, in seconds: a whole
#'   number from 1, or `Inf` for none.
#' @return A report, of class `zutable_proof_report`, which prints the claims and
#'   their status: a list of `query`, the query's name; `status`, each
#'   claim's status named by its description; `claims`, per claim its
#'   `description`, `claim`, `status`, the Lean `statement`; for a proven
#'   claim its `reading` (`"float"` or `"exact"`) and `axioms`, the axioms
#'   the proof rests on as Lean's kernel collects them, and for one
#'   proven on the exact reading `tier2`, what the random tables found
#'   (with `counterexample` and `replay` where they found one, then `false`
#'   when `zutable` confirms it); for a claim that reads variables of the
#'   session as `..x`, `values`, theirs when [proof_claim()] was called; for a claim
#'   with no exact reading, `refused`, the condition saying why; for a
#'   claim whose proof by the script rests on an axiom a proof may not,
#'   `unaccepted`, those axioms; for a
#'   claim with a proof by hand, `hand`: its `status` (`"proven"` or
#'   `"broken"`), `theorem`, `file`, and for a broken one its `reason`
#'   (`"build"`, the file does not build; `"type"`, the theorem is not the
#'   claim's statement; `"check"`, Lean's kernel does not accept it as a
#'   proof of it; `"axioms"`, it rests on the axioms `axioms`, which a
#'   proof may not; `"kernel"`, Lean's kernel does not accept the modules
#'   `modules` it rests on when it checks them again; `"stopped"`, at the
#'   time limit) and Lean's `output`, and `tier2`, what
#'   the random tables found; for a claim whose proof by hand, proof or
#'   test was stopped at the time limit, `stopped`, `"hand"`, `"proof"`,
#'   `"test"` or several; and for a false claim its
#'   `counterexample` (a data frame, or a list of them named by input for a
#'   query of several inputs) and `replay`: `violated`, whether `zutable`'s
#'   result on it violates the claim, and `error`, the message of the error
#'   `zutable` raised instead of a result, if any (for [proof_same()], also
#'   `raised`, the query it raised in); `note`, how the claim was tested
#'   (in `zutable`) or proven ("proven on the exact reading only"); for a
#'   claim tested in `zutable`, `r_error`, the first error R code raised on
#'   a random table, of class `zutable_proof_r_error`, with the condition as its
#'   `parent` and the table as its `input`; `assumptions`; `seed`; `tests`;
#'   `timeout`; `translations`, per
#'   `r()` node its `text`, `level` (1, not modelled; 2, [lean_as()]; 3,
#'   its body), `definition` and `inputs`, the number its differential test
#'   ran; `glosses`, what the axioms of the `r()` nodes mean, by name;
#'   `proofs`, for a query with a file of proofs by hand, its `file`,
#'   `module`, `dir` (the directory `lean`), whether it `built`, whether it
#'   was `stopped` at the time limit, and Lean's `output`; and `project`,
#'   the Lake project's directory.
#' @section Two queries:
#' A [proof_same()] or [proof_same_total()] claim about `q` compares it with a second
#' query, translated beside it on the same input tables. Its proof, tests
#' and counterexample are those of a claim, the counterexample run through
#' `zutable` with both queries: on it, `zutable` gives them different rows,
#' or raises an error in the second query where the first gives a result.
#'
#' @seealso [proof_claim()] and [proof_assume()] to state what to check, [proof_same()] and
#'   [proof_same_total()] to compare two queries.
#' @export
#' @examples
#' # Not run: proof_check() needs a Lean toolchain (see install_elan()), fetches
#' # the Lean model on its first run, and takes minutes.
#' \dontrun{
#' library(zutable)
#' by_desk <- function(positions) {
#'   positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
#' }
#' proof_claim(by_desk, "one row per desk", !anyDuplicated(desk))
#' proof_claim(by_desk, "every desk has a position", all(n >= 1L))
#' proof_check(by_desk, schema(desk = string, pnl = int32))
#' }
proof_check <- function(
  q,
  schema,
  tests = 100L,
  seed = NULL,
  lean = NULL,
  timeout = 120
) {
  call <- sys.call()
  name <- query_name(substitute(q), call)
  lean_check_query_name(name, call)
  tests <- check_whole(tests, "tests", 1, call)
  if (!is.null(seed)) {
    seed <- check_whole(seed, "seed", 0, call)
  }
  timeout <- check_timeout(timeout, call)
  lib <- if (!is.null(lean)) user_lean(lean, call)
  prep <- check_claims_lean(q, name, schema, call)
  tr <- prep$tr
  entry <- prep$entry
  sides <- prep$sides
  claims <- prep$claims
  check_definitions(tr, lib, call)
  tc <- lean_toolchain_or_stop(call)
  if (is.null(seed)) {
    seed <- sample.int(.Machine$integer.max, 1L)
  }
  project <- check_project(lib)
  mod <- lean_module(name)
  hand <- hand_file(lib, name)
  translations <- diff_translations(tr$rnodes)
  files <- check_files(tr, claims, mod, tests, seed, lib, sides, hand)
  if (length(translations)) {
    files[["Diff.lean"]] <- diff_lean_text(translations, lib, seed)
  }
  dir <- file.path(project, "Checks", mod)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  stale <- setdiff(list.files(dir, pattern = "[.]lean$"), names(files))
  unlink(file.path(dir, stale))
  for (f in names(files)) {
    write_utf8(files[[f]], file.path(dir, f))
  }
  # What a hand proof imports: Checks.<query> (D27).
  hand_alias_write(project, name, mod)
  module <- function(f) paste("Checks", mod, sub("[.]lean$", "", f), sep = ".")
  log <- list()
  # Each run of lake for at most `timeout` seconds, unless `limit` says
  # otherwise (D26).
  lake <- function(args, limit = timeout) {
    res <- lake_run(tc, project, args, timeout = limit)
    log[[length(log) + 1L]] <<- list(
      args = args,
      status = res$status,
      timed_out = res$timed_out
    )
    res
  }
  # What the project requires first, with no limit: the first proof_check()
  # fetches and compiles ZuProof and Plausible, which takes minutes, once
  # (D26), and zuproof_kernel, Lean's kernel on the proofs (D35).
  deps <- lake(c("build", "ZuProof", "zuproof_kernel"), limit = Inf)
  if (!identical(deps$status, 0L)) {
    zt_proof_abort(
      "lean",
      paste(
        c(
          paste(
            "Lean could not build the Lean model, ZuProof, its",
            "kernel checker and Plausible, which proof_check()'s project requires:"
          ),
          utils::tail(deps$output, 40L)
        ),
        collapse = "\n"
      ),
      output = deps$output,
      status = deps$status,
      .call = call
    )
  }
  # The translations first: no proof rests on one that differs (D21).
  tested <- integer()
  if (length(translations)) {
    diff <- lake(c("lean", paste("Checks", mod, "Diff.lean", sep = "/")))
    if (diff$timed_out) {
      check_timeout_error(
        diff,
        timeout,
        "evaluating the r() translations on their differential inputs",
        call
      )
    }
    if (!identical(diff$status, 0L)) {
      check_diff_lean_error(diff, translations, call)
    }
    tables <- diff_read(diff$output, translations)
    for (k in seq_along(translations)) {
      rec <- translations[[k]]
      tested[[paste(rec$level, rec$fn, sep = "\r")]] <- diff_check(
        rec,
        tables[[k]],
        call
      )
    }
  }
  built <- lake(c("build", module("Claims.lean")))
  if (built$timed_out) {
    check_timeout_error(
      built,
      timeout,
      "building the query and its claims",
      call
    )
  }
  if (!identical(built$status, 0L)) {
    zt_proof_abort(
      "lean",
      paste(
        c(
          if (is.null(lib)) {
            c(
              "Lean could not build the query and its claims; this is a bug",
              "in zutable's translation, please report it:"
            )
          } else {
            c(
              "Lean could not build the query and its claims with the modules",
              "of `lean`; check that they build, and if they do, this is a bug",
              "in zutable's translation, please report it:"
            )
          },
          utils::tail(built$output, 40L)
        ),
        collapse = "\n"
      ),
      output = built$output,
      status = built$status,
      .call = call
    )
  }
  # Lean's kernel on the proofs (D35): zuproof_kernel imports the modules
  # `imports` (each a vector of name components), running none of their
  # code, and answers `requests`, of kinds `kinds`, tagged `tags`, which
  # proof_check() writes to `file` in the query's directory. proof_check() reads its
  # answer alone, never a message a Lean file prints (zuproof#38). NULL when it
  # runs past the time limit (D26).
  kernel <- function(file, imports, kinds, tags, requests, what) {
    file <- paste("Checks", mod, file, sep = "/")
    write_utf8(kernel_requests(imports, requests), file.path(project, file))
    res <- lake(c("exe", "zuproof_kernel", "--requests", file))
    if (res$timed_out) {
      return(NULL)
    }
    if (!identical(res$status, 0L)) {
      zt_proof_abort(
        "lean",
        paste(
          c(
            sprintf("Lean's kernel failed %s:", what),
            utils::tail(res$output, 40L)
          ),
          collapse = "\n"
        ),
        output = res$output,
        status = res$status,
        .call = call
      )
    }
    kernel_read(res$output, tags, kinds)
  }
  # Lean's kernel replays the user's modules `modules` (leanchecker, D36):
  # one run of them all, and where it refuses one, one per module, to tell
  # which. Named by module, "ok", "failed" or "stopped", with each module's
  # output as the attribute "output".
  replay <- function(modules) {
    verdict <- character()
    outputs <- list()
    run <- function(ms) {
      res <- lake(c("env", "leanchecker", ms))
      v <- if (res$timed_out) {
        "stopped"
      } else if (identical(res$status, 0L)) {
        "ok"
      } else {
        "failed"
      }
      for (m in ms) {
        verdict[[m]] <<- v
        outputs[[m]] <<- res$output
      }
    }
    if (length(modules)) {
      run(modules)
      if (length(modules) > 1L && verdict[[1L]] == "failed") {
        for (m in modules) {
          run(m)
        }
      }
    }
    structure(verdict, output = outputs)
  }
  ns <- tr$query
  n <- length(claims$claims)
  descriptions <- vapply(claims$claims, function(cl) cl$claim$description, "")
  allowed <- kernel_allowed(tr)
  level2 <- any(vapply(tr$rnodes, function(rec) rec$level == 2L, NA))
  user_modules <- c(lib$modules, lib$proofs)
  components <- function(m) strsplit(m, ".", fixed = TRUE)[[1L]]
  claims_module <- list(c("Checks", mod, "Claims"))
  hand_theorem <- function(i) {
    paste(tr$namespace, "Proof", hand_name(descriptions[[i]]), sep = ".")
  }
  # Tier 3 first, the hand proofs (D27): their file built, then, per claim,
  # Lean's kernel checks its theorem against the statement as generated
  # now, and says what it rests on (D35). When the file does not build,
  # Lean cannot say, and the claims it names are broken.
  hands <- vector("list", n)
  proofs <- NULL
  # The user's modules the hand proofs rest on: the file's, and those it
  # imports.
  hand_closure <- character()
  if (!is.null(hand)) {
    res <- lake(c("build", hand$module))
    built <- identical(res$status, 0L) && !res$timed_out
    proofs <- list(
      file = hand$file,
      module = hand$module,
      dir = lib$dir,
      built = built,
      stopped = res$timed_out,
      output = res$output
    )
    if (built) {
      requests <- c(
        unlist(lapply(seq_len(n), function(i) {
          d <- descriptions[[i]]
          c(
            "hand",
            sprintf("h%d", i),
            kernel_name(c(ns, "Proof", d)),
            kernel_name(c(ns, "Claim", d)),
            if (is.null(claims$claims[[i]]$exact)) {
              "-"
            } else {
              kernel_name(c(ns, "Claim", d, "exact"))
            }
          )
        })),
        unlist(lapply(seq_along(user_modules), function(k) {
          c(
            "module",
            sprintf("m%d", k),
            kernel_name(components(user_modules[[k]]))
          )
        }))
      )
      ans <- kernel(
        "Hands.txt",
        c(claims_module, list(components(hand$module))),
        rep(c("hand", "module"), c(n, length(user_modules))),
        c(sprintf("h%d", seq_len(n)), sprintf("m%d", seq_along(user_modules))),
        requests,
        "checking the hand proofs"
      )
    }
    if (built && !is.null(ans)) {
      imported <- vapply(
        seq_along(user_modules),
        function(k) identical(ans[[sprintf("m%d", k)]]$status, "ok"),
        NA
      )
      hand_closure <- user_modules[imported]
      for (i in seq_len(n)) {
        a <- ans[[sprintf("h%d", i)]]
        if (a$status != "none") {
          hands[[i]] <- list(
            theorem = hand_theorem(i),
            file = hand$file,
            how = a$status,
            answer = a
          )
        }
      }
    } else {
      # Lean could not say: the file did not build, or the kernel's check
      # of it ran past the time limit.
      ran_out <- res$timed_out || built
      proofs$stopped <- ran_out
      how <- ifelse(
        hand_mentions(hand$text, descriptions),
        if (ran_out) "stopped" else "build",
        "none"
      )
      for (i in seq_len(n)) {
        if (how[[i]] != "none") {
          hands[[i]] <- list(
            theorem = hand_theorem(i),
            file = hand$file,
            how = how[[i]]
          )
        }
      }
    }
  }
  # Tier 1 where a claim has no hand proof: on Float, then on the exact
  # reading (design §5.5, D16), each stopped at the time limit (D26). And a
  # hand proof on the exact reading lifted to every input of the query.
  tier1 <- vector("list", n)
  lifts <- vector("list", n)
  stops <- rep(list(character()), n)
  for (i in seq_len(n)) {
    cl <- claims$claims[[i]]
    if (!is.null(hands[[i]])) {
      if (identical(hands[[i]]$how, "exact")) {
        lifts[[i]] <- lake(c("build", module(sprintf("Lift%d.lean", i))))
      }
      next
    }
    proof <- lake(c("build", module(sprintf("Proof%d.lean", i))))
    if (identical(proof$status, 0L)) {
      tier1[[i]] <- list(
        reading = "float",
        file = sprintf("Proof%d", i),
        theorem = sprintf("claim%d_holds", i)
      )
      next
    }
    if (proof$timed_out) {
      stops[[i]] <- "proof"
    }
    if (!is.null(cl$exact)) {
      proof <- lake(c("build", module(sprintf("Exact%d.lean", i))))
      if (identical(proof$status, 0L)) {
        tier1[[i]] <- list(
          reading = "exact",
          file = sprintf("Exact%d", i),
          theorem = sprintf("claim%d_exact_holds", i)
        )
      } else if (proof$timed_out) {
        stops[[i]] <- "proof"
      }
    }
  }
  # The axioms each proof rests on, as Lean's kernel collects them (D35),
  # in one run: the script's theorems, and the lifted hand proofs.
  proved <- which(!vapply(tier1, is.null, NA))
  lifted <- which(vapply(lifts, function(l) identical(l$status, 0L), NA))
  if (length(proved) || length(lifted)) {
    ans <- kernel(
      "Axioms.txt",
      c(
        claims_module,
        lapply(proved, function(i) c("Checks", mod, tier1[[i]]$file)),
        lapply(lifted, function(i) c("Checks", mod, sprintf("Lift%d", i))),
        if (length(lifted)) list(components(hand$module))
      ),
      rep(c("axioms", "lift"), c(length(proved), length(lifted))),
      c(sprintf("a%d", proved), sprintf("l%d", lifted)),
      c(
        unlist(lapply(proved, function(i) {
          c("axioms", sprintf("a%d", i), kernel_name(c(ns, tier1[[i]]$theorem)))
        })),
        unlist(lapply(lifted, function(i) {
          d <- descriptions[[i]]
          c(
            "lift",
            sprintf("l%d", i),
            kernel_name(c(ns, "Proof", d)),
            kernel_name(c(ns, "Claim", d, "exact")),
            kernel_name(c(ns, sprintf("claim%d_exact_lift", i)))
          )
        }))
      ),
      "listing the axioms of the proofs"
    )
    for (i in proved) {
      if (is.null(ans)) {
        # Stopped at the time limit: no proof (D26).
        tier1[i] <- list(NULL)
        stops[[i]] <- "proof"
        next
      }
      a <- ans[[sprintf("a%d", i)]]
      if (!identical(a$status, "ok")) {
        zt_proof_abort(
          "lean",
          sprintf(
            "Lean's kernel does not have the theorem %s.%s, which Lean built",
            tr$namespace,
            tier1[[i]]$theorem
          ),
          .call = call
        )
      }
      tier1[[i]]$answer <- a
    }
    for (i in lifted) {
      hands[[i]]$answer <- if (is.null(ans)) {
        list(status = "stopped")
      } else {
        ans[[sprintf("l%d", i)]]
      }
    }
  }
  # A proof counts on the axioms proof_check() accepts alone (D37, zuproof#59): Lean's
  # own, the exact reading's and the query's (kernel_allowed()).
  for (i in seq_len(n)) {
    hd <- hands[[i]]
    if (is.null(hd)) {
      if (!is.null(tier1[[i]])) {
        bad <- kernel_unaccepted(tier1[[i]]$answer, allowed)
        if (length(bad)) {
          tier1[[i]]$unaccepted <- bad
        }
      }
      next
    }
    a <- hd$answer
    if (identical(hd$how, "exact")) {
      lf <- lifts[[i]]
      if (!identical(lf$status, 0L)) {
        hd$reason <- if (lf$timed_out) "stopped" else "check"
        hd$output <- lf$output
      } else if (identical(a$status, "stopped")) {
        hd$reason <- "stopped"
      } else if (!identical(a$status, "ok")) {
        hd$reason <- "check"
        hd$output <- a$message
      }
    } else if (!identical(hd$how, "float")) {
      hd$reason <- switch(hd$how, check = "check", hd$how)
      if (hd$how == "check") {
        hd$output <- a$message
      } else if (hd$how %in% c("build", "stopped")) {
        hd$output <- proofs$output
      }
    }
    if (is.null(hd$reason)) {
      bad <- kernel_unaccepted(a, allowed)
      if (length(bad)) {
        hd$reason <- "axioms"
        hd$axioms <- bad
      }
    }
    hands[[i]] <- hd
  }
  # Proven only where Lean's kernel, replaying each module of the user's
  # the proof rests on, accepts it (leanchecker, D36): a module's code can
  # add a declaration the kernel never checked (zuproof#38). A proof by the script
  # rests on the user's modules only through a lean_as() node.
  by_hand <- which(vapply(
    hands,
    function(h) !is.null(h) && is.null(h$reason),
    NA
  ))
  by_script <- which(vapply(
    tier1,
    function(t) !is.null(t) && is.null(t$unaccepted),
    NA
  ))
  script_closure <- if (level2 && length(by_script)) lib$modules
  replayed <- replay(sort(
    unique(c(character(), if (length(by_hand)) hand_closure, script_closure)),
    method = "radix"
  ))
  refused <- script_closure[replayed[script_closure] != "ok"]
  if (length(refused)) {
    out <- attr(replayed, "output")[[refused[[1L]]]]
    if (replayed[[refused[[1L]]]] == "stopped") {
      check_timeout_error(
        list(output = out, status = NA_integer_),
        timeout,
        "replaying the modules of `lean` in Lean's kernel",
        call
      )
    }
    zt_proof_abort(
      "lean",
      paste(
        c(
          sprintf(
            paste(
              "Lean's kernel does not accept %s, of `lean`, which the",
              "query's lean_as() definitions are in, when it checks it again:"
            ),
            paste(refused, collapse = ", ")
          ),
          utils::tail(out, 40L)
        ),
        collapse = "\n"
      ),
      output = out,
      .call = call
    )
  }
  for (i in by_hand) {
    refused <- hand_closure[replayed[hand_closure] != "ok"]
    if (length(refused)) {
      hands[[i]]$reason <- if (any(replayed[refused] == "stopped")) {
        "stopped"
      } else {
        "kernel"
      }
      hands[[i]]$modules <- refused
      hands[[i]]$output <- attr(replayed, "output")[[refused[[1L]]]]
    }
  }
  samples <- NULL
  results <- lapply(seq_len(n), function(i) {
    cl <- claims$claims[[i]]
    out <- list(
      description = cl$claim$description,
      claim = cl$claim$text,
      status = NA_character_,
      statement = cl$statement
    )
    if (length(cl$claim$values)) {
      out$values <- cl$claim$values
    }
    stopped <- stops[[i]]
    # Proven on the exact reading: tier 2 still runs, on what zutable
    # computes (D31).
    exact <- FALSE
    hd <- hands[[i]]
    t1 <- tier1[[i]]
    if (!is.null(hd)) {
      # The user's own proof (D27): proven, with the axioms the kernel
      # collected, or broken, and only tier 2 runs.
      how <- hd$how
      a <- hd$answer
      hd$how <- NULL
      hd$answer <- NULL
      if (is.null(hd$reason)) {
        out$status <- "proven"
        out$reading <- how
        out$axioms <- a$axioms
        out$hand <- c(hd, list(status = "proven"))
        if (how == "float") {
          return(out)
        }
        exact <- TRUE
      } else {
        if (identical(hd$reason, "stopped")) {
          stopped <- c(stopped, "hand")
        }
        out$hand <- c(list(status = "broken"), hd)
      }
    } else if (!is.null(t1)) {
      if (is.null(t1$unaccepted)) {
        out$status <- "proven"
        out$reading <- t1$reading
        out$axioms <- t1$answer$axioms
        if (t1$reading == "float") {
          return(out)
        }
        exact <- TRUE
      } else {
        # The script's proof rests on an axiom proof_check() does not accept
        # (zuproof#59): not proven, and tested.
        out$unaccepted <- t1$unaccepted
      }
    }
    # No exact reading: the reason, on this claim alone (D20), when tier 1
    # ran.
    if (is.null(out$hand) && !exact) {
      out$refused <- cl$exact_refusal
    }
    unmodelled <- check_unmodelled(tr, sides, i)
    if (length(unmodelled)) {
      # Tier 2 in R, on the tables Lean draws: Lean cannot evaluate the
      # query's axioms (D19), nor sum() and mean() as R computes them (D29).
      if (is.null(samples)) {
        drawn <- lake(c(
          "lean",
          paste("Checks", mod, "Sample.lean", sep = "/")
        ))
        if (drawn$timed_out) {
          check_timeout_error(drawn, timeout, "drawing the random tables", call)
        }
        if (!identical(drawn$status, 0L)) {
          zt_proof_abort(
            "lean",
            paste(
              c(
                "Lean could not draw the random tables:",
                utils::tail(drawn$output, 40L)
              ),
              collapse = "\n"
            ),
            output = drawn$output,
            status = drawn$status,
            .call = call
          )
        }
        samples <<- check_read_samples(drawn$output, tr)
      }
      found <- if (claim_is_pair(cl$claim)) {
        check_tier2_pair_r(sides[[i]], schema, tr, entry$assumptions, samples)
      } else {
        check_tier2_r(q, schema, tr, cl$claim, entry$assumptions, samples)
      }
      out$note <- check_r_note(unmodelled)
      out$r_error <- found$r_error
    } else {
      test <- lake(c(
        "lean",
        paste("Checks", mod, sprintf("Test%d.lean", i), sep = "/")
      ))
      found <- if (test$timed_out) {
        stopped <- c(stopped, "test")
        list(status = "unknown")
      } else {
        check_read_test(test$output, i, tr)
      }
    }
    if (length(stopped)) {
      out$stopped <- stopped
    }
    replay <- if (identical(found$status, "false")) {
      if (claim_is_pair(cl$claim)) {
        check_replay_pair(sides[[i]], schema, tr, found$counterexample)
      } else {
        check_replay(q, schema, tr, found$counterexample, cl$claim)
      }
    }
    if (exact) {
      # Proven on the exact reading, which leaves out rounding, NaN and the
      # infinities: false where tier 2 finds a counterexample that zutable
      # replays as one, else proven, with what tier 2 found (D31).
      out$tier2 <- found$status
      if (identical(found$status, "false")) {
        out$counterexample <- found$counterexample
        out$replay <- replay
        if (isTRUE(replay$violated)) {
          out$status <- "false"
          out$note <- paste(c(check_exact_note, out$note), collapse = "; ")
        }
      }
      return(out)
    }
    out$status <- found$status
    if (identical(out$hand$status, "broken")) {
      # Broken, unless the tables show the claim false (D27).
      out$tier2 <- found$status
      if (!identical(found$status, "false")) {
        out$status <- "broken"
      }
    }
    if (identical(found$status, "false")) {
      out$counterexample <- found$counterexample
      out$replay <- replay
    }
    out
  })
  status <- vapply(results, `[[`, "", "status")
  names(status) <- vapply(results, `[[`, "", "description")
  structure(
    list(
      query = name,
      status = status,
      claims = results,
      assumptions = vapply(entry$assumptions, `[[`, "", "text"),
      seed = seed,
      tests = tests,
      timeout = timeout,
      translations = check_translations(tr, tested),
      glosses = check_glosses(tr, tested),
      proofs = proofs,
      project = project,
      toolchain = tc,
      log = log
    ),
    class = "zutable_proof_report"
  )
}

# The Lean pieces of the claims recorded about the query `q`, named
# `name`, on inputs of `schema`, as proof_check() writes them: list(plan, tr, its
# translation, entry, its claims and assumptions, sides, the two queries of
# each proof_same() and proof_same_total() claim, check_sides(), and claims,
# claims_lean()).
check_claims_lean <- function(q, name, schema, call = NULL) {
  plan <- lean_plan(q, schema, call)
  env <- environment(q)
  tr <- lean_translate(plan, name, env = env)
  entry <- claims_of(name)
  sides <- check_sides(entry$claims, q, schema, plan, tr, call)
  claims <- claims_lean(
    q,
    schema,
    plan,
    tr,
    entry$claims,
    entry$assumptions,
    sides
  )
  if (claims$float64 && is.null(tr$exact) && is.null(tr$exact_refusal)) {
    # A claim computes a float64 the query does not: the query's exact
    # reading, for the claim's.
    tr <- lean_translate(plan, name, exact = TRUE, env = env)
    sides <- check_sides(entry$claims, q, schema, plan, tr, call)
    claims <- claims_lean(
      q,
      schema,
      plan,
      tr,
      entry$claims,
      entry$assumptions,
      sides
    )
  }
  list(plan = plan, tr = tr, entry = entry, sides = sides, claims = claims)
}

# proof_check(timeout = ): whole seconds from 1, or Inf for no limit, as a
# double (D26).
check_timeout <- function(x, call) {
  ok <- is.numeric(x) &&
    !is.object(x) &&
    length(x) == 1L &&
    !is.na(x) &&
    (identical(as.numeric(x), Inf) ||
      (is.finite(x) && x == trunc(x) && x >= 1 && x <= .Machine$integer.max))
  if (!ok) {
    zt_proof_abort(
      "type",
      sprintf(
        "`timeout` is whole seconds from 1 to %d, or Inf for no limit",
        .Machine$integer.max
      ),
      .call = call
    )
  }
  as.numeric(x)
}

# The run `res` of a step every claim needs (the claims' build, the
# differential test, the random tables) was stopped at the time limit
# `timeout`, while `what`: a `zutable_proof_lean_error` with field `timeout`.
check_timeout_error <- function(res, timeout, what, call) {
  zt_proof_abort(
    "lean",
    paste(
      c(
        sprintf(
          paste(
            "Lean stopped after %s s %s, at proof_check()'s time limit;",
            "proof_check(timeout = ) sets it. Lean had printed:"
          ),
          check_seconds(timeout),
          what
        ),
        utils::tail(res$output, 40L)
      ),
      collapse = "\n"
    ),
    output = res$output,
    status = res$status,
    timeout = timeout,
    .call = call
  )
}

# A time limit in whole seconds, as the report writes it, whatever the
# session's options.
check_seconds <- function(timeout) sprintf("%d", as.integer(timeout))

# Why a run was stopped at the time limit, as the report says it.
check_stopped <- function(timeout) {
  sprintf("stopped after %s s", check_seconds(timeout))
}

# What tier 2 found on claim `cl` of the report `x`, `status` "tested" or
# "unknown", as the report says it; any other status as it is.
check_tested_text <- function(status, cl, x) {
  how <- if (!is.null(cl$note)) paste0(" ", cl$note)
  switch(
    status,
    tested = sprintf(
      "%s: no counterexample in %d random tables",
      cl$note %||% "tested",
      x$tests
    ),
    unknown = if ("test" %in% cl$stopped) {
      sprintf("unknown: testing %s", check_stopped(x$timeout))
    } else {
      sprintf(
        "unknown%s: too few of %d random tables met the assumptions",
        if (is.null(how)) "" else paste0(",", how),
        x$tests
      )
    },
    status
  )
}

# The note on a claim tier 2 tested in R, by what Lean does not run as
# zutable does (check_unmodelled()): "r", a level-1 r() node (D19), and
# "sum", sum() or mean() (D29).
check_r_note <- function(unmodelled) {
  what <- c(r = "r()", sum = "R's sum() and mean()")[unmodelled]
  sprintf(
    "tested in zutable; %s not modelled",
    paste(what, collapse = " and ")
  )
}

# The note on a claim proven on the exact reading that tier 2 finds false
# (D31).
check_exact_note <- "proven on the exact reading only"

# What Lean does not run as zutable does for claim `i` (D19, D29): the
# query's `unmodelled` (lean_translate()), and for a proof_same() or proof_same_total()
# claim its two queries' (`sides`, check_sides()). Its tier 2 runs in R
# when there is any.
check_unmodelled <- function(tr, sides, i) {
  sd <- if (i <= length(sides)) sides[[i]]
  trs <- c(list(tr), lapply(sd, `[[`, "tr"))
  out <- unique(unlist(lapply(trs, `[[`, "unmodelled")))
  intersect(c("r", "sum"), out)
}

# How the report says each r() node was read: per node, its `text`,
# `level`, and for a translation the `definition` (level 2) and `inputs`,
# the number of inputs its differential test ran.
check_translations <- function(tr, tested) {
  lapply(tr$rnodes, function(rec) {
    out <- list(text = rec$text, level = rec$level)
    if (rec$level == 2L) {
      out$definition <- rec$definition
    }
    if (rec$level != 1L) {
      out$inputs <- unname(tested[paste(rec$level, rec$fn, sep = "\r")])
    }
    out
  })
}

# What the axioms the query's r() nodes add mean, by full name: a level-1
# node's axiom (on each reading) and a translation's.
check_glosses <- function(tr, tested) {
  out <- character()
  ns <- tr$namespace
  for (rec in tr$rnodes) {
    if (rec$level == 1L) {
      gloss <- sprintf("%s, not modelled", rec$text)
      out[[paste(ns, rec$name, sep = ".")]] <- gloss
      out[[paste(ns, "Exact", rec$name, sep = ".")]] <- gloss
    } else if (rec$level == 2L) {
      out[[sprintf("%s.%s_eq", ns, rec$name)]] <- sprintf(
        "R's %s is %s, tested on %d inputs",
        rec$fn,
        rec$definition,
        tested[[paste(rec$level, rec$fn, sep = "\r")]]
      )
    }
  }
  out
}

# A query with a node lean_as() translates needs the Lean modules that
# define it: proof_check(lean = ).
check_definitions <- function(tr, lib, call) {
  defs <- unique(unlist(lapply(tr$rnodes, function(rec) {
    if (rec$level == 2L) rec$definition
  })))
  if (length(defs) && is.null(lib)) {
    zt_proof_abort(
      "type",
      sprintf(
        paste(
          "the query calls R functions lean_as() translates, as %s;",
          "proof_check() needs the directory of Lean modules that defines them,",
          "as `lean`"
        ),
        paste(defs, collapse = ", ")
      ),
      .call = call
    )
  }
  invisible()
}

# Lean could not evaluate the definitions of the differential test.
check_diff_lean_error <- function(res, translations, call) {
  defs <- unlist(lapply(translations, `[[`, "definition"))
  zt_proof_abort(
    "translation",
    paste(
      c(
        paste(
          "Lean could not evaluate the r() translations on their",
          "differential inputs. Check that each definition lean_as() names",
          if (length(defs)) sprintf("(%s)", paste(defs, collapse = ", ")),
          "is in `lean`, takes and gives the Option types of its signature,",
          "and for a float64 signature is generic over the number type, as",
          "{\u03c6 : Type} [ZuProof.F64 \u03c6]. Lean said:"
        ),
        utils::tail(res$output, 40L)
      ),
      collapse = "\n"
    ),
    reason = "lean",
    fn = vapply(translations, `[[`, "", "fn"),
    definition = defs,
    output = res$output,
    .call = call
  )
}

# A whole number from `lo` up to .Machine$integer.max, as an integer.
check_whole <- function(x, what, lo, call) {
  ok <- is.numeric(x) &&
    !is.object(x) &&
    length(x) == 1L &&
    !is.na(x) &&
    is.finite(x) &&
    x == trunc(x) &&
    x >= lo &&
    x <= .Machine$integer.max
  if (!ok) {
    zt_proof_abort(
      "type",
      sprintf(
        "`%s` is one whole number from %d to %d",
        what,
        as.integer(lo),
        .Machine$integer.max
      ),
      .call = call
    )
  }
  as.integer(x)
}

# Writes `text` to `path` as UTF-8 bytes, whatever the session's encoding.
write_utf8 <- function(text, path) {
  con <- file(path, "wb")
  on.exit(close(con))
  writeBin(charToRaw(enc2utf8(paste(text, collapse = "\n"))), con)
}

# The Lake project proof_check() writes its files into (design §5.8): a package
# that requires ZuProof, with the library Checks, and the library User
# when proof_check() is given the user's directory `lib` (user_lean(), D17).
# Returns its directory.
check_project <- function(lib = NULL) {
  dir <- file.path(zt_proof_cache(), "project")
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  lakefile <- lean_lakefile(lib)
  path <- file.path(dir, "lakefile.toml")
  old <- if (file.exists(path)) readBin(path, "raw", file.size(path))
  new <- charToRaw(enc2utf8(lakefile))
  if (!identical(old, new)) {
    # A new source for ZuProof: Lake resolves the dependencies again. A new
    # user directory alone needs no new resolution.
    requires <- function(x) {
      at <- grepRaw("\n[[lean_lib]]", x, fixed = TRUE)
      if (length(at)) x[seq_len(at[[1L]] - 1L)] else x
    }
    if (is.null(old) || !identical(requires(old), requires(new))) {
      unlink(file.path(dir, "lake-manifest.json"))
    }
    write_utf8(lakefile, path)
  }
  write_utf8(paste0(lean_toolchain_pin, "\n"), file.path(dir, "lean-toolchain"))
  dir
}

# Where the project gets ZuProof: a local copy (option zutable.lean_path,
# or ZUTABLE_LEAN_PATH), else zutable's repository at the commit this
# release pins (design-proof.md §5.8): a commit whose lean/ is the lean/
# beside this R code, which a test checks with git. A change to lean/ is
# committed first, and the pin moved to that commit in a later commit of
# the same pull request, which a merge (not a squash) keeps on the default
# branch. 585d2e8 is zuproof's f69dae7, the pin of zuproof 0.1.0, as
# git filter-repo rewrote it when zuproof merged into zutable (#141); its
# lean/ is the same tree. The archived zuproof repository keeps serving
# zuproof 0.1.0's pin.
zt_proof_lean_git <- "https://github.com/pedrobtz/zutable"
zt_proof_lean_rev <- "585d2e819d7a262f1818b6d2ea7dc0921e01e4bc"

lean_lakefile <- function(lib = NULL) {
  path <- getOption("zutable.lean_path")
  if (
    !is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)
  ) {
    path <- Sys.getenv("ZUTABLE_LEAN_PATH")
  }
  source <- if (nzchar(path)) {
    sprintf(
      "path = %s",
      toml_string(normalizePath(path, winslash = "/", mustWork = FALSE))
    )
  } else {
    c(
      sprintf("git = %s", toml_string(zt_proof_lean_git)),
      sprintf("rev = %s", toml_string(zt_proof_lean_rev)),
      "subDir = \"lean\""
    )
  }
  paste0(
    paste(
      c(
        "# Written by zutable's proof_check(). Do not edit.",
        "name = \"zuproof_checks\"",
        "",
        "[[require]]",
        "name = \"zuproof\"",
        source,
        "",
        "[[lean_lib]]",
        "name = \"Checks\"",
        "globs = [\"Checks.+\"]",
        if (length(lib$roots)) {
          c(
            "",
            "[[lean_lib]]",
            "name = \"User\"",
            sprintf("srcDir = %s", toml_string(lib$dir)),
            sprintf(
              "roots = [%s]",
              paste(vapply(lib$roots, toml_string, ""), collapse = ", ")
            )
          )
        },
        # The hand proofs (D27), a library of their own: the query imports
        # the User library, and a hand proof imports the query's claims.
        if (length(lib$proofs)) {
          c(
            "",
            "[[lean_lib]]",
            "name = \"UserProofs\"",
            sprintf("srcDir = %s", toml_string(lib$dir)),
            "globs = [\"Proofs.+\"]"
          )
        }
      ),
      collapse = "\n"
    ),
    "\n"
  )
}

# Lean's own module roots, and those of zuproof's project, which a module
# of the user's directory may not take (they would clash on import).
user_lean_reserved <- c(
  "Checks",
  "ZuProof",
  "Plausible",
  "Init",
  "Lean",
  "Std",
  "Lake",
  "Golden",
  "Test",
  "GenGolden"
)

# The user's directory of Lean modules, `proof_check(lean = )` (D17): list(dir,
# its absolute path with `/`; modules, the names of its `.lean` files, as
# Lean imports them, sorted; roots, their first components; proofs, the
# modules under `Proofs/`, the hand proofs, which import the generated
# claims and so are not imported by the query (D27), those whose names Lean
# can write as they are). Left out: hidden files and directories, and a
# top-level lakefile. Refused, with a `zutable_proof_type_error`: what is not one
# existing directory, a directory with no module, and a module outside
# `Proofs/` whose name Lean cannot write as it is or that takes a reserved
# root.
user_lean <- function(lean, call = NULL) {
  refuse <- function(msg) zt_proof_abort("type", msg, .call = call)
  if (
    !is.character(lean) ||
      length(lean) != 1L ||
      is.na(lean) ||
      !nzchar(lean) ||
      !dir.exists(lean)
  ) {
    refuse(paste(
      "`lean` is the path of a directory of Lean modules, the definitions",
      "lean_as() names: one string, of a directory that exists"
    ))
  }
  dir <- normalizePath(lean, winslash = "/", mustWork = TRUE)
  files <- list.files(
    dir,
    pattern = "[.]lean$",
    recursive = TRUE,
    all.files = TRUE
  )
  files <- enc2utf8(files)
  parts <- strsplit(sub("[.]lean$", "", files), "/", fixed = TRUE)
  visible <- vapply(
    seq_along(files),
    function(k) {
      !any(startsWith(parts[[k]], ".")) &&
        !identical(files[[k]], "lakefile.lean")
    },
    NA
  )
  in_proofs <- vapply(
    parts,
    function(p) length(p) > 1L && identical(p[[1L]], "Proofs"),
    NA
  )
  module_name <- function(p) {
    all(grepl("^[A-Za-z_][A-Za-z0-9_']*$", p)) &&
      !any(p == "_") &&
      !any(p %in% lean_tokens)
  }
  proofs <- sort(
    vapply(
      parts[visible & in_proofs & vapply(parts, module_name, NA)],
      paste,
      "",
      collapse = "."
    ),
    method = "radix"
  )
  keep <- visible & !in_proofs
  files <- files[keep]
  parts <- parts[keep]
  if (!length(files) && !length(proofs)) {
    refuse(sprintf("`lean`, %s, has no Lean module (a .lean file)", dir))
  }
  for (k in seq_along(files)) {
    p <- parts[[k]]
    if (!module_name(p)) {
      refuse(sprintf(
        paste(
          "`lean` holds %s, which is not a module name Lean imports as it",
          "is: each part of its path ASCII letters, digits, `_` and `'`,",
          "not starting with a digit"
        ),
        files[[k]]
      ))
    }
    if (p[[1L]] %in% user_lean_reserved) {
      refuse(sprintf(
        "`lean` holds %s, whose root `%s` is %s",
        files[[k]],
        p[[1L]],
        "Lean's or zutable's own; rename it"
      ))
    }
  }
  modules <- sort(
    vapply(parts, paste, character(1L), collapse = "."),
    method = "radix"
  )
  list(
    dir = dir,
    modules = modules,
    roots = unique(vapply(
      strsplit(modules, ".", fixed = TRUE),
      `[[`,
      character(1L),
      1L
    )),
    proofs = proofs
  )
}

# A TOML basic string: UTF-8, with `"`, `\` and control characters escaped.
toml_string <- function(x) {
  x <- enc2utf8(x)
  x <- gsub("\\", "\\\\", x, fixed = TRUE)
  x <- gsub("\"", "\\\"", x, fixed = TRUE)
  cps <- utf8ToInt(x)
  ctrl <- cps < 32L | cps == 127L
  if (any(ctrl)) {
    parts <- vapply(
      cps,
      function(c) {
        if (c < 32L || c == 127L) sprintf("\\u%04X", c) else intToUtf8(c)
      },
      ""
    )
    x <- paste(parts, collapse = "")
  }
  paste0("\"", x, "\"")
}

# The Lean module directory of a query's files: `Q` and the first 12 hex
# digits of the MD5 of its name, which any name maps to, case-insensitive
# file systems included.
lean_module <- function(name) {
  tmp <- tempfile()
  on.exit(unlink(tmp))
  writeBin(charToRaw(enc2utf8(name)), tmp)
  paste0("Q", substr(unname(tools::md5sum(tmp)), 1L, 12L))
}

# The files of a query's check: Query.lean (lean_source()'s file),
# Claims.lean (the claims and their tests), and per claim ProofN.lean (the
# theorem, closed by the automatic script), ExactN.lean (the same on the
# exact reading, where the claim has one) and TestN.lean (Plausible), or,
# for a claim whose query Lean does not run as zutable does (an r() node
# Lean does not model, D19, or a sum() or mean(), D29), one Sample.lean, the
# random tables tier 2 runs in R. Query.lean imports the modules of the
# user's directory `lib` (user_lean()) only where a lean_as() node needs
# them (zuproof#37). With the hand proofs `hand`, LiftN.lean carries a hand proof
# on the exact reading to every input (zuproof_kernel's `lift`). No file
# prints what the report reads: Lean's kernel says it, through
# zuproof_kernel (kernel_read()).
check_files <- function(
  tr,
  lean,
  mod,
  tests,
  seed,
  lib = NULL,
  sides = list(),
  hand = NULL
) {
  ns <- tr$namespace
  # The script unfolds what the query's translated r() nodes are (§5.6).
  defs <- unique(unlist(lapply(tr$rnodes, function(rec) {
    if (rec$level == 2L) {
      c(paste0(rec$name, "_eq"), paste0("_root_.", rec$definition))
    }
  })))
  script <- function(query) {
    sprintf("  zuproof_auto [%s]", paste(c(query, defs), collapse = ", "))
  }
  imp <- function(f) sprintf("import Checks.%s.%s", mod, f)
  head <- function(what, f, also = character()) {
    c(
      sprintf(
        "-- Generated by zutable's proof_check(): %s of `%s`. Do not edit.",
        what,
        lean_comment(tr$query)
      ),
      imp(f),
      if (length(also)) sprintf("import %s", also),
      "",
      "set_option linter.unusedVariables false",
      "",
      sprintf("namespace %s", ns),
      ""
    )
  }
  level2 <- any(vapply(tr$rnodes, function(rec) rec$level == 2L, NA))
  files <- list(
    `Query.lean` = lean_file(
      tr,
      if (level2) lib$modules,
      check_others(sides)
    )
  )
  # An r() node Lean does not model is an axiom: nothing that runs the
  # query can be compiled (D18).
  section <- if (tr$opaque) c("noncomputable section", "")
  section_end <- if (tr$opaque) c("end", "")
  args <- paste(lean$args, collapse = " ")
  hyps <- if (length(lean$hyps)) {
    paste(sprintf("(%s)", lean$hyps), collapse = " \u2227\n  ")
  } else {
    "True"
  }
  claims <- character()
  for (i in seq_along(lean$claims)) {
    cl <- lean$claims[[i]]
    claims <- c(
      claims,
      sprintf(
        "/-- Claim %d, %s: `%s`, on a result `res`. -/",
        i,
        lean_comment(cl$claim$description),
        lean_comment(cl$claim$text)
      ),
      sprintf(
        "abbrev claim%d %s : Prop :=",
        i,
        check_res_binders(cl$structs)
      ),
      paste0("  ", cl$form),
      "",
      if (!is.null(cl$ok)) {
        c(
          sprintf(
            "/-- Claim %d: the second query gives a result wherever the first does. -/",
            i
          ),
          sprintf(
            "abbrev ok%d %s : Prop :=",
            i,
            paste(lean$params, collapse = " ")
          ),
          paste0("  ", cl$ok),
          ""
        )
      },
      if (length(cl$runs) == 1L) {
        sprintf(
          "/-- Claim %d on the result zutable gives: true where it gives none. -/",
          i
        )
      } else {
        c(
          sprintf(
            "/-- Claim %d on the results zutable gives: false where it gives the",
            i
          ),
          "first a result and the second none, true where it gives the first none",
          "(D25). -/"
        )
      },
      sprintf("def test%d %s : Bool :=", i, paste(lean$params, collapse = " ")),
      sprintf("  match %s with", paste(cl$runs, collapse = ", ")),
      sprintf(
        "  | %s => decide (claim%d %s)",
        paste(sprintf(".ok %s", check_res_names(cl$structs)), collapse = ", "),
        i,
        paste(check_res_names(cl$structs), collapse = " ")
      ),
      if (length(cl$runs) == 1L) {
        "  | .error _ => true"
      } else {
        c("  | .ok _, .error _ => false", "  | .error _, _ => true")
      },
      ""
    )
  }
  exact <- character()
  if (!is.null(lean$exact)) {
    exact <- c(
      "/-- The inputs the claims are about, on the exact reading. -/",
      sprintf(
        "abbrev exactInputs %s : Prop :=",
        paste(lean$exact$params, collapse = " ")
      ),
      paste0(
        "  ",
        if (length(lean$exact$hyps)) {
          paste(sprintf("(%s)", lean$exact$hyps), collapse = " \u2227\n  ")
        } else {
          "True"
        }
      ),
      ""
    )
    for (i in seq_along(lean$claims)) {
      cl <- lean$claims[[i]]
      if (is.null(cl$exact)) {
        next
      }
      exact <- c(
        exact,
        sprintf("/-- Claim %d on a result `res` of the exact reading. -/", i),
        sprintf(
          "abbrev exactClaim%d %s : Prop :=",
          i,
          check_res_binders(cl$exact$structs)
        ),
        paste0("  ", cl$exact$form),
        ""
      )
    }
  }
  files[["Claims.lean"]] <- c(
    head("the claims", "Query"),
    section,
    "/-- The inputs the claims are about: NOT NULL columns hold no NA, and",
    "the assumptions hold. -/",
    sprintf("abbrev inputs %s : Prop :=", paste(lean$params, collapse = " ")),
    paste0("  ", hyps),
    "",
    claims,
    exact,
    hand_statements(lean, tr$query),
    unlist(lapply(tr$inputs, check_arbitrary)),
    section_end,
    sprintf("end %s", ns),
    ""
  )
  if (!is.null(hand)) {
    # A hand proof on the exact reading, carried to every input of the
    # query (D27): a theorem whose hypothesis is the exact statement, which
    # zuproof_kernel applies to the hand proof. It imports the claims
    # alone, none of the user's modules (D34).
    for (i in seq_along(lean$claims)) {
      cl <- lean$claims[[i]]
      if (!is.null(cl$exact)) {
        files[[sprintf("Lift%d.lean", i)]] <- check_exact_file(
          head(
            sprintf("a hand proof of claim %d on the exact reading, lifted", i),
            "Claims"
          ),
          tr,
          lean,
          cl,
          i,
          NULL,
          if (!is.null(cl$ok)) script(cl$run_queries),
          lift = sprintf("Claim.%s.exact", hand_name(cl$claim$description))
        )
      }
    }
  }
  # Tier 2 in R where Lean does not run the query as zutable does (D19,
  # D29): one Sample.lean, the random tables, and no TestN.lean.
  in_r <- vapply(
    seq_along(lean$claims),
    function(i) length(check_unmodelled(tr, sides, i)) > 0L,
    NA
  )
  if (any(in_r)) {
    files[["Sample.lean"]] <- check_sample_file(
      head("the random tables", "Claims"),
      tr,
      tests,
      seed
    )
  }
  for (i in seq_along(lean$claims)) {
    cl <- lean$claims[[i]]
    stated <- sprintf("claim%d %s", i, paste(cl$results, collapse = " "))
    files[[sprintf("Proof%d.lean", i)]] <- c(
      head(sprintf("claim %d", i), "Claims"),
      if (is.null(cl$ok)) {
        c(
          sprintf(
            "/-- Claim %d, %s: `%s`, for every input. -/",
            i,
            lean_comment(cl$claim$description),
            lean_comment(cl$claim$text)
          ),
          sprintf("theorem claim%d_holds :", i),
          paste0("    ", cl$statement, " := by"),
          script(cl$queries)
        )
      } else {
        stated <- sprintf("ok%d %s \u2227 %s", i, args, stated)
        check_pair_proof(lean, cl, i, script)
      },
      "",
      "/-- The theorem states the claim. -/",
      sprintf(
        "example : \u2200 %s, %s := claim%d_holds",
        paste(lean$params, collapse = " "),
        paste(c(sprintf("(%s)", lean$hyps), stated), collapse = " \u2192 "),
        i
      ),
      "",
      sprintf("end %s", ns),
      ""
    )
    if (!is.null(cl$exact)) {
      files[[sprintf("Exact%d.lean", i)]] <- check_exact_file(
        head(sprintf("claim %d, on the exact reading", i), "Claims"),
        tr,
        lean,
        cl,
        i,
        script(cl$exact$queries),
        if (!is.null(cl$ok)) script(cl$run_queries)
      )
    }
    if (in_r[[i]]) {
      # Tier 2 runs in R, on Sample.lean's tables (D19, D29).
      next
    }
    binders <- paste0(
      vapply(
        seq_along(tr$inputs),
        function(k) {
          sprintf(
            "Plausible.NamedBinder \"%s\" (\u2200 %s : ZuProof.Sample %s,",
            lean$args[[k]],
            lean$args[[k]],
            tr$inputs[[k]]$struct
          )
        },
        ""
      ),
      collapse = " "
    )
    rows <- paste(paste0(lean$args, ".rows"), collapse = " ")
    files[[sprintf("Test%d.lean", i)]] <- c(
      head(sprintf("claim %d, tested", i), "Claims"),
      sprintf(
        "#eval ZuProof.Sample.report \"%d\" <| Plausible.Testable.checkIO",
        i
      ),
      sprintf(
        paste0(
          "  (%s Plausible.NamedBinder \"inputs\" (decide (inputs %s) = true",
          " \u2192 test%d %s = true)%s)"
        ),
        binders,
        rows,
        i,
        rows,
        strrep(")", length(tr$inputs))
      ),
      sprintf(
        "  { numInst := %d, maxSize := 30, randomSeed := some %d, quiet := true }",
        tests,
        seed
      ),
      "",
      sprintf("end %s", ns),
      ""
    )
  }
  lapply(files, function(x) paste0(paste(x, collapse = "\n"), "\n"))
}

# The theorems of a proof_same() or proof_same_total() claim `cl`, number `i`, whose
# second query can fail (D25): `claim<i>_ok`, the second query gives a
# result wherever the first does, on `run`; `claim<i>_rows`, the same rows,
# on `query`; each closed by the script on its own, and `claim<i>_holds`,
# the two.
check_pair_proof <- function(lean, cl, i, script) {
  hs <- sprintf("h%d", seq_along(lean$hyps))
  bound <- paste(c(lean$args, hs), collapse = " ")
  c(
    sprintf(
      "/-- Claim %d, %s: `%s`.",
      i,
      lean_comment(cl$claim$description),
      lean_comment(cl$claim$text)
    ),
    "The second query gives a result wherever the first does, for every input. -/",
    sprintf("theorem claim%d_ok :", i),
    paste0("    ", cl$ok_statement, " := by"),
    script(cl$run_queries),
    "",
    sprintf("/-- Claim %d: the same rows, for every input. -/", i),
    sprintf("theorem claim%d_rows :", i),
    paste0("    ", cl$rows_statement, " := by"),
    script(cl$queries),
    "",
    sprintf(
      "/-- Claim %d, %s: `%s`, for every input. -/",
      i,
      lean_comment(cl$claim$description),
      lean_comment(cl$claim$text)
    ),
    sprintf("theorem claim%d_holds :", i),
    paste0("    ", cl$statement, " :="),
    sprintf(
      "  fun %s => \u27e8claim%d_ok %s, claim%d_rows %s\u27e9",
      bound,
      i,
      bound,
      i,
      bound
    )
  )
}

# The binders of a claim's results, `(res : ZuProof.Table Row3)`, and
# `(res2 : ...)` for a claim comparing two queries.
check_res_binders <- function(structs) {
  paste(
    sprintf("(%s : ZuProof.Table %s)", check_res_names(structs), structs),
    collapse = " "
  )
}

check_res_names <- function(structs) {
  c("res", "res2")[seq_along(structs)]
}

# The two queries of each proof_same() and proof_same_total() claim among `claims`
# (design §5.4): per claim, NULL, or a list of two sides, each a list of
# `q`, the query (for proof_same_total(), the query of its total), its `plan`,
# its translation `tr`, `name`, the name the user's query is passed by,
# and `prefix`, where its names are from the first
# query's namespace: "" for the first query, `Other<k>.` for a query
# translated in the namespace `Other<k>` nested in it, whose inputs are
# the first query's rows (lean_translate()'s `shared`). The others are
# translated with an exact reading when the first query has one. An r()
# node in either query is refused.
check_sides <- function(claims, q, schema, plan, tr, call = NULL) {
  pairs <- vapply(claims, claim_is_pair, NA)
  if (!any(pairs)) {
    return(list())
  }
  refuse_r <- function(t, who) {
    if (length(t$rnodes)) {
      zt_proof_abort(
        "unsupported",
        sprintf(
          paste(
            "proof_same() and proof_same_total() compare queries without r() nodes,",
            "and %s calls %s"
          ),
          who,
          t$rnodes[[1L]]$text
        ),
        kind = "same",
        .call = call
      )
    }
  }
  refuse_r(tr, sprintf("`%s`", tr$query))
  shared <- list(
    parent = tr$namespace,
    inputs = stats::setNames(
      lapply(tr$inputs, `[[`, "struct"),
      vapply(tr$inputs, `[[`, "", "name")
    )
  )
  k <- 0L
  other <- function(q2, name) {
    k <<- k + 1L
    p <- zutable::zt_plan(q2, schema)
    t <- lean_translate(
      p,
      paste0("Other", k),
      exact = !is.null(tr$exact),
      env = environment(q2),
      shared = shared
    )
    refuse_r(t, sprintf("`%s`", name))
    list(
      q = q2,
      plan = p,
      tr = t,
      prefix = paste0("Other", k, "."),
      name = name
    )
  }
  main <- list(q = q, plan = plan, tr = tr, prefix = "", name = tr$query)
  lapply(claims, function(cl) {
    switch(
      cl$form,
      same = list(main, other(cl$other, cl$other_name)),
      same_total = list(
        other(claim_total(q, cl$col), tr$query),
        other(claim_total(cl$other, cl$col), cl$other_name)
      ),
      NULL
    )
  })
}

# The declarations of the queries check_sides() translated in namespaces
# nested in the first query's, each once.
check_others <- function(sides) {
  seen <- character()
  out <- character()
  for (sd in sides) {
    for (x in sd) {
      if (nzchar(x$prefix) && !x$prefix %in% seen) {
        seen <- c(seen, x$prefix)
        out <- c(out, "", x$tr$decls)
      }
    }
  }
  out
}

# The round trip of a proof_same() or proof_same_total() claim's counterexample: both
# queries of `sd` run by zutable on it, the first, then the second where
# the first gives a result. list(violated, error, raised): `raised` names
# the query zutable gave no result (q1, or q2 of proof_same(q1, q2)), `error` is
# its error's message, and `violated` is TRUE when the claim fails there:
# the first query gives a result and the second none, or rows that are
# not the same (same_rows()) (D25).
check_replay_pair <- function(sd, schema, tr, counterexample) {
  inputs <- if (is.data.frame(counterexample)) {
    stats::setNames(list(counterexample), tr$inputs[[1L]]$name)
  } else {
    counterexample
  }
  names <- c(sd[[1L]]$name, sd[[2L]]$name)
  res <- list()
  for (k in 1:2) {
    x <- sd[[k]]
    res[[k]] <- zt_try(do.call(x$q, check_zutables(x$q, schema, inputs)))
    if (inherits(res[[k]], "error")) {
      return(list(
        violated = k == 2L,
        error = conditionMessage(res[[k]]),
        raised = names[[k]]
      ))
    }
  }
  list(
    violated = !same_rows(res[[1L]], res[[2L]]),
    error = NULL,
    raised = NULL
  )
}

# `expr`, or the condition raised instead of a result: zutable's own (a
# value error or a join's multiple error, the model's `Failure`s, or the
# type error of an r() node's column of the wrong length, which the model
# reads as no result too, `ZuProof.rCell`), or, for any other error, R
# code the query ran raising its own (an r() node's), wrapped as a
# `zutable_proof_r_error` whose `parent` is that condition (zuproof#40). Never raised:
# no result, on this input alone.
zt_try <- function(expr) {
  tryCatch(
    expr,
    # A proof error is a zutable_error too, but not the executor's own: one
    # raised while a counterexample replays is an error of the query's R
    # code, never the model's `Failure` (design §21 decision 8).
    zutable_proof_error = zt_proof_r_error,
    zutable_error = identity,
    error = zt_proof_r_error
  )
}

zt_proof_r_error <- function(cnd) {
  structure(
    class = c(
      "zutable_proof_r_error",
      "zutable_proof_error",
      "zutable_error",
      "error",
      "condition"
    ),
    list(
      message = paste(
        "R code the query runs raised an error:",
        conditionMessage(cnd)
      ),
      call = NULL,
      parent = cnd
    )
  )
}

# ExactN.lean: claim `i` proven on the exact reading for every input of
# it, `claim<i>_exact_all`, then on every input of the query read exactly,
# through the `exactRow<n>` maps and so `ZuProof.float64_exact` (design
# D16), `claim<i>_exact_holds`. With `lift`, the exact statement's name
# (LiftN.lean), the first is the hypothesis of the second, which is
# `claim<i>_exact_lift`.
check_exact_file <- function(
  head,
  tr,
  lean,
  cl,
  i,
  script,
  ok_script = NULL,
  lift = NULL
) {
  ns <- tr$namespace
  mapped <- sprintf("(%s.map %s)", lean$args, tr$exact$maps)
  args <- paste(lean$args, collapse = " ")
  # The hypotheses, `h`, a conjunction: h.1, h.2.1, ..., as keys are; of
  # `inputs`, `hi`.
  access <- function(h, n) {
    paste(
      sprintf(
        " %s",
        sub("^k", h, vapply(seq_len(n), lean_key_access, "", n = n))
      ),
      collapse = ""
    )
  }
  n <- length(lean$exact$hyps)
  m <- length(lean$hyps)
  exact_all <- sprintf(
    "claim%d_exact_all %s%s",
    i,
    paste(mapped, collapse = " "),
    access("h", n)
  )
  # The theorem on every input, and its hypothesis in LiftN.lean.
  thm <- if (is.null(lift)) {
    sprintf("claim%d_exact_holds", i)
  } else {
    sprintf("claim%d_exact_lift (claim%d_exact_all : %s)", i, i, lift)
  }
  holds <- if (is.null(cl$ok)) {
    c(
      sprintf(
        "theorem %s : \u2200 %s, exactInputs %s \u2192",
        thm,
        paste(lean$params, collapse = " "),
        paste(mapped, collapse = " ")
      ),
      sprintf(
        "    exactClaim%d %s :=",
        i,
        paste(cl$exact$applied, collapse = " ")
      ),
      sprintf("  fun %s %s => %s", args, if (n) "h" else "_", exact_all)
    )
  } else {
    # The second query gives a result wherever the first does, as zutable
    # runs them, on Float: the exact reading has no `run` (D25).
    c(
      sprintf(
        "/-- Claim %d: the second query gives a result wherever the first does, for",
        i
      ),
      "every input. -/",
      sprintf("theorem claim%d_ok :", i),
      paste0("    ", cl$ok_statement, " := by"),
      ok_script,
      "",
      sprintf(
        "/-- Claim %d for every input, its float64 read exactly. -/",
        i
      ),
      sprintf(
        "theorem %s : \u2200 %s, inputs %s \u2192 exactInputs %s \u2192",
        thm,
        paste(lean$params, collapse = " "),
        args,
        paste(mapped, collapse = " ")
      ),
      sprintf(
        "    ok%d %s \u2227 exactClaim%d %s :=",
        i,
        args,
        i,
        paste(cl$exact$applied, collapse = " ")
      ),
      sprintf(
        "  fun %s %s %s => \u27e8claim%d_ok %s%s, %s\u27e9",
        args,
        if (m) "hi" else "_",
        if (n) "h" else "_",
        i,
        args,
        access("hi", m),
        exact_all
      )
    )
  }
  c(
    head,
    if (is.null(lift)) {
      c(
        sprintf(
          "/-- Claim %d, %s: `%s`, for every input of the exact reading. -/",
          i,
          lean_comment(cl$claim$description),
          lean_comment(cl$claim$text)
        ),
        sprintf("theorem claim%d_exact_all :", i),
        paste0("    ", cl$exact$statement, " := by"),
        script,
        ""
      )
    },
    if (is.null(cl$ok)) {
      sprintf(
        "/-- Claim %d for every input, its float64 read exactly. -/",
        i
      )
    },
    holds,
    "",
    sprintf("end %s", ns),
    ""
  )
}

# Plausible's instances for an input row structure: each column drawn by
# ZuProof.Sample's generator for its type, NA only where it is nullable.
check_arbitrary <- function(row) {
  types <- unname(row$types)
  nullable <- unname(row$nullable)
  vars <- paste0("c", seq_along(types))
  c(
    sprintf("instance : Plausible.Arbitrary %s where", row$struct),
    "  arbitrary := do",
    sprintf(
      "    let %s <- ZuProof.Sample.%s %s",
      vars,
      types,
      ifelse(nullable, "true", "false")
    ),
    sprintf(
      "    pure (%s)",
      paste(c(paste0(row$struct, ".mk"), vars), collapse = " ")
    ),
    "",
    sprintf("instance : Plausible.Shrinkable %s where", row$struct),
    "  shrink _ := []",
    ""
  )
}

# What Plausible printed for claim `i` (ZuProof.Sample.report): list(status)
# and, for a false claim, the counterexample, a data frame of the input (a
# list of them, named by input, for a query of several inputs).
check_read_test <- function(output, i, tr) {
  marker <- sprintf("^#zuproof (tested|gaveup|false) %d( |$)", i)
  at <- grep(marker, output)
  if (length(at) != 1L) {
    zt_proof_abort(
      "lean",
      paste(
        c(
          sprintf("Lean did not report on testing claim %d:", i),
          utils::tail(output, 40L)
        ),
        collapse = "\n"
      ),
      output = output
    )
  }
  status <- strsplit(output[[at]], " ", fixed = TRUE)[[1L]][[2L]]
  status <- switch(
    status,
    tested = "tested",
    gaveup = "unknown",
    false = "false"
  )
  if (!identical(status, "false")) {
    return(list(status = status))
  }
  end <- which(output == "#zuproof end")
  end <- end[end > at]
  if (!length(end)) {
    zt_proof_abort("lean", "Lean's counterexample has no end", output = output)
  }
  body <- output[seq.int(at + 1L, end[[1L]] - 1L)]
  tables <- check_read_tables(body, tr, output, "Lean's counterexample")
  list(
    status = status,
    counterexample = if (length(tables) == 1L) tables[[1L]] else tables
  )
}

# The input tables in `body`, the lines between a `#zuproof` marker and
# `#zuproof end`: per input, `#zuproof var` and `t<id> := <R source>`. A
# list of data frames named by input.
check_read_tables <- function(body, tr, output, what) {
  starts <- which(body == "#zuproof var")
  vars <- lapply(seq_along(starts), function(k) {
    to <- if (k < length(starts)) starts[[k + 1L]] - 1L else length(body)
    body[seq.int(starts[[k]] + 1L, to)]
  })
  tables <- list()
  for (k in seq_along(tr$inputs)) {
    row <- tr$inputs[[k]]
    prefix <- sprintf("t%d := ", row$id)
    hit <- Filter(function(v) length(v) && startsWith(v[[1L]], prefix), vars)
    if (length(hit) != 1L) {
      zt_proof_abort(
        "lean",
        sprintf("%s has no table t%d", what, row$id),
        output = output
      )
    }
    text <- hit[[1L]]
    text[[1L]] <- substring(text[[1L]], nchar(prefix) + 1L)
    text <- paste(text, collapse = "\n")
    tables[[length(tables) + 1L]] <- rsource_table(
      rsource_read(text),
      row,
      text
    )
  }
  names(tables) <- vapply(tr$inputs, `[[`, "", "name")
  tables
}

# Sample.lean: the `tests` random tables tier 2 runs in R (D19), drawn by
# Plausible's generators from the check's seed, at the sizes Plausible
# tries a claim on (`ZuProof.Sample.tables`).
check_sample_file <- function(head, tr, tests, seed) {
  ns <- tr$namespace
  draws <- vapply(
    tr$inputs,
    function(row) {
      sprintf(
        "  let t%d <- (Plausible.Arbitrary.arbitrary : Plausible.Gen (ZuProof.Sample %s))",
        row$id,
        row$struct
      )
    },
    ""
  )
  c(
    head,
    sprintf("#eval ZuProof.Sample.tables %d %d (do", tests, seed),
    draws,
    sprintf(
      "  pure [%s])",
      paste(
        vapply(
          tr$inputs,
          function(row) sprintf("(\"t%d\", t%d.rsource)", row$id, row$id),
          ""
        ),
        collapse = ", "
      )
    ),
    "",
    sprintf("end %s", ns),
    ""
  )
}

# The random tables Sample.lean printed: a list, one per sample, of the
# query's inputs (data frames named by input).
check_read_samples <- function(output, tr) {
  at <- grep("^#zuproof sample [0-9]+$", output)
  end <- which(output == "#zuproof end")
  lapply(at, function(a) {
    e <- end[end > a]
    if (!length(e)) {
      zt_proof_abort("lean", "Lean's random table has no end", output = output)
    }
    check_read_tables(
      output[seq.int(a + 1L, e[[1L]] - 1L)],
      tr,
      output,
      "Lean's random table"
    )
  })
}

# The query's inputs `tables` (data frames named by input) as zutables of
# their schemas, in the order of the query's arguments.
check_zutables <- function(q, schema, tables) {
  schemas <- if (inherits(schema, "zutable_schema")) {
    stats::setNames(list(schema), names(tables))
  } else {
    schema
  }
  args <- names(formals(q))
  lapply(args, function(a) {
    zutable::as_zutable(tables[[a]], schema = schemas[[a]])
  })
}

# Claim `cl` on the inputs `tables` as zutable runs the query: NA when an
# assumption does not hold on them (the sample is discarded), else TRUE or
# FALSE, TRUE when the query gives no result (zt_try(): as Lean's tests
# count it), with the `zutable_proof_r_error` as attribute `r_error` when R code
# raised its own error.
check_holds_r <- function(q, schema, cl, assumptions, tables) {
  zt <- check_zutables(q, schema, tables)
  for (a in assumptions) {
    if (!claim_eval(a, zt[[1L]])) {
      return(NA)
    }
  }
  res <- zt_try(do.call(q, zt))
  if (inherits(res, "zutable_proof_r_error")) {
    res$input <- tables
    return(structure(TRUE, r_error = res))
  }
  inherits(res, "error") || claim_eval(cl, res)
}

# Tier 2 in R (D19): claim `cl` on the random tables `samples`, the query
# run by zutable, r() nodes included. list(status) and, for a false claim,
# the counterexample, shrunk: rows dropped one at a time while it still
# meets the assumptions and fails the claim; and `r_error`, the first
# `zutable_proof_r_error` R code raised on a table (no result there), with the
# table as its `input`.
check_tier2_r <- function(q, schema, tr, cl, assumptions, samples) {
  usable <- 0L
  r_error <- NULL
  for (s in samples) {
    holds <- check_holds_r(q, schema, cl, assumptions, s)
    if (is.na(holds)) {
      next
    }
    usable <- usable + 1L
    if (is.null(r_error)) {
      r_error <- attr(holds, "r_error")
    }
    if (!holds) {
      s <- check_shrink_r(s, function(t) {
        check_holds_r(q, schema, cl, assumptions, t)
      })
      return(c(
        list(
          status = "false",
          counterexample = if (length(s) == 1L) s[[1L]] else s
        ),
        list(r_error = r_error)[!is.null(r_error)]
      ))
    }
  }
  c(
    list(status = if (usable) "tested" else "unknown"),
    list(r_error = r_error)[!is.null(r_error)]
  )
}

# A counterexample `tables` shrunk: rows dropped one at a time while
# `holds()` of the tables is still FALSE (not NA, which an assumption that
# fails gives).
check_shrink_r <- function(tables, holds) {
  repeat {
    smaller <- FALSE
    for (k in seq_along(tables)) {
      i <- 1L
      while (i <= nrow(tables[[k]])) {
        try <- tables
        try[[k]] <- tables[[k]][-i, , drop = FALSE]
        rownames(try[[k]]) <- NULL
        if (identical(as.vector(holds(try)), FALSE)) {
          tables <- try
          smaller <- TRUE
        } else {
          i <- i + 1L
        }
      }
    }
    if (!smaller) {
      return(tables)
    }
  }
}

# A proof_same() or proof_same_total() claim on the inputs `tables` as zutable runs its
# two queries `sd` (check_sides()): NA when an assumption does not hold on
# them, else whether check_replay_pair() finds no violation: the first
# query raising is no test, the second raising where the first does not,
# or other rows, a violation (D25).
check_pair_holds_r <- function(sd, schema, tr, assumptions, tables) {
  zt <- check_zutables(sd[[1L]]$q, schema, tables)
  for (a in assumptions) {
    if (!claim_eval(a, zt[[1L]])) {
      return(NA)
    }
  }
  !check_replay_pair(sd, schema, tr, tables)$violated
}

# Tier 2 in R of a proof_same() or proof_same_total() claim whose queries `sd` Lean does
# not run as zutable does (D29): as check_tier2_r(), both queries run by
# zutable on each random table.
check_tier2_pair_r <- function(sd, schema, tr, assumptions, samples) {
  usable <- 0L
  for (s in samples) {
    holds <- check_pair_holds_r(sd, schema, tr, assumptions, s)
    if (is.na(holds)) {
      next
    }
    usable <- usable + 1L
    if (!holds) {
      s <- check_shrink_r(s, function(t) {
        check_pair_holds_r(sd, schema, tr, assumptions, t)
      })
      return(list(
        status = "false",
        counterexample = if (length(s) == 1L) s[[1L]] else s
      ))
    }
  }
  list(status = if (usable) "tested" else "unknown")
}

# Runs a counterexample through zutable (the round trip of design §5.5):
# list(violated, error). `violated` is TRUE when zutable's result on it
# fails the claim; `error` holds the message of the error raised instead
# of a result (zt_try()), when there is one.
check_replay <- function(q, schema, tr, counterexample, cl) {
  inputs <- if (is.data.frame(counterexample)) {
    stats::setNames(list(counterexample), tr$inputs[[1L]]$name)
  } else {
    counterexample
  }
  tables <- check_zutables(q, schema, inputs)
  res <- zt_try(do.call(q, tables))
  if (inherits(res, "error")) {
    return(list(violated = FALSE, error = conditionMessage(res)))
  }
  list(violated = !claim_eval(cl, res), error = NULL)
}

#' @export
print.zutable_proof_report <- function(x, ...) {
  cat(x$query, "\n", sep = "")
  if (!length(x$claims)) {
    cat("  no claims: state them with proof_claim()\n")
    return(invisible(x))
  }
  width <- max(nchar(vapply(x$claims, `[[`, "", "description"), type = "width"))
  for (cl in x$claims) {
    pad <- strrep(" ", width - nchar(cl$description, type = "width"))
    how <- if (!is.null(cl$note)) paste0(" ", cl$note)
    detail <- switch(
      cl$status,
      proven = if (identical(cl$hand$status, "proven")) {
        "proven by hand"
      } else {
        "proven"
      },
      false = paste0("false", if (!is.null(how)) paste0(",", how)),
      check_tested_text(cl$status, cl, x)
    )
    cat("  ", cl$description, pad, "   ", detail, "\n", sep = "")
    if (length(cl$values)) {
      # The session's values the claim reads as `..name`, as proof_claim()
      # recorded them (zuproof#61).
      cat("    with ", claim_values_text(cl$values), "\n", sep = "")
    }
    if (identical(cl$hand$status, "broken")) {
      # The hand proof no longer proves the claim's statement (D27), and
      # what testing found.
      cat("    hand proof: ", hand_why(cl$hand, x), "\n", sep = "")
      if (cl$hand$reason %in% c("build", "check", "kernel")) {
        cat(
          paste0("      ", hand_error_lines(cl$hand$output, x$proofs$dir)),
          sep = "\n"
        )
      }
      if (identical(cl$status, "broken")) {
        cat("    ", check_tested_text(cl$tier2, cl, x), "\n", sep = "")
      }
    }
    if (identical(cl$status, "proven") && !is.null(cl$axioms)) {
      beyond <- axioms_beyond_lean(cl$axioms)
      cat("    axioms: ", axioms_describe(beyond, x$glosses), "\n", sep = "")
      if (
        identical(cl$reading, "exact") &&
          !"ZuProof.float64_exact" %in% beyond
      ) {
        # Proven on the exact reading of float64 the query computes, not
        # reads: what float64_exact's gloss would say.
        cat("    exact reading: ", axioms_gloss[[1L]], "\n", sep = "")
      }
      if (!is.null(cl$tier2) && !identical(cl$tier2, "false")) {
        # What tier 2 found after a proof on the exact reading (D31); a
        # counterexample zutable does not confirm is printed below.
        cat("    ", check_tested_text(cl$tier2, cl, x), "\n", sep = "")
      }
    }
    if (!is.null(cl$refused)) {
      cat("    no proof: ", conditionMessage(cl$refused), "\n", sep = "")
    }
    if (!is.null(cl$unaccepted)) {
      # The script's proof rests on an axiom proof_check() does not accept (zuproof#59).
      cat(
        "    no proof: the script's proof rests on ",
        paste(cl$unaccepted, collapse = ", "),
        ", which proof_check() does not accept\n",
        sep = ""
      )
    }
    if (!is.null(cl$r_error)) {
      cat(
        "    no result where R code raised an error, as on a random table: ",
        conditionMessage(cl$r_error$parent),
        "\n",
        sep = ""
      )
    }
    if ("proof" %in% cl$stopped && !identical(cl$status, "proven")) {
      cat("    no proof: ", check_stopped(x$timeout), "\n", sep = "")
    }
    if (!is.null(cl$counterexample)) {
      ce <- cl$counterexample
      several <- !is.data.frame(ce)
      if (!several) {
        ce <- list(ce)
      }
      for (k in seq_along(ce)) {
        cat(
          "    counterexample",
          if (several) sprintf(" (input `%s`)", names(ce)[[k]]),
          ":\n",
          sep = ""
        )
        lines <- if (nrow(ce[[k]])) {
          utils::capture.output(print(ce[[k]], row.names = FALSE))
        } else {
          sprintf(
            "no rows (columns %s)",
            paste(names(ce[[k]]), collapse = ", ")
          )
        }
        cat(paste0("      ", lines), sep = "\n")
      }
      if (!isTRUE(cl$replay$violated)) {
        cat(
          "    zutable does not fail the claim on it: the Lean model and",
          "zutable disagree; please report it\n"
        )
      } else if (!is.null(cl$replay$raised)) {
        # proof_same(q1, q2) where q2 raises and q1 does not (D25).
        cat(
          sprintf(
            "    zutable raises an error in %s, where %s gives a result: %s",
            cl$replay$raised,
            x$query,
            cl$replay$error
          ),
          "\n",
          sep = ""
        )
      }
    }
  }
  if (length(x$assumptions)) {
    cat("  assuming: ", paste(x$assumptions, collapse = "; "), "\n", sep = "")
  }
  if (length(x$translations)) {
    cat("  r() nodes:\n")
    for (tl in x$translations) {
      how <- switch(
        tl$level,
        "not modelled, an axiom of its columns",
        sprintf(
          "lean_as(), %s, the same on %d inputs",
          tl$definition,
          tl$inputs
        ),
        sprintf("translated from its body, the same on %d inputs", tl$inputs)
      )
      cat("    ", tl$text, ": ", how, "\n", sep = "")
    }
  }
  invisible(x)
}
