# an aggregate in having over a result-only column is refused (#123)

    Code
      x[, .(s = sum(v)), by = g, having = max(s) > 5]
    Condition
      Error in `[.zutable`:
      ! in `having`, an aggregate reads the input's columns; `s` is a column of the result only, so `max()` cannot aggregate it

