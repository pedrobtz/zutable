# A file of the package root that the suite's runner needs: absent from an
# installed copy of the tests and from the built tarball, where it skips.
root_file <- function(...) {
  path <- testthat::test_path("..", "..", ...)
  if (!file.exists(path)) {
    testthat::skip("the package root is not above the tests")
  }
  path
}
