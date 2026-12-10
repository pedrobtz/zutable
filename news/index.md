# Changelog

## zutable 0.1.0

- Initial CRAN submission.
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
