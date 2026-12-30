import ZuProof.Types

/-!
# Dates

The proleptic Gregorian calendar, by H. Hinnant's `days_from_civil` and
`civil_from_days`, the algorithms `zutable` uses (its `R/cast.R`), with
floor division.
-/

namespace ZuProof.Zt

/-- Days since 1970-01-01 of year `y`, month `m`, day `d`. -/
def daysFromCivil (y m d : Int) : Int :=
  let y := if m ≤ 2 then y - 1 else y
  let era := y.fdiv 400
  let yoe := y - era * 400
  let doy := (153 * (m + (if m > 2 then -3 else 9)) + 2).fdiv 5 + d - 1
  let doe := yoe * 365 + yoe.fdiv 4 - yoe.fdiv 100 + doy
  era * 146097 + doe - 719468

/-- Year, month and day of a count of days since 1970-01-01. -/
def civilFromDays (z : Int) : Int × Int × Int :=
  let z := z + 719468
  let era := z.fdiv 146097
  let doe := z - era * 146097
  let yoe := (doe - doe.fdiv 1460 + doe.fdiv 36524 - doe.fdiv 146096).fdiv 365
  let doy := doe - (365 * yoe + yoe.fdiv 4 - yoe.fdiv 100)
  let mp := (5 * doy + 2).fdiv 153
  let d := doy - (153 * mp + 2).fdiv 5 + 1
  let m := if mp < 10 then mp + 3 else mp - 9
  (yoe + era * 400 + (if m ≤ 2 then 1 else 0), m, d)

/-- `year(x)` of a date. -/
def year (x : Option Date) : Option Int := do
  let a ← x
  pure (civilFromDays a.days).1

/-- `month(x)` of a date, 1 to 12. -/
def month (x : Option Date) : Option Int := do
  let a ← x
  pure (civilFromDays a.days).2.1

/-- `day(x)` of a date, the day of the month. -/
def day (x : Option Date) : Option Int := do
  let a ← x
  pure (civilFromDays a.days).2.2

/-- The units `date_trunc()` takes for a date. `zutable` raises a value
error for any other; a translator refuses them before Lean sees them. -/
inductive DateUnit where
  | year | quarter | month | week | day
  deriving Repr, DecidableEq

/-- `date_trunc(unit, x)` of a date: the first day of its year, quarter,
month or week (weeks start on Monday), or the date itself. -/
def dateTrunc (unit : DateUnit) (x : Option Date) : Option Date := do
  let a ← x
  let (y, m, _) := civilFromDays a.days
  pure ⟨match unit with
    | .year => daysFromCivil y 1 1
    | .quarter => daysFromCivil y ((m - 1).fdiv 3 * 3 + 1) 1
    | .month => daysFromCivil y m 1
    -- 1970-01-01 was a Thursday: Monday is day -3 modulo 7.
    | .week => a.days - (a.days + 3).fmod 7
    | .day => a.days⟩

end ZuProof.Zt
