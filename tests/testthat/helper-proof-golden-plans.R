# The golden test plans, written once, on zutable. tools/golden-plans.R
# translates them with zuproof's translator into lean/Golden/Gen/, which the
# golden generator runs on the model; test-golden-core.R and
# test-golden-vocab.R check each plan's R text equals the golden's `query`,
# and run the plan in zutable. A new plan goes here, then tools/golden.sh.
golden_plans <- list(
  core = list(
    filter_f = function(x) x[where = f],
    filter_ge = function(x) x[v >= 1L],
    filter_eq = function(x) x[g == "a"],
    project_v_key = function(x) x[, .(v, key = g)],
    sum_count_by_g = function(x) x[, .(s = sum(v), n = count()), by = g],
    sum_count_all = function(x) x[, .(s = sum(v), n = count())],
    count_by_f = function(x) x[, .(n = count()), by = f],
    sum_by_v = function(x) x[, .(s = sum(v)), by = v],
    filter_sum_count_by_g = function(x) x[f, .(s = sum(v), n = count()), by = g]
  ),
  vocab = list(
    add = function(x) x[, .(r = i + j)],
    sub = function(x) x[, .(r = i - j)],
    mul = function(x) x[, .(r = i * j)],
    neg = function(x) x[, .(r = -i)],
    date_arith = function(x) x[, .(p = d + i, q = i + d, m = d - i, n = d - e)],
    div = function(x) x[, .(r = i / j)],
    int_div = function(x) x[, .(r = i %/% j)],
    mod = function(x) x[, .(r = i %% j)],
    pow = function(x) x[, .(r = i^j)],
    math = function(x) {
      x[, .(
        a = abs(i),
        sq = sqrt(i),
        ex = exp(i),
        lg = log(i),
        fl = floor(i),
        ce = ceiling(i)
      )]
    },
    round = function(x) x[, .(r1 = round(i), r2 = round(i, j))],
    eq = function(x) x[, .(rb = b == c, ri = i == j, rs = s == t, rd = d == e)],
    ne = function(x) x[, .(rb = b != c, ri = i != j, rs = s != t, rd = d != e)],
    lt = function(x) x[, .(rb = b < c, ri = i < j, rs = s < t, rd = d < e)],
    le = function(x) x[, .(rb = b <= c, ri = i <= j, rs = s <= t, rd = d <= e)],
    gt = function(x) x[, .(rb = b > c, ri = i > j, rs = s > t, rd = d > e)],
    ge = function(x) x[, .(rb = b >= c, ri = i >= j, rs = s >= t, rd = d >= e)],
    between = function(x) {
      x[, .(
        rb = between(b, c, TRUE),
        ri = between(i, -3L, j),
        rs = between(s, "B", t),
        rd = between(d, e, d)
      )]
    },
    logic = function(x) x[, .(a = b & c, o = b | c, n = !b)],
    is_na = function(x) {
      x[, .(rb = is.na(b), ri = is.na(i), rs = is.na(s), rd = is.na(d))]
    },
    coalesce = function(x) {
      x[, .(
        rb = coalesce(b, c),
        ri = coalesce(i, j),
        rs = coalesce(s, t, "z"),
        rd = coalesce(d, e)
      )]
    },
    ifelse = function(x) {
      x[, .(
        rb = ifelse(b, c, b),
        ri = ifelse(b, i, j),
        rs = ifelse(c, s, t),
        rd = ifelse(b, d, e)
      )]
    },
    `in` = function(x) {
      x[, .(ri = i %in% c(1L, 5L, -7L), rs = s %in% c("a", "", "NA"))]
    },
    case = function(x) {
      x[, .(
        rs = case(i > 1L ~ "big", b ~ "b", .default = "small"),
        ri = case(b ~ i, c ~ j, .default = 0L)
      )]
    },
    nchar = function(x) x[, .(r = nchar(s))],
    upper_lower = function(x) x[, .(u = upper(s), l = lower(s))],
    substr = function(x) x[, .(r = substr(s, i, j))],
    concat = function(x) x[, .(r2 = concat(s, t), r3 = concat(s, "-", t))],
    trim = function(x) x[, .(r = trim(s))],
    like = function(x) x[, .(r = like(s, t))],
    starts_with = function(x) x[, .(r = starts_with(s, t))],
    date_parts = function(x) x[, .(y = year(d), m = month(d), dd = day(d))],
    date_trunc = function(x) {
      x[, .(
        y = date_trunc("year", d),
        q = date_trunc("quarter", d),
        m = date_trunc("month", d),
        w = date_trunc("week", d),
        dd = date_trunc("day", d)
      )]
    },
    cast_bool = function(x) {
      x[, .(
        rb = cast(b, bool),
        ri = cast(b, int32),
        rf = cast(b, float64),
        rs = cast(b, string)
      )]
    },
    cast_int32 = function(x) {
      x[, .(
        ri = cast(i, int32),
        rb = cast(i, bool),
        rf = cast(i, float64),
        rs = cast(i, string)
      )]
    },
    cast_date = function(x) {
      x[, .(rd = cast(d, date), rs = cast(d, string), rt = cast(s, string))]
    },
    cast_string_bool = function(x) x[, .(r = cast(s, bool))],
    cast_string_int32 = function(x) x[, .(r = cast(s, int32))],
    cast_string_float64 = function(x) x[, .(r = cast(s, float64))],
    cast_string_date = function(x) x[, .(r = cast(s, date))],
    count = function(x) {
      x[,
        .(
          n = count(),
          nb = count(c),
          ni = count(i),
          ns = count(s),
          nd = count(d)
        ),
        by = b
      ]
    },
    count_distinct = function(x) {
      x[,
        .(
          nb = count_distinct(c),
          ni = count_distinct(i),
          ns = count_distinct(s),
          nd = count_distinct(d)
        ),
        by = b
      ]
    },
    sum_mean = function(x) x[, .(sm = sum(i), mn = mean(i)), by = b],
    min = function(x) {
      x[, .(rb = min(c), ri = min(i), rs = min(s), rd = min(d)), by = b]
    },
    max = function(x) {
      x[, .(rb = max(c), ri = max(i), rs = max(s), rd = max(d)), by = b]
    },
    first = function(x) {
      x[, .(rb = first(c), ri = first(i), rs = first(s), rd = first(d)), by = b]
    },
    last = function(x) {
      x[, .(rb = last(c), ri = last(i), rs = last(s), rd = last(d)), by = b]
    },
    any_all = function(x) x[, .(an = any(c), al = all(c)), by = b],
    aggregate_all = function(x) {
      x[, .(
        n = count(),
        sm = sum(i),
        mn = mean(i),
        lo = min(s),
        hi = max(d),
        fi = first(i),
        la = last(s),
        an = any(c),
        al = all(c),
        nd = count_distinct(s)
      )]
    },
    # having (zutable D52, as amended by its #123): the bare `i` is the
    # result's count, the `i` inside max() the input's.
    having = function(x) {
      x[, .(i = count()), by = b, having = i > 2L & max(i) > 5L]
    },
    having_all = function(x) x[, .(n = count()), having = n > 2L],
    # A group-level int32 check: a group of two rows or more overflows.
    group_overflow = function(x) x[, .(m = count() * 1073741824L), by = b],
    # Several steps: filter, project, filter, aggregate.
    chain = function(x) {
      x[c, .(b, w = i * 2L)][w > 0L, .(n = count(), hi = max(w)), by = b]
    },
    # Two keys, one an expression, and a key read outside an aggregate.
    keys = function(x) x[, .(n = count(), b2 = b), by = .(y = year(d), b)]
  ),
  # float64 (Stage 5a): every zt_vocab entry on float64, and the int32
  # operand of a mixed signature (`i + y`, `x == j`), widened. Each plan
  # reads x(b bool, i, j int32, x, y float64), lean/Golden/Float64.lean.
  float64 = list(
    add = function(x) x[, .(r = x + y, ri = i + y, rj = x + j)],
    sub = function(x) x[, .(r = x - y, ri = i - y, rj = x - j, n = -x)],
    mul = function(x) x[, .(r = x * y, ri = i * y, rj = x * j)],
    div = function(x) x[, .(r = x / y, ri = i / y, rj = x / j)],
    int_div = function(x) x[, .(r = x %/% y, ri = i %/% y, rj = x %/% j)],
    mod = function(x) x[, .(r = x %% y, ri = i %% y, rj = x %% j)],
    pow = function(x) x[, .(r = x^y, ri = i^y, rj = x^j)],
    math = function(x) {
      x[, .(
        a = abs(x),
        sq = sqrt(x),
        ex = exp(x),
        lg = log(x),
        fl = floor(x),
        ce = ceiling(x)
      )]
    },
    round = function(x) x[, .(r1 = round(x), r2 = round(x, j))],
    eq = function(x) x[, .(r = x == y, ri = i == y, rj = x == j)],
    ne = function(x) x[, .(r = x != y, ri = i != y, rj = x != j)],
    lt = function(x) x[, .(r = x < y, ri = i < y, rj = x < j)],
    le = function(x) x[, .(r = x <= y, ri = i <= y, rj = x <= j)],
    gt = function(x) x[, .(r = x > y, ri = i > y, rj = x > j)],
    ge = function(x) x[, .(r = x >= y, ri = i >= y, rj = x >= j)],
    between = function(x) {
      x[, .(
        r = between(x, y, 2.5),
        ri = between(i, x, y),
        rj = between(x, i, j)
      )]
    },
    is_na = function(x) x[, .(r = is.na(x))],
    coalesce = function(x) x[, .(r = coalesce(x, y, 0.5))],
    ifelse = function(x) x[, .(r = ifelse(b, x, y))],
    `in` = function(x) x[, .(r = x %in% c(0.5, -1, 0))],
    case = function(x) x[, .(r = case(x > 1 ~ y, b ~ x, .default = 0.25))],
    cast = function(x) x[, .(rf = cast(x, float64), ri = cast(x, int32))],
    count = function(x) x[, .(n = count(x), nd = count_distinct(x)), by = b],
    sum_mean = function(x) x[, .(sm = sum(x), mn = mean(x)), by = b],
    min_max = function(x) x[, .(lo = min(x), hi = max(x)), by = b],
    first_last = function(x) x[, .(fi = first(x), la = last(x)), by = b],
    # A float64 key: NaN one group, -0 and 0 one group, NA another.
    by_x = function(x) x[, .(n = count(), s = sum(y)), by = x],
    aggregate_all = function(x) {
      x[, .(
        sm = sum(x),
        mn = mean(x),
        lo = min(x),
        hi = max(x),
        nd = count_distinct(x)
      )]
    }
  )
)
