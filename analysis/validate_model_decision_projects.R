source("modules/model_decision.R")
source("modules/target_transform_validation.R")
library(data.table)
root <- "C:/Users/HP/ML_Learning"
read_project <- function(project, file) fread(file.path(root, project, "_artifacts", file))
check_positions <- function(ids, train) {
  stopifnot(is.numeric(ids), !anyNA(ids), all(is.finite(ids)), all(ids == floor(ids)),
            !anyDuplicated(ids), all(ids >= 1 & ids <= nrow(train)))
  ids
}
diamond <- read_project("openml-diamonds-regression", "log_blend_raw_oof_2028_repeat.csv")
diamond_train <- fread(file.path(root, "openml-diamonds-regression", "train.csv"),
                       select = c("row_id", "price"))
stopifnot(isTRUE(all.equal(diamond$truth, diamond_train$price[check_positions(diamond$row_id, diamond_train)])))
diamond_base <- .6 * diamond$gb + .4 * diamond$cb
house <- read_project("openml-house-prices-regression", "house_log_oof_2026.csv")
house_train <- fread(file.path(root, "openml-house-prices-regression", "train.csv"),
                     select = c("row_id", "SalePrice"))
# house_oof_log_blend.R stores positional indices in row_id.
house_truth <- house_train$SalePrice[check_positions(house$row_id, house_train)]
house_base <- .6 * house$gb + .4 * house$cb
allstate <- read_project("openml-allstate-claims-severity", "allstate_oof_log_42574.csv")
all_train <- fread(file.path(root, "openml-allstate-claims-severity", "train.csv"),
                   select = c("row_id", "loss"))
# The Allstate experiment also stores positional indices.
all_truth <- all_train$loss[check_positions(allstate$row_id, all_train)]
cases <- list(
  diamonds = list(y = diamond$truth, base = diamond_base, log = diamond$log_gb, fold = diamond$fold, metric = "rmse"),
  house = list(y = house_truth, base = house_base, log = house$log_gb, fold = house$fold, metric = "rmse"),
  allstate = list(y = all_truth, base = allstate$raw, log = log(allstate$log), fold = allstate$fold, metric = "mae")
)
for (name in names(cases)) {
  z <- cases[[name]]
  stopifnot(all(is.finite(z$y)), all(z$y > 0), all(is.finite(z$log)),
            !anyNA(z$fold), length(unique(z$fold)) >= 2L)
  log_pred <- blend <- rep(NA_real_, length(z$y))
  weights <- numeric()
  # Cross-fit the meta layer only; base models are not retrained here.
  for (f in unique(z$fold)) {
    va <- which(z$fold == f)
    tr <- which(z$fold != f)
    smear <- if (z$metric == "rmse") fit_log_smearing(z$y[tr], z$log[tr]) else 1
    lp <- predict_log_target(z$log[tr], smear)
    w <- fit_oof_blend_weight(z$y[tr], z$base[tr], lp, z$metric)$weight
    log_pred[va] <- predict_log_target(z$log[va], smear)
    blend[va] <- predict_oof_blend(z$base[va], log_pred[va], w)
    weights <- c(weights, w)
  }
  preds <- list(base = z$base, log = log_pred, blend = blend)
  decision <- select_regression_candidate(z$y, preds, z$fold, "base", metric = z$metric)
  diag <- residual_diagnostics(z$y, preds[[decision$oof_candidate]])
  cat("\n", name, "metric:", z$metric, "mean weight:", mean(weights), "status:", decision$status, "\n")
  print(decision$oof_scores)
  cat("Top 1% SSE share:", diag$top_1pct_sse_share, "\n")
}
