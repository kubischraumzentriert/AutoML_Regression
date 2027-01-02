source("modules/model_decision.R")
y <- 1:6
p <- list(base = y + 2, log = y, blend = y + 1)
fold <- rep(1:3, 2)
d <- select_regression_candidate(y, p, fold, "base")
stopifnot(d$selected == "base", d$status == "needs_holdout", d$oof_candidate == "log")
h <- list(row_id = 101:103, truth = c(10, 20, 30), predictions = list(
  base = c(12, 22, 32), log = c(10, 20, 30)))
stopifnot(select_regression_candidate(y, p, fold, "base", h, development_ids = 1:6)$selected == "log")
overlap <- h
overlap$row_id <- 1:3
stopifnot(inherits(try(select_regression_candidate(y, p, fold, "base", overlap,
  development_ids = 1:6), silent = TRUE), "try-error"))
h$predictions$log <- h$truth + 3
stopifnot(select_regression_candidate(y, p, fold, "base", h, development_ids = 1:6)$selected == "base")
stopifnot(select_regression_candidate(y, p, fold, "base", metric = "mae", min_gain = 3)$selected == "base")
r <- residual_diagnostics(y, y + c(0, 0, 0, 0, 0, 2), rep("a", 6), min_n = 2)
stopifnot(r$top_1pct_sse_share == 1, r$overall$bias == 1/3, r$segments$a$n == 6)
stopifnot(!should_train_candidate(10, 9, 5, 6), should_train_candidate(10, NULL, 5, 4),
          !should_train_candidate(10, 10, 5, 4), should_train_candidate(10, 9, 5, 4))
stopifnot(inherits(try(select_regression_candidate(y, p, rep(1, 6), "base"), silent = TRUE), "try-error"))
uneven <- select_regression_candidate(rep(0, 5),
  list(base = c(5, 0, 0, 0, 0), candidate = c(0, 4, 4, 4, 4)),
  c(1, 2, 2, 2, 2), "base",
  holdout = list(row_id = 101, truth = 0, predictions = list(base = 2, candidate = 0)),
  development_ids = 1:5)
stopifnot(mean(uneven$fold_gains) > 0, uneven$oof_gain < 0, uneven$selected == "base")
cat("Model decision tests: OK\n")
