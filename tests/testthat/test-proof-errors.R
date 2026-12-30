# The proof code's conditions (design §21 decision 8): each is
# `zutable_proof_<kind>_error`, then `zutable_proof_error` and
# `zutable_error`, and zt_try() keeps a proof error apart from the
# executor's own.

test_that("every condition the proof code raises inherits from zutable_error", {
  # The kinds, read from the calls in R/: a kind added later is checked too.
  files <- list.files(
    test_path("..", "..", "R"),
    pattern = "^proof-.*[.]R$",
    full.names = TRUE
  )
  skip_if(!length(files), "R/ is not beside the tests (an installed check)")
  text <- paste(unlist(lapply(files, readLines)), collapse = "\n")
  calls <- regmatches(
    text,
    gregexpr('zt_proof_abort\\(\\s*"[a-z_]+"', text)
  )[[1L]]
  kinds <- unique(sub('.*"([a-z_]+)"$', "\\1", calls))
  expect_setequal(
    kinds,
    c(
      "type", "plan", "unsupported", "claim", "toolchain", "lean",
      "install", "translation"
    )
  )
  for (kind in kinds) {
    cnd <- tryCatch(zt_proof_abort(kind, "m"), error = identity)
    expect_identical(
      class(cnd),
      c(
        sprintf("zutable_proof_%s_error", kind),
        "zutable_proof_error",
        "zutable_error",
        "error",
        "condition"
      ),
      label = kind
    )
  }
  # The R error of an r() node, which zt_try() returns rather than raises.
  r <- zt_try(stop("boom"))
  expect_s3_class(r, "zutable_proof_r_error")
  expect_s3_class(r, "zutable_error")
  # And the exported functions' refusals.
  expect_error(lean_source(1), class = "zutable_error")
  expect_error(lean_source(1), class = "zutable_proof_type_error")
})

test_that("zt_try() keeps zutable's own errors and wraps a proof error as the query's", {
  # The executor's own failure is the model's Failure: returned as it is.
  own <- zt_try(zutable_abort("value", "a value error"))
  expect_s3_class(own, "zutable_value_error")
  expect_false(inherits(own, "zutable_proof_r_error"))
  # A proof error is a zutable_error too, but raised while a counterexample
  # replays it is the query's R error, not a Failure.
  proof <- zt_try(zt_proof_abort("unsupported", "a proof error"))
  expect_s3_class(proof, "zutable_proof_r_error")
  expect_s3_class(proof$parent, "zutable_proof_unsupported_error")
  # Any other R error likewise.
  other <- zt_try(stop("an R error"))
  expect_s3_class(other, "zutable_proof_r_error")
  expect_identical(conditionMessage(other$parent), "an R error")
})
