# Changelog

## zutable 0.1.0

- Initial CRAN submission.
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
