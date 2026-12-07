library(deepReveal)

# ==============================================================================
# Results of the roxygen @examples (pure R, no keras/Python needed)
#
# Each test runs the code of one help-page example and checks the RESULT
# (values), not only that the code runs. Reference values come from the
# formula written out by hand in the test, not from package internals, and
# key numbers are also pinned as literals so that a change is noticed.
#
# The examples added with the fixes of the development version (plain-vector
# KL, smoothing 1e-6, a dropped NA row, class shares in classify_ssd() and
# compute_prediction_metrics()) are tested here as well; each of these tests
# fails on v0.2.0.
#
# Not tested here on purpose (known issues, see NEWS.md; fixes planned for
# v0.3.0):
#   - the shape of generate_ssd_reverse_j() output (it can bend upwards in the
#     large classes), so only N and BA are checked for that example;
#   - the per-class "KL" column of analyze_and_visualize_predictions(), which
#     does not measure the fit of a stem size distribution.
#
# Absolute differences are used throughout: in testthat edition 2,
# expect_equal(tolerance = ) is relative and can hide large errors.
# ==============================================================================

# Fails if any element of `object` differs from `expected` by more than `tol`.
expect_abs_close <- function(object, expected, tol) {
  object <- as.numeric(object)
  expected <- as.numeric(expected)
  expect_identical(length(object), length(expected))
  expect_lte(max(abs(object - expected)), tol)
}

# Hand reference for KL(P || Q) in nats with additive smoothing `s`.
kl_by_hand <- function(true_dist, pred_dist, s = 1e-9) {
  p <- (true_dist + s) / sum(true_dist + s)
  q <- (pred_dist + s) / sum(pred_dist + s)
  sum(p * log(p / q))
}

# Class midpoints (cm) written out, independent of SG_DBH_MIDPOINTS.
midpoints_by_hand <- c(9.75, 13.25, 17.5, 22.5, 27.5, 32.5, 37.5, 42.5, 47.5, 55)

# Basal area (m2/ha) from stems/ha per class.
ba_by_hand <- function(counts) sum(pi / 4 * (midpoints_by_hand / 100)^2 * counts)


# --- kl_divergence_metric() ---------------------------------------------------

test_that("kl_divergence_metric example: identical distributions give KL 0", {
  y <- matrix(c(10, 20, 30, 40), nrow = 1)
  expect_abs_close(kl_divergence_metric(y, y), 0, 1e-15)
})

test_that("kl_divergence_metric example: different distributions give the hand-computed KL", {
  true_y <- matrix(c(100,   0,  0,  0), nrow = 1)
  pred_y <- matrix(c(  0,   0,  0, 100), nrow = 1)
  kl <- kl_divergence_metric(true_y, pred_y)
  expect_abs_close(kl, kl_by_hand(true_y, pred_y), 1e-12)
  expect_abs_close(kl, 25.32843602, 1e-8)
})

test_that("kl_divergence_metric example: two plain vectors are one distribution each", {
  kl_vec <- kl_divergence_metric(c(100, 0, 0, 0), c(0, 0, 0, 100))
  # same as the one-row matrices above, not 0 (the v0.2.0 result)
  expect_abs_close(kl_vec, kl_by_hand(c(100, 0, 0, 0), c(0, 0, 0, 100)), 1e-12)
  expect_abs_close(kl_vec, 25.32843602, 1e-8)
})

test_that("kl_divergence_metric example: smoothing 1e-6 of the paper gives the hand-computed KL", {
  true_y <- matrix(c(100,   0,  0,  0), nrow = 1)
  pred_y <- matrix(c(  0,   0,  0, 100), nrow = 1)
  kl6 <- kl_divergence_metric(true_y, pred_y, smoothing_value = 1e-6)
  expect_abs_close(kl6, kl_by_hand(true_y, pred_y, s = 1e-6), 1e-12)
  expect_abs_close(kl6, 18.42068002, 1e-8)
})

