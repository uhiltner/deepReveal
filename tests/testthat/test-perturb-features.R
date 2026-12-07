library(deepReveal)

# ==============================================================================
# Tests for: perturb_features() (pure R, no keras/Python needed)
# Pins the documented contract: multiply the listed raw features, min-max scale
# every feature that has scalers, pass the others through, no clamping, columns
# in feature_order.
# ==============================================================================

stands  <- data.frame(stem_number.ha_raw   = c(400, 800),
                      basal_area.m2.ha_raw = c(20, 35),
                      slope_deg            = c(10, 30))
scalers <- list(min = c(stem_number.ha_raw = 100,  basal_area.m2.ha_raw = 5),
                max = c(stem_number.ha_raw = 2000, basal_area.m2.ha_raw = 60))

test_that("perturb_features: a multipliers vector applies one fixed factor per feature to all stands, then min-max scales", {
  X <- perturb_features(stands, perturb_feats = "basal_area.m2.ha_raw",
                        multipliers = 1.10, scalers = scalers,
                        feature_order = c("stem_number.ha_raw", "basal_area.m2.ha_raw"))
  expect_true(is.matrix(X))
  expect_identical(dim(X), c(2L, 2L))
  expect_identical(colnames(X), c("stem_number.ha_raw", "basal_area.m2.ha_raw"))
  # not perturbed: plain min-max scaling
  expect_equal(unname(X[, "stem_number.ha_raw"]), (c(400, 800) - 100) / 1900,
               tolerance = 1e-12)
  # perturbed by +10 % before scaling
  expect_equal(unname(X[, "basal_area.m2.ha_raw"]), (c(20, 35) * 1.10 - 5) / 55,
               tolerance = 1e-12)
})

test_that("perturb_features with multiplier 1 equals plain scaling; unscaled features pass through with a warning", {
  expect_warning(
    X <- perturb_features(stands, perturb_feats = "stem_number.ha_raw",
                          multipliers = 1, scalers = scalers,
                          feature_order = c("slope_deg", "stem_number.ha_raw")),
    "no scaler for slope_deg"
  )
  expect_identical(colnames(X), c("slope_deg", "stem_number.ha_raw"))
  expect_identical(unname(X[, "slope_deg"]), c(10, 30))   # no scaler: unchanged
  expect_equal(unname(X[, "stem_number.ha_raw"]), (c(400, 800) - 100) / 1900,
               tolerance = 1e-12)
  # min = 0, max = 1 passes a feature unchanged on purpose, without a warning
  sc01 <- list(min = c(scalers$min, slope_deg = 0), max = c(scalers$max, slope_deg = 1))
  X01 <- perturb_features(stands, perturb_feats = "stem_number.ha_raw",
                          multipliers = 1, scalers = sc01,
                          feature_order = c("slope_deg", "stem_number.ha_raw"))
  expect_identical(unname(X01[, "slope_deg"]), c(10, 30))
})

test_that("perturb_features stops on short multipliers and on unknown features (O-4)", {
  # v0.2.0: a multiplier vector shorter than perturb_feats gave an NA column
  expect_error(perturb_features(stands,
                                perturb_feats = c("stem_number.ha_raw", "basal_area.m2.ha_raw"),
                                multipliers = 1.1, scalers = scalers,
                                feature_order = c("stem_number.ha_raw", "basal_area.m2.ha_raw")),
               "`multipliers` has 1 values for 2 features")
  expect_error(perturb_features(stands, perturb_feats = "height_m", multipliers = 1.1,
                                scalers = scalers, feature_order = "stem_number.ha_raw"),
               "not a column of `features_raw`: height_m")
  expect_error(perturb_features(stands, perturb_feats = "stem_number.ha_raw", multipliers = 1.1,
                                scalers = scalers, feature_order = c("stem_number.ha_raw", "hmax")),
               "not a column of `features_raw`: hmax")
})

# ------------------------------------------------------------------------------
# J-16 (initforclim fix C4): random factors per stand, old design reachable
# ------------------------------------------------------------------------------

both <- c("stem_number.ha_raw", "basal_area.m2.ha_raw")
scale_by_hand <- function(raw, m) {
  cbind(stem_number.ha_raw   = (raw$stem_number.ha_raw   * m[, 1] - 100) / 1900,
        basal_area.m2.ha_raw = (raw$basal_area.m2.ha_raw * m[, 2] - 5) / 55)
}

test_that("perturb_features(noise_level) draws one factor per stand and feature by default", {
  set.seed(42)
  X <- perturb_features(stands, perturb_feats = both, scalers = scalers,
                        feature_order = both, noise_level = 0.1)
  m <- attr(X, "multipliers")
  expect_identical(dim(m), c(2L, 2L))
  expect_identical(colnames(m), both)
  expect_true(all(m >= 0.9 & m <= 1.1))
  # each stand has its own factor (v0.2.0 had one factor for all stands)
  expect_false(isTRUE(all.equal(m[1, ], m[2, ])))
  # the factors are R's uniform draws, column by column
  set.seed(42)
  m_hand <- matrix(runif(4, min = 0.9, max = 1.1), nrow = 2)
  expect_lt(max(abs(unname(m) - m_hand)), 1e-15)
  # and they are applied before the min-max scaling
  expect_lt(max(abs(unname(X) - unname(scale_by_hand(stands, m_hand)))), 1e-14)
  # same seed, same result
  set.seed(42)
  expect_identical(perturb_features(stands, both, scalers = scalers,
                                    feature_order = both, noise_level = 0.1), X)
})

