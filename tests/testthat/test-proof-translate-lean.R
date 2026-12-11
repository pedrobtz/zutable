# The translator end to end (design §5.2, §7): the Lean source it writes
# for a plan compiles, and its `run`, evaluated by Lean on a golden input,
# gives what zutable's local executor returns for the same query on the
# same input. The input compared is the one Lean echoes back, so both sides
# are known to have run on the same rows. Needs Lean; skips without it.

for (set in c("core", "vocab", "float64", "steps")) {
  local({
    set <- set
    test_that(
      sprintf(
        "every %s golden plan, translated, runs in Lean as in zutable",
        set
      ),
      {
        dir <- lean_built()
        goldens <- lapply(golden_files(set), read_golden)
        names(goldens) <- vapply(goldens, `[[`, "", "plan")
        plans <- golden_plans[[set]][names(goldens)]
        res <- expect_lean_runs_as_zutable(
          dir,
          plans,
          golden_schemas()[[set]],
          function(name) goldens[[name]]$cases,
          set = set
        )
        # Every case but those a known zutable issue covers whole.
        expect_identical(res$compared, golden_case_count(set, "local"))
        # And the cases are the committed goldens': what lean/GenGolden.lean
        # computed from lean/Golden/Gen/, which tools/golden-plans.R writes
        # with the same translator.
        for (name in names(goldens)) {
          expect_identical(
            res$got[[name]]$cases,
            goldens[[name]]$cases,
            label = name
          )
        }
      }
    )
  })
}

test_that("lean_source() of the snapshot plans compiles as written, and runs as in zutable", {
  dir <- lean_built()
  plans <- translate_plans()
  sources <- vapply(names(plans), translate_source, "")
  out <- lean_run(dir, lean_join_sources(sources))
  expect(
    identical(out$status, 0L),
    paste(c("Lean failed:", utils::tail(out$output, 40L)), collapse = "\n")
  )

  # Each plan's inputs: the golden inputs of its schema, and some of its own.
  core <- read_golden(golden_path("core", "sum_count_by_g.txt"))$cases
  vocab <- read_golden(golden_path("vocab", "having.txt"))$cases
  digits <- list(
    table = "digits",
    input = list(
      x = list(
        types = c(g = "string", v = "int32", f = "bool"),
        nullable = c(g = TRUE, v = TRUE, f = TRUE),
        columns = list(
          g = c("1", "2", NA, "1", "-7"),
          v = c(1L, 5L, NA, -3L, 1073741823L),
          f = c(TRUE, FALSE, TRUE, TRUE, NA)
        )
      )
    )
  )
  names_case <- list(
    table = "names",
    input = list(
      x = list(
        types = c(
          def = "int32",
          `a b` = "string",
          rec = "bool",
          `rec'` = "int32",
          mk = "int32",
          `x.y` = "int32",
          `_u` = "int32"
        ),
        nullable = c(
          def = TRUE,
          `a b` = TRUE,
          rec = TRUE,
          `rec'` = TRUE,
          mk = TRUE,
          `x.y` = TRUE,
          `_u` = TRUE
        ),
        columns = list(
          def = c(1L, 0L, NA, 3L),
          `a b` = c("p", "q", "r", NA),
          rec = c(TRUE, NA, FALSE, TRUE),
          `rec'` = c(1L, 2L, 3L, 4L),
          mk = c(NA, 2L, 3L, 4L),
          `x.y` = c(5L, 6L, 7L, 8L),
          `_u` = c(9L, 10L, NA, 12L)
        )
      )
    )
  )
  # float64: the special values, and a table whose `y` casts to int32.
  floats <- list(
    table = "floats",
    input = list(
      x = list(
        types = c(
          b = "bool",
          i = "int32",
          j = "int32",
          x = "float64",
          y = "float64"
        ),
        nullable = c(b = TRUE, i = TRUE, j = TRUE, x = TRUE, y = TRUE),
        columns = list(
          b = c(TRUE, TRUE, FALSE, NA, TRUE, TRUE, TRUE),
          i = c(1L, 1L, 2L, NA, 2L, 1L, 2L),
          j = c(0L, 2L, -1L, 3L, NA, 1L, 2L),
          x = c(0.5, -0, 0, NaN, 1e300, 2.675, -Inf),
          y = c(3, -1, 0, 7, NA, 2, 1)
        )
      )
    )
  )
  float64 <- c(
    read_golden(golden_path("float64", "by_x.txt"))$cases,
    list(floats)
  )
  schemas <- translate_schemas()
  for (s in names(schemas)) {
    in_schema <- Filter(function(p) identical(p$schema, schemas[[s]]), plans)
    cases <- switch(
      s,
      core = c(core, list(digits)),
      vocab = vocab,
      float64 = float64,
      names = list(names_case)
    )
    res <- expect_lean_runs_as_zutable(
      dir,
      lapply(in_schema, `[[`, "q"),
      schemas[[s]],
      function(name) cases
    )
    expect_identical(res$compared, length(in_schema) * length(cases))
  }
})

