# The vocabulary's help page is generated from the table itself
# (design §7.1), so the documentation cannot disagree with the checker.

zt_vocab_rd <- function() {
  item <- function(e) {
    sigs <- vapply(e$sigs, function(s) {
      a <- s$args
      if (isTRUE(s$variadic)) a[[length(a)]] <- paste0(a[[length(a)]], ", ...")
      r <- if (is.function(s$result)) "?" else s$result
      sprintf("(%s) -> %s", paste(a, collapse = ", "), r)
    }, "")
    syn <- if (length(e$synonyms)) {
      sprintf(" Also spelt %s.", paste0("\\code{", e$synonyms, "}", collapse = ", "))
    } else ""
    what <- if (nzchar(e$doc)) paste0(" ", zt_case_map(substr(e$doc, 1, 1), upper = TRUE),
                                      substring(e$doc, 2), ".") else ""
    sig_text <- if (length(sigs)) paste0(" Types: ", paste(unique(sigs), collapse = "; "), ".") else ""
    sprintf("\\item{\\code{%s}}{%s%s%s%s}", gsub("%", "\\\\%", e$name),
            if (e$kind == "aggregate") "Aggregate." else "",
            what, syn, gsub("%", "\\\\%", sig_text))
  }
  c(
    "@section Functions:",
    "Every function allowed in a clause, with the argument and result types it takes. T is one type throughout a signature.",
    "\\describe{",
    vapply(zt_vocab, item, ""),
    "}"
  )
}

#' The expression vocabulary
#'
#' Clauses of the bracket are written in a closed vocabulary of typed
#' functions: SQL's names, with R's spellings as synonyms. A function
#' outside it is a `zutable_type_error` at plan time; `r(expr, type)`
#' evaluates arbitrary R in the local executor, with its result type
#' declared and checked.
#'
#' Where R and SQL differ the vocabulary chooses one rule, the same in
#' every engine: a double's `NA` is the missing value and `NaN` a value,
#' equal to itself and above every number; strings compare by bytes;
#' aggregates skip missing values and give `NA` over none; `int32`
#' arithmetic that overflows is an error, and so is date arithmetic or
#' truncation that leaves a date's range, 2^31 - 2 days either side of
#' 1970-01-01; `upper()` and `lower()` map ASCII letters the same in every
#' locale; `paste0()` gives `NA` when any
#' part is `NA`; `ifelse()` gives `NA` for an `NA` condition, while
#' `case()` skips it; `substr()` takes R's start and stop. A literal takes
#' the type of its context when it is exactly representable there, so
#' `qty + 1` is `int32` and `day >= "2026-01-01"` compares dates. An
#' aggregate of a constant reads its group's rows, so `sum(1L)` counts
#' them.
#'
#' `sum()` and `mean()` of a `float64` are R's, which add in `long double`
#' where the platform has one (80 bits on x86_64 Linux and Windows, plain
#' `double` on arm64 macOS) and `mean()` in two passes, so their last bits,
#' and an overflow such as `sum(c(1e308, 1e308, -1e308))`, can differ
#' between platforms and from another engine.
#'
#' @eval zt_vocab_rd()
#' @examples
#' z <- zutable(day = as.Date(c("2026-01-05", "2026-02-10", "2026-02-20")),
#'              qty = c(3L, 5L, NA))
#' z[where = qty > 2, select = .(month = date_trunc("month", day),
#'                                more = qty + 1L, txt = cast(qty, string))]
#' # case() skips an NA condition; ifelse() would give NA.
#' z[select = .(size = case(qty > 4 ~ "big", TRUE ~ "small"))]
#' # r() runs arbitrary R, its result type declared.
#' z[select = .(half = r(qty / 2, float64))]
#' @name vocabulary
#' @aliases r cast case
NULL