test_that("perturb_features(noise_level, factor_per = 'data_set') keeps the old one-factor design", {
  set.seed(7)
  X <- perturb_features(stands, perturb_feats = both, scalers = scalers,
                        feature_order = both, noise_level = c(0.1, 0.2),
                        factor_per = "data_set")
  m <- attr(X, "multipliers")
  # one factor per feature, the same in every stand
  expect_identical(m[1, ], m[2, ])
  set.seed(7)
  f_hand <- runif(2, min = c(0.9, 0.8), max = c(1.1, 1.2))
  expect_lt(max(abs(unname(m[1, ]) - f_hand)), 1e-15)
  # = passing the same factors as a multipliers vector
  expect_identical(unname(X[, ]), unname(perturb_features(stands, both, unname(m[1, ]),
                                                          scalers, both)[, ]))
})

test_that("perturb_features: per-stand factors spread across stands, data-set factors do not", {
  many <- data.frame(stem_number.ha_raw = rep(500, 4000), basal_area.m2.ha_raw = rep(30, 4000))
  set.seed(3)
  m_st <- attr(perturb_features(many, both, scalers = scalers, feature_order = both,
                                noise_level = 0.1), "multipliers")
  set.seed(3)
  m_ds <- attr(perturb_features(many, both, scalers = scalers, feature_order = both,
                                noise_level = 0.1, factor_per = "data_set"), "multipliers")
  # uniform(0.9, 1.1): standard deviation 0.2 / sqrt(12) = 0.0577
  expect_lt(abs(sd(m_st[, 1]) - 0.2 / sqrt(12)), 0.003)
  expect_lt(abs(mean(m_st[, 2]) - 1), 0.005)
  expect_identical(sd(m_ds[, 1]), 0)
})

test_that("perturb_features: a multipliers matrix gives one user factor per stand and feature", {
  m <- cbind(c(1.05, 0.95), c(0.90, 1.20))
  X <- perturb_features(stands, both, multipliers = m, scalers = scalers, feature_order = both)
  expect_lt(max(abs(unname(X) - unname(scale_by_hand(stands, m)))), 1e-14)
  expect_null(attr(X, "multipliers"))   # attribute only for drawn factors
  # noise_level 0 gives plain scaling
  X0 <- perturb_features(stands, both, scalers = scalers, feature_order = both, noise_level = 0)
  expect_identical(unname(attr(X0, "multipliers")), matrix(1, 2, 2))
  expect_lt(max(abs(unname(X0[, ]) - unname(scale_by_hand(stands, matrix(1, 2, 2))))), 1e-15)
})

test_that("perturb_features stops on inconsistent factor arguments", {
  expect_error(perturb_features(stands, both, multipliers = c(1, 1), scalers = scalers,
                                feature_order = both, noise_level = 0.1),
               "either `multipliers` or `noise_level`")
  expect_error(perturb_features(stands, both, scalers = scalers, feature_order = both),
               "either `multipliers` or `noise_level`")
  expect_error(perturb_features(stands, both, scalers = scalers, feature_order = both,
                                noise_level = 1), "each >= 0 and < 1")
  expect_error(perturb_features(stands, both, scalers = scalers, feature_order = both,
                                noise_level = c(0.1, 0.1, 0.1)), "one value or 2 values")
  expect_error(perturb_features(stands, both, multipliers = matrix(1, 3, 2),
                                scalers = scalers, feature_order = both),
               "matrix is 3 x 2")
  expect_error(perturb_features(stands, both, multipliers = c(1, NA),
                                scalers = scalers, feature_order = both),
               "must be finite numbers")
  expect_error(perturb_features(stands, both, scalers = scalers, feature_order = both,
                                noise_level = 0.1, factor_per = "plot"),
               "should be one of")
})

test_that("perturb_features keeps the column name for a single feature (m2)", {
  X <- perturb_features(stands, perturb_feats = "basal_area.m2.ha_raw",
                        multipliers = 1.1, scalers = scalers,
                        feature_order = "basal_area.m2.ha_raw")
  expect_identical(dim(X), c(2L, 1L))
  expect_identical(colnames(X), "basal_area.m2.ha_raw")
})

test_that("perturb_features applies several multipliers in order and does not clamp", {
  X <- perturb_features(stands,
                        perturb_feats = c("stem_number.ha_raw", "basal_area.m2.ha_raw"),
                        multipliers   = c(3, 0.5), scalers = scalers,
                        feature_order = c("stem_number.ha_raw", "basal_area.m2.ha_raw"))
  expect_equal(unname(X[, "stem_number.ha_raw"]), (c(400, 800) * 3 - 100) / 1900,
               tolerance = 1e-12)
  expect_equal(unname(X[, "basal_area.m2.ha_raw"]), (c(20, 35) * 0.5 - 5) / 55,
               tolerance = 1e-12)
  # 800 * 3 = 2400 lies above the training maximum (2000): scaled value > 1 kept
  expect_gt(X[2, "stem_number.ha_raw"], 1)
  # the input data frame is not modified
  expect_identical(stands$stem_number.ha_raw, c(400, 800))
})
