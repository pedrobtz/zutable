# Hand proofs (design §5.5, tier 3, D27; roadmap Stage 7), for
# test-proofs.R: the risk example of design §1 and the directory of Lean
# modules that holds its hand proof.

# The input of design §1's query.
risk_schema <- function() {
  zutable::schema(desk = string, pnl_base = float64, pnl_stress = float64)
}

# The user's directory of Lean modules, as proof_check(lean = ) takes it, under a
# path with a space and, in a UTF-8 session, a letter beyond ASCII: a copy
# of tests/testthat/fixtures/proofs (Proofs/loss_by_desk.lean, the hand
# proof of "no desk is NA"), or, given `proofs`, a directory whose
# Proofs/<name>.lean holds each element's lines; `modules`, other modules
# beside Proofs/, each element's lines at its name's path (`Risk/Util`).
# Removed when the calling test ends.
local_proofs <- function(
  proofs = NULL,
  modules = list(),
  env = parent.frame()
) {
  pattern <- if (isTRUE(l10n_info()[["UTF-8"]])) {
    "hand proofs é "
  } else {
    "hand proofs "
  }
  dir <- withr::local_tempdir(pattern = pattern, .local_envir = env)
  dir.create(file.path(dir, "Proofs"))
  if (is.null(proofs)) {
    src <- test_path("fixtures", "proofs", "Proofs")
    for (f in list.files(src)) {
      file.copy(file.path(src, f), file.path(dir, "Proofs", f))
    }
  } else {
    for (name in names(proofs)) {
      write_utf8(
        paste0(paste(proofs[[name]], collapse = "\n"), "\n"),
        file.path(dir, "Proofs", paste0(name, ".lean"))
      )
    }
  }
  for (name in names(modules)) {
    path <- file.path(dir, paste0(name, ".lean"))
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    write_utf8(paste0(paste(modules[[name]], collapse = "\n"), "\n"), path)
  }
  dir
}

# A module of the user's that overrides `<` on Int (zuproof#37): every pair
# compares as less, decidably so.
int_lt_override <- function() {
  c(
    "instance (priority := high) userIntLT : LT Int := ⟨fun _ _ => True⟩",
    paste(
      "instance (priority := high) userIntLTDec (a b : Int) :",
      "Decidable (a < b) := isTrue trivial"
    )
  )
}

# The lines of a hand proof file for the query `query`: its import, then
# `body` in the query's namespace.
proof_file <- function(query, body) {
  c(
    sprintf("import Checks.%s", query),
    "",
    sprintf("namespace %s", query),
    "",
    body,
    "",
    sprintf("end %s", query)
  )
}

# Design §1's query, assigned to the name the claims and the hand proof
# use: `loss_by_desk <- risk_query()`.
risk_query <- function() {
  function(positions) {
    positions[
      where = desk != "XVA",
      select = .(
        loss = sum(ifelse(pnl_stress - pnl_base > 0, pnl_stress - pnl_base, 0))
      ),
      by = desk
    ]
  }
}
