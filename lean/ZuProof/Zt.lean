import ZuProof.Zt.Arith
import ZuProof.Zt.Compare
import ZuProof.Zt.String
import ZuProof.Zt.Date
import ZuProof.Zt.Aggregate
import ZuProof.Zt.Cast

/-!
# Vocabulary

One definition per `zt_vocab` entry and signature in scope, in
`ZuProof.Zt`, with its `NA` rule (`zutable` D46): a missing operand gives a
missing result unless the entry says otherwise. The entries on `bool`,
`int32`, `string` and `date` (design §3), by family:

- `Zt.Arith`: `+ - * / %/% %% ^`, `abs`, `sqrt`, `exp`, `log`, `round`,
  `floor`, `ceiling`, and the date arithmetic;
- `Zt.Compare`: `== != < <= > >=`, `between`, `& | !`, `is.na`,
  `coalesce`, `ifelse`, `%in%`, `case`;
- `Zt.String`: `nchar`, `upper`, `lower`, `substr`, `concat`, `trim`,
  `like`, `starts_with`;
- `Zt.Date`: `year`, `month`, `day`, `date_trunc`;
- `Zt.Aggregate`: `count`, `count_distinct`, `sum`, `mean`, `min`, `max`,
  `first`, `last`, `any`, `all`;
- `Zt.Cast`: `cast`.

`R/vocabulary.R` maps each entry and signature to its name here
(design §5.3).
-/
