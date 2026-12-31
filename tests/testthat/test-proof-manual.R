# The PDF manual: R CMD Rd2pdf runs pdflatex with inputenc's utf8, which
# knows Latin-1 (`é`, `§`, `±`, the guillemets) and refuses the rest, a
# Greek letter included (zuproof#29). Every R CMD check leg passes --no-manual,
# so the suite checks the Rd files instead: their characters beyond ASCII
# lie in Latin-1. The package root's man/ where the tests run from the
# source, else the installed package's Rd database, which R CMD check's
# installed copy has (zuproof#44).
test_that("the Rd files hold no character the PDF manual cannot set", {
  rd <- rd_texts()
  expect_gt(length(rd), 0L)
  bad <- character()
  for (name in names(rd)) {
    lines <- strsplit(rd[[name]], "\n", fixed = TRUE)[[1L]]
    for (i in seq_along(lines)) {
      points <- utf8ToInt(lines[[i]])
      beyond <- points[points > 0xFFL]
      if (length(beyond) > 0L) {
        bad <- c(bad, sprintf(
          "%s:%d: %s", name, i,
          paste(sprintf("U+%04X", unique(beyond)), collapse = " ")
        ))
      }
    }
  }
  expect_identical(bad, character())
})

# Since the merge (#141) the help is zutable's: it fetches the Lean model
# from zutable's repository and keeps elan in zutable's cache, and a page
# that said zuproof's sent a reader to the archived repository (#179).
# `ZuProof`, the Lean library, and the Lean-side names (`zuproof_kernel`)
# keep theirs (design §21.1).
test_that("no help page names zuproof as the package (#179)", {
  rd <- rd_texts()
  expect_gt(length(rd), 0L)
  bad <- character()
  for (name in names(rd)) {
    lines <- strsplit(rd[[name]], "\n", fixed = TRUE)[[1L]]
    hit <- grepl("\\bzuproof(?![_#[:alnum:]])", lines, perl = TRUE)
    bad <- c(bad, sprintf("%s:%d: %s", name, which(hit), lines[hit]))
  }
  expect_identical(bad, character())
})
