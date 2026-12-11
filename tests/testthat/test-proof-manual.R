# The PDF manual: R CMD Rd2pdf runs pdflatex with inputenc's utf8, which
# knows Latin-1 (`é`, `§`, `±`, the guillemets) and refuses the rest, a
# Greek letter included (#29). devtools::check() passes --no-manual, so the
# suite checks the Rd sources instead: their characters beyond ASCII lie in
# Latin-1. Needs the package root's man/; skips without it.
test_that("the Rd sources hold no character the PDF manual cannot set", {
  man <- root_file("man")
  files <- list.files(man, pattern = "[.]Rd$", full.names = TRUE)
  expect_gt(length(files), 0L)
  bad <- character()
  for (file in files) {
    lines <- readLines(file, encoding = "UTF-8", warn = FALSE)
    for (i in seq_along(lines)) {
      points <- utf8ToInt(lines[[i]])
      beyond <- points[points > 0xFFL]
      if (length(beyond) > 0L) {
        bad <- c(bad, sprintf(
          "%s:%d: %s", basename(file), i,
          paste(sprintf("U+%04X", unique(beyond)), collapse = " ")
        ))
      }
    }
  }
  expect_identical(bad, character())
})