test_that("kl_divergence_metric example: a row with a missing value is dropped, with a warning", {
  obs <- rbind(c(10, 20, 30, 40), c(5, NA, 5, 40))
  prd <- rbind(c(12, 18, 30, 40), c(6, 49,  5, 40))
  msgs <- character(0)
  kl <- withCallingHandlers(
    kl_divergence_metric(obs, prd),
    warning = function(w) {
      msgs <<- c(msgs, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  # mean over row 1 only
  expect_abs_close(kl, kl_by_hand(obs[1, ], prd[1, ]), 1e-15)
  expect_abs_close(kl, 0.00283994745, 1e-11)
  expect_length(msgs, 1)
  expect_true(grepl("1 of 2 rows dropped", msgs[1], fixed = TRUE))
})


# --- jsd_divergence() ---------------------------------------------------------

test_that("jsd_divergence example: value of the JSD formula, symmetric, within [0, ln 2]", {
  a <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  b <- c(380, 210, 110, 45, 22, 12,  4, 3, 1, 0)
  jsd <- jsd_divergence(a, b)

  p <- (a + 1e-9) / sum(a + 1e-9)
  q <- (b + 1e-9) / sum(b + 1e-9)
  m <- (p + q) / 2
  jsd_hand <- 0.5 * sum(p * log(p / m)) + 0.5 * sum(q * log(q / m))

  expect_abs_close(jsd, jsd_hand, 1e-15)
  expect_abs_close(jsd, 0.000662173771, 1e-12)
  expect_abs_close(jsd_divergence(b, a), jsd, 1e-15)
  expect_gte(jsd, 0)
  expect_lte(jsd, log(2))
})


# --- classify_ssd() -----------------------------------------------------------

test_that("classify_ssd example 1: monotone declining stand is Reverse-J", {
  res <- classify_ssd(c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0), stem_number = 788)
  expect_identical(res$category, "Reverse-J")
  expect_identical(as.integer(res$n_peaks), 1L)
  # strictly decreasing counts: Spearman rho with the class index is exactly -1
  expect_abs_close(res$spearman_rho, -1, 1e-12)
  expect_abs_close(res$class1_prop, 400 / 788, 1e-15)
  expect_abs_close(res$secondary_peak_ratio, 0, 0)
})

test_that("classify_ssd example 2: two-cohort stand is Bimodal with two equal peaks", {
  res <- classify_ssd(c(50, 30, 10, 5, 20, 60, 40, 15, 5, 2), stem_number = 237)
  expect_identical(res$category, "Bimodal")
  expect_identical(as.integer(res$n_peaks), 2L)
  # 3-point moving average (2-point at the ends) of the counts:
  # class 1 = (50 + 30) / 2 = 40, class 6 = (20 + 60 + 40) / 3 = 40,
  # so the secondary peak is as high as the primary one.
  expect_abs_close(res$secondary_peak_ratio, 1, 1e-12)
  expect_abs_close(res$class1_prop, 50 / 237, 1e-15)
  expect_true(is.na(res$spearman_rho))
})

test_that("classify_ssd example 3: shares summing a hair below 1 give the stem-count result", {
  counts <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  shares <- counts / 788
  res_sh <- classify_ssd(shares * (1 - 1e-7), stem_number = 788)
  res_ct <- classify_ssd(counts, stem_number = 788)
  expect_identical(res_sh$category, "Reverse-J")
  expect_identical(res_sh$category, res_ct$category)
  expect_identical(as.integer(res_sh$n_peaks), 1L)
  expect_abs_close(res_sh$spearman_rho, -1, 1e-12)
  expect_abs_close(res_sh$class1_prop, 400 / 788, 1e-14)
  # sparsity comes from stem_number only: 30 stems/ha < 50 is Irregular
  sparse <- classify_ssd(shares, stem_number = 30)
  expect_identical(sparse$category, "Irregular")
  expect_true(is.na(sparse$n_peaks))
})


# --- stand_qmd() and stand_basal_area() ---------------------------------------

test_that("stand_qmd example: dG from N and BA, and back to BA", {
  dg <- stand_qmd(N_target = 600, BA_target = 30)
  expect_abs_close(dg, sqrt(4 * 30 / (pi * 600)) * 100, 1e-12)
  expect_abs_close(dg, 25.23132522, 1e-8)
  expect_abs_close(pi / 4 * (dg / 100)^2 * 600, 30, 1e-12)
})

test_that("stand_basal_area example: sum of tree basal areas at the class midpoints", {
  counts <- c(200, 150, 100, 80, 50, 20, 10, 5, 2, 1)
  ba <- stand_basal_area(counts)
  expect_abs_close(ba, ba_by_hand(counts), 1e-12)
  expect_abs_close(ba, 16.18239285, 1e-8)
})


# --- DBH class constants ------------------------------------------------------

test_that("SG_DBH_* examples: the documented class grid and consistent midpoints", {
  expect_identical(SG_DBH_BREAKS, c(8, 11.5, 15, 20, 25, 30, 35, 40, 45, 50, Inf))
  expect_identical(SG_DBH_MIDPOINTS, midpoints_by_hand)
  expect_identical(SG_DBH_THETA, 8L)
  # closed classes: midpoint = centre of the class; open class (> 50 cm): 55 cm
  lower <- SG_DBH_BREAKS[1:9]
  upper <- SG_DBH_BREAKS[2:10]
  expect_abs_close(SG_DBH_MIDPOINTS[1:9], (lower + upper) / 2, 0)
  expect_identical(SG_DBH_MIDPOINTS[10], 55)
  expect_identical(SG_DBH_BREAKS[1], as.numeric(SG_DBH_THETA))
  # class widths as written on the help page: 2 x 3.5 cm, 7 x 5 cm, open class
  expect_identical(diff(SG_DBH_BREAKS[1:10]), c(3.5, 3.5, rep(5, 7)))
})


# --- SSD generators: N and BA of the examples ---------------------------------

test_that("generate_ssd_weibull example: exact N and BA, unimodal", {
  ssd <- generate_ssd_weibull(c_shape = 2.5, N_target = 600, BA_target = 28)
  expect_length(ssd, 10)
  expect_true(all(ssd >= 0))
  expect_abs_close(sum(ssd), 600, 1e-8)
  expect_abs_close(ba_by_hand(ssd), 28, 1e-8)
  expect_identical(classify_ssd(ssd, stem_number = 600)$category, "Unimodal")
})

test_that("generate_ssd_reverse_j example: exact N and BA (shape not tested, known issue)", {
  ssd <- generate_ssd_reverse_j(q = 1.5, N_target = 800, BA_target = 32)
  expect_length(ssd, 10)
  expect_true(all(ssd >= 0))
  expect_abs_close(sum(ssd), 800, 1e-8)
  expect_abs_close(ba_by_hand(ssd), 32, 1e-8)
})

test_that("generate_ssd_bimodal example: exact N and BA, bimodal", {
  ssd <- generate_ssd_bimodal(r1 = 0.50, r2 = 1.50, N_target = 800, BA_target = 35)
  expect_length(ssd, 10)
  expect_true(all(ssd >= 0))
  expect_abs_close(sum(ssd), 800, 1e-8)
  expect_abs_close(ba_by_hand(ssd), 35, 1e-8)
  expect_identical(classify_ssd(ssd, stem_number = 800)$category, "Bimodal")
})


# --- compute_prediction_metrics() ---------------------------------------------

test_that("compute_prediction_metrics example: KL, JSD, RMSE and R2 equal their formulas", {
  obs  <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  pred <- c(0.52, 0.25, 0.11, 0.05, 0.025, 0.015,
            0.01, 0.005, 0.003, 0.002)
  m <- compute_prediction_metrics(obs, pred)

  n_total  <- sum(obs)                       # default N_total = 788 stems/ha
  pred_abs <- pred * n_total
  p <- (obs / n_total + 1e-9) / sum(obs / n_total + 1e-9)
  q <- (pred + 1e-9) / sum(pred + 1e-9)
  mid <- (p + q) / 2

  expect_identical(names(m), c("kl", "jsd", "rmse", "r2"))
  expect_abs_close(m$kl,   sum(p * log(p / q)), 1e-15)
  expect_abs_close(m$jsd,  0.5 * sum(p * log(p / mid)) + 0.5 * sum(q * log(q / mid)), 1e-15)
  expect_abs_close(m$rmse, sqrt(mean((obs - pred_abs)^2)), 1e-12)
  expect_abs_close(m$r2,   1 - sum((obs - pred_abs)^2) / sum((obs - mean(obs))^2), 1e-15)
  # pinned values (stems/ha for RMSE)
  expect_abs_close(unlist(m), c(0.00736941956, 0.00207553504, 6.43307603, 0.99725813743), 1e-8)
})

test_that("compute_prediction_metrics example 2: observed shares give the formulas on the share scale", {
  obs  <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  pred <- c(0.52, 0.25, 0.11, 0.05, 0.025, 0.015,
            0.01, 0.005, 0.003, 0.002)
  sh <- obs / sum(obs) * (1 - 1e-7)          # sum a hair below 1
  m  <- compute_prediction_metrics(sh, pred)

  n_total  <- sum(sh)                         # default N_total, just below 1
  pred_abs <- pred * n_total
  p <- (sh / n_total + 1e-9) / sum(sh / n_total + 1e-9)
  q <- (pred + 1e-9) / sum(pred + 1e-9)

  expect_false(anyNA(unlist(m)))
  expect_abs_close(m$kl,   sum(p * log(p / q)), 1e-15)
  expect_abs_close(m$rmse, sqrt(mean((sh - pred_abs)^2)), 1e-15)
  expect_abs_close(m$r2,   1 - sum((sh - pred_abs)^2) / sum((sh - mean(sh))^2), 1e-14)
  # KL, JSD and R2 equal the stem-count example; RMSE is the count RMSE / 788
  m_ct <- compute_prediction_metrics(obs, pred)
  expect_abs_close(c(m$kl, m$jsd, m$r2), c(m_ct$kl, m_ct$jsd, m_ct$r2), 1e-12)
  expect_abs_close(m$rmse, m_ct$rmse / 788, 1e-9)
  expect_abs_close(unlist(m), c(0.00736941956, 0.00207553504, 0.00816380125, 0.99725813743), 1e-10)
})


# --- perturb_features() -------------------------------------------------------

test_that("perturb_features example: +10 % basal area, then min-max scaling", {
  stands <- data.frame(stem_number.ha_raw   = c(400, 800),
                       basal_area.m2.ha_raw = c(20, 35))
  scalers <- list(min = c(stem_number.ha_raw = 100,  basal_area.m2.ha_raw = 5),
                  max = c(stem_number.ha_raw = 2000, basal_area.m2.ha_raw = 60))
  X_perturbed <- perturb_features(
    features_raw  = stands,
    perturb_feats = "basal_area.m2.ha_raw",
    multipliers   = 1.10,
    scalers       = scalers,
    feature_order = c("stem_number.ha_raw", "basal_area.m2.ha_raw")
  )
  expect_true(is.matrix(X_perturbed))
  expect_identical(dim(X_perturbed), c(2L, 2L))
  expect_identical(colnames(X_perturbed), c("stem_number.ha_raw", "basal_area.m2.ha_raw"))
  # stem number unchanged, scaled: (N - 100) / (2000 - 100)
  expect_abs_close(X_perturbed[, 1], c(300, 700) / 1900, 1e-15)
  # basal area x 1.1 (22 and 38.5 m2/ha), scaled: (BA - 5) / (60 - 5)
  expect_abs_close(X_perturbed[, 2], c(17, 33.5) / 55, 1e-14)
})


# --- plot_feature_set_val_loss_heatmap() --------------------------------------

test_that("plot_feature_set_val_loss_heatmap example: tiles, set order and feature order", {
  all_results_list <- list(
    Top2 = list(input_features_used = c("stem_number.ha_raw", "basal_area.m2.ha_raw"),
                min_val_loss = 0.12),
    Top3 = list(input_features_used = c("stem_number.ha_raw", "basal_area.m2.ha_raw",
                                        "hmax.m"),
                min_val_loss = 0.10)
  )
  results_path <- tempfile(fileext = ".RData")
  on.exit(unlink(results_path), add = TRUE)
  save(all_results_list, file = results_path)

  importance <- data.frame(
    Feature = c("stem_number.ha_raw", "basal_area.m2.ha_raw", "hmax.m"),
    Importance = c(0.30, 0.20, 0.05)
  )
  heatmap_output <- suppressMessages(plot_feature_set_val_loss_heatmap(
    sensitivity_results_rdata_path = results_path,
    importance_results = importance
  ))
  pd <- heatmap_output$plot_data

  # one tile per feature in each set: 2 + 3
  expect_identical(nrow(pd), 5L)
  # columns ordered from the lowest to the highest validation loss
  expect_identical(levels(pd$Feature_Set), c("Top3", "Top2"))
  # rows ordered by importance (most important at the top = last level)
  expect_identical(levels(pd$Input_Feature),
                   c("hmax.m", "basal_area.m2.ha_raw", "stem_number.ha_raw"))
  expect_abs_close(pd$Min_Val_Loss[pd$Feature_Set == "Top2"], c(0.12, 0.12), 0)
  expect_abs_close(pd$Min_Val_Loss[pd$Feature_Set == "Top3"], c(0.10, 0.10, 0.10), 0)
  expect_s3_class(heatmap_output$plot, "ggplot")
})


# --- analyze_and_visualize_predictions() and the batch wrapper ----------------

# Per-stand R2, RMSE, MSE, MAE over the 10 classes, by hand (one loop per stand).
stand_stats_by_hand <- function(df, target_features, id_col = "inventory_id") {
  ids <- sort(unique(df[[id_col]]))
  t(vapply(ids, function(id) {
    rows <- df[df[[id_col]] == id, , drop = FALSE]
    obs  <- unlist(rows[, target_features], use.names = FALSE)
    prd  <- unlist(rows[, paste0(target_features, "_pred")], use.names = FALSE)
    err  <- obs - prd
    c(R2 = 1 - sum(err^2) / sum((obs - mean(obs))^2),
      RMSE = sqrt(mean(err^2)), MSE = mean(err^2), MAE = mean(abs(err)))
  }, numeric(4)))
}

test_that("analyze_and_visualize_predictions example: per-stand and per-class statistics", {
  data("deepReveal_example_data", package = "deepReveal", envir = environment())
  preds <- deepReveal_example_data$top_model_predictions
  target_features <- deepReveal_example_data$target_features

  viz_output <- analyze_and_visualize_predictions(
    test_data_with_predictions = preds,
    target_features = target_features,
    selected_stands = preds$inventory_id[1:4],
    stand_id_col = "inventory_id"
  )

  # per stand: one row per test stand, values of the formulas
  ss <- viz_output$stand_stats
  ref <- stand_stats_by_hand(preds, target_features)
  expect_identical(nrow(ss), 70L)
  expect_identical(as.character(ss$inventory_id), rownames(ref))
  expect_abs_close(ss$R2,   ref[, "R2"],   1e-12)
  expect_abs_close(ss$RMSE, ref[, "RMSE"], 1e-15)
  expect_abs_close(ss$MSE,  ref[, "MSE"],  1e-15)
  expect_abs_close(ss$MAE,  ref[, "MAE"],  1e-15)

  # per class: R2, RMSE, MSE, MAE across the 70 stands (the KL column is a
  # known issue and is not tested)
  cs <- viz_output$class_stats
  expect_identical(cs$Target_Feature, target_features)
  for (k in seq_along(target_features)) {
    obs <- preds[[target_features[k]]]
    prd <- preds[[paste0(target_features[k], "_pred")]]
    err <- obs - prd
    expect_abs_close(cs$R2[k],   1 - sum(err^2) / sum((obs - mean(obs))^2), 1e-12)
    expect_abs_close(cs$RMSE[k], sqrt(mean(err^2)), 1e-15)
    expect_abs_close(cs$MAE[k],  mean(abs(err)), 1e-15)
  }

  # the selected stands are the ones shown in the histogram panels
  expect_setequal(unique(as.character(viz_output$plots$histogram$data$inventory_id)),
                  preds$inventory_id[1:4])
})

test_that("generate_feature_set_prediction_plots example: returned and saved statistics", {
  data("deepReveal_example_data", package = "deepReveal", envir = environment())
  ex <- deepReveal_example_data
  tf <- ex$target_features
  all_results_list <- list(
    full = list(
      feature_set_name = "full",
      inventory_ids = ex$test_data$inventory_id,
      true_values = as.data.frame(ex$test_data[, tf]),
      predicted_values = ex$top_model_predictions[, paste0(tf, "_pred")],
      input_features_used = ex$input_features,
      min_val_loss = NA_real_
    )
  )
  out_dir <- tempfile("fs_example_")
  on.exit(unlink(out_dir, recursive = TRUE), add = TRUE)
  dir.create(out_dir)
  results_path <- file.path(out_dir, "fs_results_example.RData")
  save(all_results_list, file = results_path)

  all_stats <- suppressMessages(generate_feature_set_prediction_plots(
    sensitivity_results_rdata_path = results_path,
    analyze_and_visualize_predictions_func = analyze_and_visualize_predictions,
    plot_save_path_base = file.path(out_dir, "fs_plots"),
    num_stands_for_histograms = 4,
    stand_sampling_seed = 456
  ))

  # same numbers as computed directly from observed and predicted values
  joined <- cbind(inventory_id = ex$test_data$inventory_id,
                  as.data.frame(ex$test_data[, tf]),
                  ex$top_model_predictions[, paste0(tf, "_pred")])
  ref <- stand_stats_by_hand(joined, tf)
  ss <- all_stats$full$stand_stats
  expect_identical(names(all_stats), "full")
  expect_identical(as.character(ss$inventory_id), rownames(ref))
  expect_abs_close(ss$R2,   ref[, "R2"],   1e-12)
  expect_abs_close(ss$RMSE, ref[, "RMSE"], 1e-15)

  # the per-stand CSV written to the set's subdirectory holds the same values
  csv <- utils::read.csv(file.path(out_dir, "fs_plots", "full", "stats_full_per_stand.csv"))
  expect_identical(nrow(csv), 70L)
  expect_abs_close(csv$R2,   ss$R2,   1e-12)
  expect_abs_close(csv$RMSE, ss$RMSE, 1e-12)
  expect_true(file.exists(file.path(out_dir, "fs_plots", "full",
                                    "preds_vs_true_full_scatter.pdf")))
})
