# The expression vocabulary

Clauses of the bracket are written in a closed vocabulary of typed
functions: SQL's names, with R's spellings as synonyms. A function
outside it is a `zutable_type_error` at plan time; `r(expr, type)`
evaluates arbitrary R in the local executor, with its result type
declared and checked.

## Details

Where R and SQL differ the vocabulary chooses one rule, the same in
every engine: a double's `NA` is the missing value and `NaN` a value,
equal to itself and above every number; strings compare by bytes;
aggregates skip missing values and give `NA` over none; `int32`
arithmetic that overflows is an error, and so is date arithmetic or
truncation that leaves a date's range, 2^31 - 2 days either side of
1970-01-01; `upper()` and `lower()` map ASCII letters the same in every
locale; [`paste0()`](https://rdrr.io/r/base/paste.html) gives `NA` when
any part is `NA`; [`ifelse()`](https://rdrr.io/r/base/ifelse.html) gives
`NA` for an `NA` condition, while `case()` skips it;
[`substr()`](https://rdrr.io/r/base/substr.html) takes R's start and
stop. A literal takes the type of its context when it is exactly
representable there, so `qty + 1` is `int32` and `day >= "2026-01-01"`
compares dates. An aggregate of a constant reads its group's rows, so
`sum(1L)` counts them.

[`sum()`](https://rdrr.io/r/base/sum.html) and
[`mean()`](https://rdrr.io/r/base/mean.html) of a `float64` are R's,
which add in `long double` where the platform has one (80 bits on x86_64
Linux and Windows, plain `double` on arm64 macOS) and
[`mean()`](https://rdrr.io/r/base/mean.html) in two passes, so their
last bits, and an overflow such as `sum(c(1e308, 1e308, -1e308))`, can
differ between platforms and from another engine.

## Functions

Every function allowed in a clause, with the argument and result types
it takes. T is one type throughout a signature.

- `+`:

  Arithmetic. Types: (int32, int32) -\> int32; (float64, float64) -\>
  float64; (int32, float64) -\> float64; (float64, int32) -\> float64;
  (date, int32) -\> date; (int32, date) -\> date.

- `-`:

  Arithmetic. Types: (int32, int32) -\> int32; (float64, float64) -\>
  float64; (int32, float64) -\> float64; (float64, int32) -\> float64;
  (date, int32) -\> date; (date, date) -\> int32; (int32) -\> int32;
  (float64) -\> float64.

- `*`:

  Arithmetic. Types: (int32, int32) -\> int32; (float64, float64) -\>
  float64; (int32, float64) -\> float64; (float64, int32) -\> float64.

- `/`:

  Arithmetic; always float64. Types: (int32, int32) -\> float64;
  (float64, float64) -\> float64; (int32, float64) -\> float64;
  (float64, int32) -\> float64.

- `%/%`:

  Floor division; a zero int32 divisor gives NA. Types: (int32, int32)
  -\> int32; (float64, float64) -\> float64; (int32, float64) -\>
  float64; (float64, int32) -\> float64.

- `%%`:

  Modulo with the divisor's sign. Types: (int32, int32) -\> int32;
  (float64, float64) -\> float64; (int32, float64) -\> float64;
  (float64, int32) -\> float64.

- `^`:

  Power, as R's ^; always float64. Types: (int32, int32) -\> float64;
  (float64, float64) -\> float64; (int32, float64) -\> float64;
  (float64, int32) -\> float64.

- `abs`:

  Types: (int32) -\> int32; (float64) -\> float64.

- `sqrt`:

  Types: (int32) -\> float64; (float64) -\> float64.

- `exp`:

  Types: (int32) -\> float64; (float64) -\> float64.

- `log`:

  Natural logarithm. Types: (int32) -\> float64; (float64) -\> float64.

- `round`:

  Rounding half to even, as R. Types: (int32) -\> int32; (float64) -\>
  float64; (int32, int32) -\> int32; (float64, int32) -\> float64.

- `floor`:

  Types: (int32) -\> int32; (float64) -\> float64.

- `ceiling`:

  Types: (int32) -\> int32; (float64) -\> float64.

- `==`:

  Comparison. Types: (T, T) -\> bool; (int32, float64) -\> bool;
  (float64, int32) -\> bool; (timestamp, timestamp) -\> bool.

- `!=`:

  Comparison. Types: (T, T) -\> bool; (int32, float64) -\> bool;
  (float64, int32) -\> bool; (timestamp, timestamp) -\> bool.

- `<`:

  Comparison. Types: (T, T) -\> bool; (int32, float64) -\> bool;
  (float64, int32) -\> bool; (timestamp, timestamp) -\> bool.

- `<=`:

  Comparison. Types: (T, T) -\> bool; (int32, float64) -\> bool;
  (float64, int32) -\> bool; (timestamp, timestamp) -\> bool.

- `>`:

  Comparison. Types: (T, T) -\> bool; (int32, float64) -\> bool;
  (float64, int32) -\> bool; (timestamp, timestamp) -\> bool.

- `>=`:

  Comparison. Types: (T, T) -\> bool; (int32, float64) -\> bool;
  (float64, int32) -\> bool; (timestamp, timestamp) -\> bool.

- `between`:

  Lo \<= x \<= hi. Types: (T, T, T) -\> bool; (int32, float64, float64)
  -\> bool; (float64, int32, int32) -\> bool.

- `&`:

  Three-valued and. Types: (bool, bool) -\> bool.

- `|`:

  Three-valued or. Types: (bool, bool) -\> bool.

- `!`:

  Not. Types: (bool) -\> bool.

- `is.na`:

  Missing; NaN is a value, not missing. Also spelt `is_null`. Types:
  (bool) -\> bool; (int32) -\> bool; (float64) -\> bool; (string) -\>
  bool; (date) -\> bool; (timestamp) -\> bool; (enum) -\> bool; (binary)
  -\> bool; (list) -\> bool; (struct) -\> bool; (int64) -\> bool;
  (decimal) -\> bool.

- `coalesce`:

  The first value that is not missing. Types: (T, ...) -\> T.

- `ifelse`:

  An NA condition gives NA, as in R. Types: (bool, T, T) -\> T.

- `nchar`:

  Number of characters. Also spelt `length`. Types: (string) -\> int32.

- `upper`:

  ASCII letters alike in every locale; other letters as the platform
  maps them. Also spelt `toupper`. Types: (string) -\> string.

- `lower`:

  ASCII letters alike in every locale; other letters as the platform
  maps them. Also spelt `tolower`. Types: (string) -\> string.

- `substr`:

  Characters start to stop, as R's substr(). Types: (string, int32,
  int32) -\> string.

- `concat`:

  Joins strings; NA if any is NA. Also spelt `paste0`. Types: (string,
  ...) -\> string.

- `trim`:

  Removes spaces, tabs and line breaks at both ends. Also spelt
  `trimws`. Types: (string) -\> string.

- `like`:

  SQL LIKE: % any run, \_ one character. Types: (string, string) -\>
  bool.

- `starts_with`:

  Also spelt `startsWith`. Types: (string, string) -\> bool.

- `year`:

  Types: (date) -\> int32; (timestamp) -\> int32.

- `month`:

  Types: (date) -\> int32; (timestamp) -\> int32.

- `day`:

  Types: (date) -\> int32; (timestamp) -\> int32.

- `date_trunc`:

  The start of the year, quarter, month, week (Monday), day, hour,
  minute or second. Types: (string, date) -\> arg2; (string, timestamp)
  -\> arg2.

- `count`:

  Aggregate. Rows, or values that are not missing. Types: () -\> int32;
  (bool) -\> int32; (int32) -\> int32; (float64) -\> int32; (string) -\>
  int32; (date) -\> int32; (timestamp) -\> int32; (enum) -\> int32;
  (binary) -\> int32; (list) -\> int32; (struct) -\> int32; (int64) -\>
  int32; (decimal) -\> int32.

- `count_distinct`:

  Aggregate. Distinct values that are not missing. Also spelt
  `n_distinct`. Types: (bool) -\> int32; (int32) -\> int32; (float64)
  -\> int32; (string) -\> int32; (date) -\> int32; (timestamp) -\>
  int32; (enum) -\> int32.

- `sum`:

  Aggregate. Always float64. Types: (int32) -\> float64; (float64) -\>
  float64.

- `mean`:

  Aggregate. Also spelt `avg`. Types: (int32) -\> float64; (float64) -\>
  float64.

- `min`:

  Aggregate. Types: (bool) -\> arg1; (int32) -\> arg1; (float64) -\>
  arg1; (string) -\> arg1; (date) -\> arg1; (timestamp) -\> arg1.

- `max`:

  Aggregate. Types: (bool) -\> arg1; (int32) -\> arg1; (float64) -\>
  arg1; (string) -\> arg1; (date) -\> arg1; (timestamp) -\> arg1.

- `first`:

  Aggregate. The first value, missing or not. Types: (T) -\> T.

- `last`:

  Aggregate. The last value, missing or not. Types: (T) -\> T.

- `any`:

  Aggregate. Types: (bool) -\> bool.

- `all`:

  Aggregate. Types: (bool) -\> bool.

- `%in%`:

  Membership in a set of constants; NA for a missing value.

- `case`:

  `condition ~ value` pairs and `.default`; an NA condition is skipped.

- `cast`:

  Conversion that errors on the first value it cannot represent.

## Examples

``` r
z <- zutable(day = as.Date(c("2026-01-05", "2026-02-10", "2026-02-20")),
             qty = c(3L, 5L, NA))
z[where = qty > 2, select = .(month = date_trunc("month", day),
                               more = qty + 1L, txt = cast(qty, string))]
#> <zutable> 2 rows x 3 columns
#>   month      more    txt
#>   <date>     <int32> <string>
#> 1 2026-01-01 4       3
#> 2 2026-02-01 6       5
# case() skips an NA condition; ifelse() would give NA.
z[select = .(size = case(qty > 4 ~ "big", TRUE ~ "small"))]
#> <zutable> 3 rows x 1 column
#>   size
#>   <string>
#> 1 small
#> 2 big
#> 3 small
# r() runs arbitrary R, its result type declared.
z[select = .(half = r(qty / 2, float64))]
#> <zutable> 3 rows x 1 column
#>   half
#>   <float64>
#> 1 1.5
#> 2 2.5
#> 3 NA
```
