# Changelog

## zutable 0.1.0

- Initial CRAN submission.
- A `float64` constant in DuckDB SQL is written with all 17 significant
  digits on Windows arm64 too, where R’s
  [`sprintf()`](https://rdrr.io/r/base/sprintf.html) lost those past
  about the 16th (`0.1` became `CAST(0.1 AS DOUBLE)`, `2^53 - 1` read
  back as `2^53`); the SQL’s other numbers are written the same way
  ([\#137](https://github.com/pedrobtz/zutable/issues/137)).
- [`abs()`](https://rdrr.io/r/base/MathFun.html) of an `int32` is its
  absolute value; it returned its argument
  ([\#117](https://github.com/pedrobtz/zutable/issues/117)).
  `round(x, digits)` of an `int32` rounds to a multiple of `10^-digits`,
  half to even, gives `NA` for a missing `digits`, and is an overflow
  error past the `int32` range; it ignored `digits`
  ([\#118](https://github.com/pedrobtz/zutable/issues/118)).
- An aggregate of a constant is computed over the group’s rows, as SQL
  does, so `sum(1L)` is the group’s row count; it was folded to the
  constant when the query was planned
  ([\#126](https://github.com/pedrobtz/zutable/issues/126)).
- `cast(b, string)` of a `bool` column with no `TRUE` or `FALSE` gives a
  character vector
  ([\#119](https://github.com/pedrobtz/zutable/issues/119)), and
  `cast(s, timestamp)` of a column with no values no longer fails.
  [`cast()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  from text to a `timestamp("s")` or `timestamp("ms")` refuses a finer
  part, as from a timestamp.
- `upper()`, `lower()`, `trim()` and `cast(, bool)` take text holding
  the noncharacters U+FFFE and U+FFFF, which have no case; they raised a
  bare `simpleError`
  ([\#129](https://github.com/pedrobtz/zutable/issues/129)).
- The DuckDB emitter refuses what the local executor refuses: an `int32`
  result of -2^31 (R’s `NA`) from `+`, `-`, `*`,
  [`round()`](https://rdrr.io/r/base/Round.html) and `date - date`
  ([\#120](https://github.com/pedrobtz/zutable/issues/120)); text
  [`cast()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  cannot read ([\#121](https://github.com/pedrobtz/zutable/issues/121)),
  a `float64` that is not a whole `int32`
  ([\#127](https://github.com/pedrobtz/zutable/issues/127)), and a date
  or timestamp out of a timestamp’s range or finer than its unit.
  `cast(d, string)` writes years outside 0000 to 9999 as the local
  executor does
  ([\#132](https://github.com/pedrobtz/zutable/issues/132)).
- [`sum()`](https://rdrr.io/r/base/sum.html) and
  [`mean()`](https://rdrr.io/r/base/mean.html) of a `float64` are R’s,
  which add in `long double` where the platform has one, so their last
  bits can differ between platforms and engines
  ([\#131](https://github.com/pedrobtz/zutable/issues/131)).
- A date is whole days within 2^31 - 2 of 1970-01-01, DuckDB’s finite
  `DATE`. An infinite date, or one beyond that, is a
  `zutable_value_error` on entry, from
  [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  and as a caller’s constant, and so is `date + int32`, `date - int32`
  or `date_trunc()` whose result leaves the range, in both executors.
  `date_trunc()` of a date is emitted in DuckDB’s date functions, so it
  no longer fails there for dates beyond its `TIMESTAMP` range
  ([\#128](https://github.com/pedrobtz/zutable/issues/128)).
- `upper()` and `lower()` map ASCII letters by their own table, whatever
  the locale, so `upper("i")` is `"I"` under `tr_TR.UTF-8` too
  ([\#130](https://github.com/pedrobtz/zutable/issues/130)).
- [`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
  returns the typed plan of a query, a function of its input tables,
  built from their schemas alone, as a documented list with a version
  ([\#116](https://github.com/pedrobtz/zutable/issues/116)).
- In `having`, an aggregate’s arguments read the group’s input rows and
  a name outside an aggregate reads the result, in both executors; an
  aggregate over a column only the result has is an error. An aggregate
  of a caller’s constant counts the group’s rows in the reference
  executor too ([\#123](https://github.com/pedrobtz/zutable/issues/123),
  [\#124](https://github.com/pedrobtz/zutable/issues/124)).
