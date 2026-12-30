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
