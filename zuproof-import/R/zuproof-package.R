#' @keywords internal
"_PACKAGE"

# The import makes zuproof's namespace zutable-aware: zutable reads a
# bracket on a table as a query only where the calling namespace imports
# zutable (its zt_aware()), and the queries in zuproof's tests, run under
# R CMD check, are functions of this namespace.
## usethis namespace: start
#' @importFrom zutable is_zutable
## usethis namespace: end
NULL
