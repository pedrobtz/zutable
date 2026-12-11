# Sorted values (test-altrep.R): the metadata of a zutable ALTREP wrapper,
# c(sorted, no_na) or NULL, and a wrapper with metadata of the caller's
# choosing, true or not.
sorted_meta <- function(x) .Call(zt_sorted_meta, x)
sorted_wrap <- function(x, sorted, no_na) .Call(zt_sorted_wrap, x, sorted, no_na)

# Strings for test-collate.R: case, accents, punctuation, digits, and one
# text composed and decomposed.
collate_pool <- function() {
  c(
    "b", "a", "B", "A", "", NA, "\u00e9", "e", "E", "f", "ab", "Ab", "a b",
    "co-op", "coop", "\u00e9a", "eb", "\u00c5ngstr\u00f6m", "zebra", "Zebra",
    # The same text composed and decomposed: equal to the collator.
    "\u00e9t\u00e9", "e\u0301te\u0301", "10", "9", "\u4e2d\u6587"
  )
}

# ICU's locale for the test: under a C or POSIX locale ICU collates by code
# point, which is byte order, and collate = TRUE would be untested.
local_icu_locale <- function(locale = "en_US", env = parent.frame()) {
  old <- stringi::stri_locale_get()
  suppressMessages(stringi::stri_locale_set(locale))
  withr::defer(suppressMessages(stringi::stri_locale_set(old)), envir = env)
}

# Case mapping of ASCII (D67, #130): every ASCII character but NUL, one
# per string, then text mixing ASCII with the Turkish i's (dotless and
# dotted) and an accent.
ascii_chars <- function() intToUtf8(1:127, multiple = TRUE)

case_text <- function() {
  c(ascii_chars(), "title Case", "İstanbul i I ı café", NA)
}

# The oracle: the code points of A-Z or a-z moved by 32, every other ASCII
# character kept. `got` must have as many characters as `x` and agree with
# it at each ASCII character of `x`; a non-ASCII one maps as the platform
# does (D45), so it is not compared.
expect_ascii_case <- function(got, x, upper, info = NULL) {
  from <- if (upper) 97:122 else 65:90
  shift <- if (upper) -32L else 32L
  testthat::expect_identical(is.na(got), is.na(x), info = info)
  for (k in which(!is.na(x))) {
    have <- utf8ToInt(enc2utf8(x[[k]]))
    out <- utf8ToInt(enc2utf8(got[[k]]))
    ascii <- have <= 127L
    want <- ifelse(have %in% from, have + shift, have)
    ok <- length(out) == length(have) && identical(out[ascii], want[ascii])
    testthat::expect_true(ok, info = paste(info, encodeString(x[[k]]), "->",
                                           encodeString(got[[k]])))
  }
}

# LC_CTYPE for the calling test, or a skip naming the locale the system
# lacks.
local_ctype <- function(locale, env = parent.frame()) {
  old <- Sys.getlocale("LC_CTYPE")
  ok <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
  testthat::skip_if(!nzchar(ok), sprintf("the system has no %s locale", locale))
  withr::defer(Sys.setlocale("LC_CTYPE", old), envir = env)
}

# upper() and lower() on the case text, in both local executors.
check_case_mapping <- function(info) {
  x <- case_text()
  z <- zutable(s = x)
  for (ex in c("kernel", "reference")) {
    withr::local_options(zutable.executor = ex)
    r <- z[select = .(u = upper(s), l = lower(s), tu = toupper(s), tl = tolower(s))]
    expect_ascii_case(r$u, x, TRUE, info = paste(info, ex))
    expect_ascii_case(r$l, x, FALSE, info = paste(info, ex))
    testthat::expect_identical(r$tu, r$u, info = paste(info, ex))
    testthat::expect_identical(r$tl, r$l, info = paste(info, ex))
    testthat::expect_identical(z[upper(s) == "I", ]$s, c("I", "i"), info = paste(info, ex))
    testthat::expect_identical(z[lower(s) == "i", ]$s, c("I", "i"), info = paste(info, ex))
  }
}
