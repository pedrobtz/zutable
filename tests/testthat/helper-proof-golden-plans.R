# The golden test plans on zutable, written by hand until Stage 3 has a
# translator. lean/Golden/Core.lean has the same plans on the Lean model;
# test-golden-core.R checks each plan's R text equals the golden's `query`.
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
  )
)
