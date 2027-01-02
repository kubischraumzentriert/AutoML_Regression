# Optional decision support. Inputs must be aligned on identical rows.
regression_loss <- function(truth, prediction, metric = "rmse") {
  stopifnot(metric %in% c("rmse", "mae"), length(truth) > 0L,
            length(truth) == length(prediction), all(is.finite(truth)),
            all(is.finite(prediction)))
  error <- truth - prediction
  if (metric == "rmse") sqrt(mean(error^2)) else mean(abs(error))
}

validate_disjoint_ids <- function(development_ids, holdout_ids, n_dev, n_hold) {
  valid <- function(ids, n) length(ids) == n && n > 0L && !anyNA(ids) &&
    all(nzchar(as.character(ids))) && !anyDuplicated(ids)
  stopifnot(valid(development_ids, n_dev), valid(holdout_ids, n_hold),
            length(intersect(as.character(development_ids), as.character(holdout_ids))) == 0L)
  invisible(TRUE)
}

# Choose on development OOF only. The holdout may veto, never re-rank.
select_regression_candidate <- function(truth, predictions, fold, baseline,
                                        holdout = NULL, metric = "rmse", min_gain = 0,
                                        development_ids = NULL) {
  stopifnot(is.list(predictions), length(predictions) > 0L,
            !is.null(names(predictions)), !anyDuplicated(names(predictions)),
            baseline %in% names(predictions), length(fold) == length(truth),
            !anyNA(fold), length(unique(fold)) >= 2L,
            length(min_gain) == 1L, is.finite(min_gain), min_gain >= 0)
  scores <- vapply(predictions, function(p) regression_loss(truth, p, metric), numeric(1))
  groups <- split(seq_along(truth), fold)
  fold_scores <- lapply(predictions, function(p) vapply(groups, function(i)
    regression_loss(truth[i], p[i], metric), numeric(1)))
  others <- setdiff(names(predictions), baseline)
  winner <- if (length(others)) others[which.min(scores[others])] else baseline
  gains <- fold_scores[[baseline]] - fold_scores[[winner]]
  oof_gain <- scores[[baseline]] - scores[[winner]]
  eligible <- winner != baseline && oof_gain > min_gain && mean(gains) > min_gain
  holdout_gain <- NA_real_
  if (!is.null(holdout)) {
    stopifnot(all(c("truth", "predictions", "row_id") %in% names(holdout)),
              all(c(baseline, winner) %in% names(holdout$predictions)))
    validate_disjoint_ids(development_ids, holdout$row_id, length(truth), length(holdout$truth))
    holdout_gain <- regression_loss(holdout$truth, holdout$predictions[[baseline]], metric) -
      regression_loss(holdout$truth, holdout$predictions[[winner]], metric)
  }
  selected <- if (eligible && !is.na(holdout_gain) && holdout_gain > min_gain) winner else baseline
  list(selected = selected, oof_candidate = winner, metric = metric, oof_scores = scores,
       fold_gains = gains, oof_gain = oof_gain, holdout_gain = holdout_gain,
       status = if (selected != baseline) "confirmed" else if (eligible && is.null(holdout))
         "needs_holdout" else "keep_baseline")
}

# Diagnostics are descriptive; target bands are not available at inference.
residual_diagnostics <- function(truth, prediction, segment = NULL, min_n = 20L) {
  stopifnot(length(min_n) == 1L, min_n >= 1L)
  regression_loss(truth, prediction)
  error <- prediction - truth
  summarize <- function(i) data.frame(n = length(i), bias = mean(error[i]),
    mae = mean(abs(error[i])), rmse = sqrt(mean(error[i]^2)))
  bands <- unique(as.numeric(stats::quantile(truth, seq(0, 1, .2), names = FALSE)))
  band <- if (length(bands) > 1L) cut(truth, bands, include.lowest = TRUE) else rep("all", length(truth))
  by_band <- lapply(split(seq_along(truth), band, drop = TRUE), summarize)
  by_segment <- NULL
  if (!is.null(segment)) {
    stopifnot(length(segment) == length(truth))
    groups <- split(seq_along(truth), ifelse(is.na(segment), "(missing)", as.character(segment)))
    by_segment <- lapply(groups[lengths(groups) >= min_n], summarize)
  }
  sse <- sum(error^2)
  n <- max(1L, ceiling(length(error) * .01))
  list(overall = summarize(seq_along(truth)), target_bands = by_band, segments = by_segment,
       top_1pct_sse_share = if (sse > 0) sum(sort(error^2, decreasing = TRUE)[seq_len(n)]) / sse else 0)
}

# Gate only the next experiment, not final model selection. No holdout labels.
should_train_candidate <- function(baseline_loss, best_oof_loss = NULL,
                                   remaining_seconds, estimated_seconds, min_gain = 0) {
  stopifnot(length(baseline_loss) == 1L, is.finite(baseline_loss), baseline_loss >= 0,
            length(remaining_seconds) == 1L, is.finite(remaining_seconds), remaining_seconds >= 0,
            length(estimated_seconds) == 1L, is.finite(estimated_seconds), estimated_seconds >= 0,
            length(min_gain) == 1L, is.finite(min_gain), min_gain >= 0)
  if (!is.null(best_oof_loss)) stopifnot(length(best_oof_loss) == 1L,
    is.finite(best_oof_loss), best_oof_loss >= 0)
  if (estimated_seconds > remaining_seconds) return(FALSE)
  is.null(best_oof_loss) || baseline_loss - best_oof_loss > min_gain
}
