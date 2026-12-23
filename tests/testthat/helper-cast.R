# Helpers of test-cast.R, kept here so that test_check(shuffle = TRUE)
# defines them before any test runs.

# The nearest whole microsecond of each double, exactly, by an error-free
# transformation in plain double arithmetic: x * 1e6 is p + e with p the
# rounded product and e its exact error (Dekker's product; 1e6 needs no
# split, having 20 bits). Neither R's formatter nor zutable takes part: R's
# sprintf() writes wrong digits past about the 16th on Windows arm64, where
# long double is a double (#137), so an oracle reading "%.60f" was wrong
# there. Valid for |x| below 2^33 seconds; no double there lies exactly
# halfway between two microseconds.
us_oracle <- function(x) {
  vapply(x, function(v) {
    p <- v * 1e6
    c <- 134217729 * v # 2^27 + 1: Veltkamp's split of v
    hi <- c - (c - v)
    lo <- v - hi
    e <- (hi * 1e6 - p) + lo * 1e6
    # The exact product is f + d + e, d in [0, 1) exact and |e| at most
    # half p's last place, so only d == 0.5 needs e to decide.
    f <- floor(p)
    d <- p - f
    stopifnot(d != 0.5 || e != 0)
    if (d > 0.5 || (d == 0.5 && e > 0)) f + 1 else f
  }, 0)
}

us_text <- function(us) {
  sec <- floor(us / 1e6)
  micro <- us - sec * 1e6
  frac <- ifelse(micro == 0, "", sub("0+$", "", sprintf(".%06d", as.integer(micro))))
  paste0(format(.POSIXct(sec, "UTC"), "%Y-%m-%d %H:%M:%S", tz = "UTC"), frac)
}
