# the report prints tier 2 in R's note, and how each r() node was read

    Code
      print(report)
    Output
      q
        a is never negative   proven
          axioms: q.R.absolute_eq (R's absolute is Fixture.absolute, tested on 10000 inputs), ZuProof.float64_exact (float64 read as exact rationals: no rounding, NaN or infinities), q.r1 (r(seq_along(v), int32), not modelled)
        i counts from 1       tested in zutable; r() not modelled: no counterexample in 100 random tables
        some i is 1           unknown, tested in zutable; r() not modelled: too few of 100 random tables met the assumptions
        r() nodes:
          r(absolute(x), float64): lean_as(), Fixture.absolute, the same on 10000 inputs
          r(gain(x, y), float64): translated from its body, the same on 10000 inputs
          r(seq_along(v), int32): not modelled, an axiom of its columns

