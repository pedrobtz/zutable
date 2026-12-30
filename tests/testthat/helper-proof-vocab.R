# zutable's vocabulary, as its ?vocabulary help page lists it (design
# §5.3). zutable does not export `zt_vocab`; the page is generated from it
# (zutable's design §7.1). It is read from man/vocabulary.Rd where the
# tests run from the source, as devtools::test() does since zuproof merged
# into zutable (#141), and through tools::Rd_db() from the installed
# package otherwise, as under R CMD check. Its limits: a type variable is written `T`,
# without the types it ranges over, and the special forms (`%in%`, `case`,
# `cast`) have no signatures.

# One row per entry and signature: entry, args (as the page writes them,
# "*" for an entry without signatures) and result.
vocab_signatures <- function() {
  man <- testthat::test_path("..", "..", "man", "vocabulary.Rd")
  rd <- if (file.exists(man)) {
    tools::parse_Rd(man, encoding = "UTF-8")
  } else {
    tools::Rd_db("zutable")[["vocabulary.Rd"]]
  }
  if (is.null(rd)) {
    stop("zutable has no ?vocabulary page", call. = FALSE)
  }
  tag <- function(x) attr(x, "Rd_tag")
  text <- function(x) paste(unlist(x), collapse = "")
  sections <- Filter(function(x) identical(tag(x), "\\section"), rd)
  section <- Filter(function(x) identical(text(x[[1L]]), "Functions"), sections)
  if (length(section) != 1L) {
    stop("?vocabulary has no Functions section", call. = FALSE)
  }
  describe <- Filter(
    function(x) identical(tag(x), "\\describe"),
    section[[1L]][[2L]]
  )
  items <- Filter(function(x) identical(tag(x), "\\item"), describe[[1L]])
  rows <- lapply(items, function(item) {
    entry <- text(item[[1L]])
    sigs <- vocab_parse_types(text(item[[2L]]))
    if (!nrow(sigs)) {
      sigs <- data.frame(args = "*", result = NA_character_)
    }
    cbind(entry = entry, sigs, stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}

# "... Types: (int32, int32) -> int32; (T, ...) -> T." as a data frame of
# args and result.
vocab_parse_types <- function(text) {
  m <- regmatches(text, regexpr("Types: .*$", text))
  if (!length(m)) {
    return(data.frame(args = character(), result = character()))
  }
  sigs <- strsplit(
    sub("\\.$", "", sub("^Types: ", "", m)),
    "; ",
    fixed = TRUE
  )[[1L]]
  data.frame(
    args = sub("^\\((.*)\\) -> .*$", "\\1", sigs),
    result = sub("^.* -> ", "", sigs),
    stringsAsFactors = FALSE
  )
}

# In scope (design §3): every operand among bool, int32, float64, string and
# date (float64 since Stage 5a), with a type variable `T` counted in (it
# ranges over them), and the special forms.
vocab_in_scope <- function(args) {
  vapply(
    args,
    function(a) {
      if (identical(a, "*") || !nzchar(a)) {
        return(TRUE)
      }
      all(
        strsplit(a, ", ", fixed = TRUE)[[1L]] %in%
          c("bool", "int32", "float64", "string", "date", "T", "...")
      )
    },
    NA,
    USE.NAMES = FALSE
  )
}

# The entries the vocab and float64 goldens record: entry, args and the
# Lean name the Lean compiler resolved.
golden_entries <- function() {
  paths <- c(golden_files("vocab"), golden_files("float64"))
  rows <- lapply(paths, function(path) {
    g <- read_golden(path)
    do.call(
      rbind,
      lapply(g$entries, function(e) {
        data.frame(
          plan = g$plan,
          entry = e[["entry"]],
          args = e[["args"]],
          lean = e[["lean"]],
          stringsAsFactors = FALSE
        )
      })
    )
  })
  do.call(rbind, rows)
}

# "entry | args", to compare signatures between tables.
vocab_key <- function(d) paste(d$entry, d$args, sep = " | ")
