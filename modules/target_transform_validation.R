# Optional helpers for positive regression targets. Fit smearing on calibration
# predictions from a model that did not train on the calibration rows.
fit_log_smearing <- function(truth, log_prediction) {
  stopifnot(is.numeric(truth), is.numeric(log_prediction), length(truth) > 0L,
            length(truth) == length(log_prediction), all(is.finite(truth)),
            all(truth > 0), all(is.finite(log_prediction)))
  factor <- mean(exp(log(truth) - log_prediction))
  stopifnot(is.finite(factor), factor > 0)
  factor
}

predict_log_target <- function(log_prediction, smearing = 1) {
  stopifnot(is.numeric(log_prediction), all(is.finite(log_prediction)),
            length(smearing) == 1L, is.finite(smearing), smearing > 0)
  prediction <- exp(log_prediction) * smearing
  stopifnot(all(is.finite(prediction)))
  prediction
}

# Inputs must be aligned out-of-fold predictions. Never pass final holdout
# labels to weight selection. Ties favor the smaller candidate contribution.
fit_oof_blend_weight <- function(truth, baseline, candidate, metric = "rmse",
                                 weights = seq(0, 1, by = 0.025)) {
  stopifnot(metric %in% c("rmse", "mae"), length(truth) > 0L,
            length(baseline) == length(truth), length(candidate) == length(truth),
            all(is.finite(c(truth, baseline, candidate))), length(weights) > 0L,
            all(is.finite(weights)), all(weights >= 0 & weights <= 1))
  weights <- sort(unique(weights))
  scores <- vapply(weights, function(w) {
    error <- truth - ((1 - w) * baseline + w * candidate)
    if (metric == "rmse") sqrt(mean(error^2)) else mean(abs(error))
  }, numeric(1))
  stopifnot(all(is.finite(scores)))
  list(weight = weights[which.min(scores)], metric = metric,
       grid = data.frame(weight = weights, score = scores))
}

predict_oof_blend <- function(baseline, candidate, weight) {
  stopifnot(length(baseline) == length(candidate), all(is.finite(c(baseline, candidate))),
            length(weight) == 1L, is.finite(weight), weight >= 0, weight <= 1)
  (1 - weight) * baseline + weight * candidate
}

# Predictions must be aligned on the same held-out rows. This gate is a
# decision aid, not a significance test or a substitute for an outer holdout.
compare_regression_candidates <- function(truth, baseline, candidate, fold,
                                         holdout = NULL, metric = "rmse", min_gain = 0,
                                         development_ids = NULL) {
  stopifnot(metric %in% c("rmse", "mae"), length(min_gain) == 1L,
            is.finite(min_gain), min_gain >= 0, length(truth) > 0L,
            length(baseline) == length(truth), length(candidate) == length(truth),
            length(fold) == length(truth), !anyNA(fold),
            all(is.finite(c(truth, baseline, candidate))))
  score <- function(y, p) if (metric == "rmse") sqrt(mean((y - p)^2)) else mean(abs(y - p))
  folds <- lapply(split(seq_along(truth), fold), function(i) {
    c(baseline = score(truth[i], baseline[i]), candidate = score(truth[i], candidate[i]))
  })
  folds <- do.call(rbind, folds)
  gains <- folds[, "baseline"] - folds[, "candidate"]
  confirmed <- FALSE
  holdout_gain <- NA_real_
  oof_gain <- score(truth, baseline) - score(truth, candidate)
  if (!is.null(holdout)) {
    stopifnot(all(c("truth", "baseline", "candidate", "row_id") %in% names(holdout)),
              length(holdout$truth) > 0L, length(holdout$baseline) == length(holdout$truth),
              length(holdout$candidate) == length(holdout$truth),
              all(is.finite(c(holdout$truth, holdout$baseline, holdout$candidate))))
    ids_valid <- function(ids, n) length(ids) == n && n > 0L && !anyNA(ids) &&
      all(nzchar(as.character(ids))) && !anyDuplicated(ids)
    stopifnot(ids_valid(development_ids, length(truth)),
              ids_valid(holdout$row_id, length(holdout$truth)),
              length(intersect(as.character(development_ids), as.character(holdout$row_id))) == 0L)
    holdout_gain <- score(holdout$truth, holdout$baseline) - score(holdout$truth, holdout$candidate)
    confirmed <- length(gains) >= 2L && oof_gain > min_gain &&
      mean(gains) > min_gain && holdout_gain > min_gain
  }
  list(metric = metric, folds = folds, fold_gains = gains, oof_gain = oof_gain, holdout_gain = holdout_gain,
       recommend = confirmed)
}

regression_error_summary <- function(truth, prediction, breaks, top_fraction = 0.01) {
  stopifnot(length(truth) > 0L, length(truth) == length(prediction),
            all(is.finite(c(truth, prediction))), length(breaks) >= 2L,
            all(diff(breaks) > 0), length(top_fraction) == 1L,
            is.finite(top_fraction), top_fraction > 0, top_fraction <= 1)
  band <- cut(truth, breaks, include.lowest = TRUE)
  stopifnot(!anyNA(band))
  error <- prediction - truth
  sse <- sum(error^2)
  groups <- lapply(split(seq_along(truth), band, drop = TRUE), function(i) {
    c(n = length(i), rmse = sqrt(mean(error[i]^2)), mae = mean(abs(error[i])),
      sse_share = if (sse > 0) sum(error[i]^2) / sse else 0)
  })
  top_n <- max(1L, ceiling(length(error) * top_fraction))
  list(bands = do.call(rbind, groups), top_n = top_n,
       top_sse_share = if (sse > 0) sum(sort(error^2, decreasing = TRUE)[seq_len(top_n)]) / sse else 0)
}
