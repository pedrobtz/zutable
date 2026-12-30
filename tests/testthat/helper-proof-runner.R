# A file of the package root that the suite's runner needs: absent from an
# installed copy of the tests and from the built tarball, where it skips.
root_file <- function(...) {
  path <- testthat::test_path("..", "..", ...)
  if (!file.exists(path)) {
    testthat::skip("the package root is not above the tests")
  }
  path
}

# The package's Rd files as text, named by file: man/ of the package root
# where the tests run from the source, else the Rd database of the
# installed package (R CMD check's), deparsed from its parsed Rd (zuproof#44):
# its text as the package's encoding, UTF-8, has it, where the session's
# would read the bytes otherwise.
rd_texts <- function() {
  man <- testthat::test_path("..", "..", "man")
  if (dir.exists(man)) {
    files <- list.files(man, pattern = "[.]Rd$", full.names = TRUE)
    return(stats::setNames(
      vapply(
        files,
        function(f) {
          paste(readLines(f, encoding = "UTF-8", warn = FALSE), collapse = "\n")
        },
        ""
      ),
      basename(files)
    ))
  }
  db <- tools::Rd_db("zutable")
  vapply(
    db,
    function(rd) {
      text <- paste(as.character(rd, deparse = TRUE), collapse = "")
      if (identical(Encoding(text), "unknown")) text else enc2utf8(text)
    },
    ""
  )
}
