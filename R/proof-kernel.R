# What Lean's kernel says about a proof (design §5.7, D34 to D37). proof_check()
# takes every verdict on a proof from zuproof_kernel, the executable of
# zuproof's Lean package (lean/ZuProof/Kernel.lean), and none from a
# message a Lean file prints: a file of the user's can redefine any
# command, `#print axioms` included (zuproof#38). zuproof_kernel imports the
# modules proof_check() built, running none of their code, and answers in lines
# of its own, which name every Lean name in hex: nothing it prints is text
# a user wrote.

# The hex of each string's UTF-8 bytes, two lowercase digits per byte.
kernel_hex <- function(x) {
  vapply(
    enc2utf8(as.character(x)),
    function(s) {
      paste(sprintf("%02x", as.integer(charToRaw(s))), collapse = "")
    },
    "",
    USE.NAMES = FALSE
  )
}

# The text whose UTF-8 bytes `x` writes in hex; NA where `x` is not hex
# of at least one byte, or not UTF-8, or holds a NUL.
kernel_unhex <- function(x) {
  vapply(
    x,
    function(h) {
      if (!grepl("^([0-9a-f]{2})+$", h)) {
        return(NA_character_)
      }
      starts <- seq.int(1L, nchar(h), by = 2L)
      bytes <- as.raw(strtoi(substring(h, starts, starts + 1L), 16L))
      if (any(bytes == as.raw(0L))) {
        return(NA_character_)
      }
      s <- rawToChar(bytes)
      Encoding(s) <- "UTF-8"
      if (validUTF8(s)) s else NA_character_
    },
    "",
    USE.NAMES = FALSE
  )
}

# A Lean name, its string components `components`, as zuproof_kernel reads
# it: each component's hex, joined by `.`.
kernel_name <- function(components) {
  paste(kernel_hex(components), collapse = ".")
}

# How zuproof_kernel writes the key of the name of string components
# `components`: `s` and each one's hex, joined by `.`. Two names have one
# key only when they are the same name.
kernel_key <- function(components) {
  paste0("s", kernel_hex(components), collapse = ".")
}

# The requests file of one run of zuproof_kernel: the modules `imports`
# (each a vector of name components), then `requests`, one word a line.
kernel_requests <- function(imports, requests) {
  c(
    as.vector(rbind("import", vapply(imports, kernel_name, ""))),
    requests
  )
}

# The statuses each request ends with.
kernel_statuses <- list(
  axioms = c("ok", "missing"),
  hand = c("none", "float", "exact", "type", "check"),
  lift = c("ok", "missing", "check"),
  module = c("ok", "missing")
)

# What zuproof_kernel answered, in `output`, to the requests `kinds` (each
# `axioms`, `hand`, `lift` or `module`), tagged `tags`, in order: a list
# named by tag, each list(status; axioms, the axioms as Lean prints their
# names; keys, their kernel_key()s; message, why the kernel refused, as
# text). Read strictly: the lines that start `#zuproof` are answers, in
# their grammar, one `end` per request, in order, with a status its kind
# has, and `done` last; any other is a `zutable_proof_lean_error`.
kernel_read <- function(output, tags, kinds) {
  fail <- function(why) {
    zt_proof_abort(
      "lean",
      paste(
        c(
          sprintf("zuproof_kernel's answer %s:", why),
          utils::tail(output, 40L)
        ),
        collapse = "\n"
      ),
      output = output
    )
  }
  lines <- sub("\r$", "", output)
  lines <- lines[startsWith(lines, "#zuproof")]
  answers <- lapply(tags, function(t) {
    list(status = NA_character_, axioms = character(), keys = character())
  })
  names(answers) <- tags
  t <- 1L
  done <- FALSE
  key_re <- "^[sn][0-9a-f]+(\\.[sn][0-9a-f]+)*$"
  for (line in lines) {
    if (done) {
      fail("goes on after `done`")
    }
    w <- strsplit(line, " ", fixed = TRUE)[[1L]]
    if (identical(w, c("#zuproof", "done"))) {
      if (t <= length(tags)) {
        fail(sprintf("ends before request %s", tags[[t]]))
      }
      done <- TRUE
      next
    }
    if (length(w) < 3L || w[[1L]] != "#zuproof" || t > length(tags)) {
      fail("holds a line zutable cannot read")
    }
    if (!identical(w[[3L]], tags[[t]])) {
      fail(sprintf("answers out of order, at request %s", tags[[t]]))
    }
    tag <- tags[[t]]
    if (w[[2L]] == "axiom" && length(w) == 5L) {
      shown <- kernel_unhex(w[[5L]])
      if (!grepl(key_re, w[[4L]]) || is.na(shown)) {
        fail(sprintf("names an axiom zutable cannot read, for %s", tag))
      }
      answers[[tag]]$keys <- c(answers[[tag]]$keys, w[[4L]])
      answers[[tag]]$axioms <- c(answers[[tag]]$axioms, shown)
    } else if (w[[2L]] == "message" && length(w) == 4L) {
      text <- kernel_unhex(w[[4L]])
      if (is.na(text) || !is.null(answers[[tag]]$message)) {
        fail(sprintf("has a message zutable cannot read, for %s", tag))
      }
      answers[[tag]]$message <- text
    } else if (w[[2L]] == "end" && length(w) == 4L) {
      if (!w[[4L]] %in% kernel_statuses[[kinds[[t]]]]) {
        fail(sprintf("ends %s with a status zutable does not know", tag))
      }
      answers[[tag]]$status <- w[[4L]]
      t <- t + 1L
    } else {
      fail("holds a line zutable cannot read")
    }
  }
  if (!done) {
    fail("has no `done`")
  }
  answers
}

# The keys of the axioms a proof about the query of translation `tr` may
# rest on and be proven (D37, zuproof#59): Lean's own, which classical proofs use;
# `ZuProof.float64_exact`, the exact reading's; and the query's own, which
# proof_check() declares: per level-1 r() node, its axiom on each reading, per
# lean_as() node, that R's function is its definition (D18, D30). The
# report lists the last two beside the proof.
kernel_allowed <- function(tr) {
  ns <- tr$query
  own <- list(
    "propext",
    c("Classical", "choice"),
    c("Quot", "sound"),
    c("ZuProof", "float64_exact")
  )
  for (rec in tr$rnodes) {
    if (rec$level == 1L) {
      own <- c(own, list(c(ns, rec$name), c(ns, "Exact", rec$name)))
    } else if (rec$level == 2L) {
      own <- c(own, list(c(ns, "R", paste0(rec$fn, "_eq"))))
    }
  }
  vapply(own, kernel_key, "")
}

# The axioms of an answer `a` beyond the keys `allowed`, as Lean prints
# their names.
kernel_unaccepted <- function(a, allowed) {
  a$axioms[!a$keys %in% allowed]
}