test_that("names and text beyond ASCII reach Lean and come back unchanged", {
  dir <- lean_built()
  # A name beyond ASCII is a symbol only in a UTF-8 session: elsewhere R
  # itself turns it into "<U+00E9>", before zutable or the translator.
  utf8_session()
  ete <- "\u00e9t\u00e9"
  schema <- do.call(
    zutable::schema,
    stats::setNames(list("string", "int32"), c(ete, "n"))
  )
  q <- function(x) NULL
  body(q) <- substitute(
    x[n > 0L, .(col, tag = concat(col, suffix), k = nchar(col))],
    list(col = as.name(ete), suffix = "\u00e0\u4e2d\U0001F600")
  )
  case <- list(
    table = "beyond",
    input = list(
      x = list(
        types = stats::setNames(c("string", "int32"), c(ete, "n")),
        nullable = stats::setNames(c(TRUE, TRUE), c(ete, "n")),
        columns = stats::setNames(
          list(c("\u00df", "\U0001F600x", NA, "a"), c(1L, 2L, 3L, 0L)),
          c(ete, "n")
        )
      )
    )
  )
  res <- expect_lean_runs_as_zutable(
    dir,
    list(beyond = q),
    schema,
    function(name) list(case)
  )
  expect_identical(res$compared, 1L)
  got <- res$got$beyond$cases[[1L]]$expected$columns
  expect_identical(
    got$tag,
    c(
      "\u00df\u00e0\u4e2d\U0001F600",
      "\U0001F600x\u00e0\u4e2d\U0001F600",
      NA
    )
  )
})

test_that("the Lean tokens the translator quotes are Lean's identifier-like tokens", {
  dir <- lean_built()
  out <- lean_run(
    dir,
    c(
      "import ZuProof",
      "import Golden.Write",
      "open Lean in",
      "#eval show CoreM Unit from do",
      "  let tt := Lean.Parser.getTokenTable (<- getEnv)",
      paste(
        "  let toks := tt.values.filter fun (s : String) =>",
        "(s.toList.headD ' ').isAlpha && s.all (fun c => c.isAlphanum || c == '_')"
      ),
      "  for t in toks do IO.println t"
    )
  )
  expect_identical(out$status, 0L)
  expect_setequal(out$output, lean_tokens)
})

test_that("the namespaces a query's name cannot take are Lean's root namespaces (#41)", {
  dir <- lean_built()
  out <- lean_run(
    dir,
    c(
      "import ZuProof",
      "open Lean in",
      "#eval show CoreM Unit from do",
      "  let aux (c : String) : Bool :=",
      "    c.startsWith \"_\" || c == \"eq_def\" || c == \"congr_simp\" ||",
      "      [\"match_\", \"eq_\", \"proof_\"].any fun p =>",
      "        let r := (c.drop p.length).toString",
      "        c.startsWith p && !r.isEmpty && r.all Char.isDigit",
      "  let mut roots : Std.HashSet String := {}",
      "  for (n, _) in (<- getEnv).constants.toList do",
      "    match n.components with",
      "    | .str .anonymous s :: .str .anonymous c :: _ =>",
      "      if !aux c then roots := roots.insert s",
      "    | .str .anonymous s :: _ :: _ => roots := roots.insert s",
      "    | _ => pure ()",
      "  for s in roots.toList do IO.println s"
    )
  )
  expect_identical(out$status, 0L)
  expect_setequal(out$output, lean_roots)
  # A query of each name the review found failing, refused for that.
  q <- function(t) t[v > 0L, .(v)]
  s <- zutable::schema(v = int32)
  for (name in c("Id", "StateT", "ReaderT", "ExceptT", "EStateM", "Task")) {
    expect_true(name %in% lean_roots, label = name)
    src <- lean_file(lean_translate(zutable::zt_plan(q, s), "q"))
    src <- gsub("namespace q\n", sprintf("namespace %s\n", name), src)
    src <- gsub("end q\n", sprintf("end %s\n", name), src)
    got <- lean_run(dir, strsplit(src, "\n", fixed = TRUE)[[1L]])
    expect_false(identical(got$status, 0L), label = name)
  }
})
