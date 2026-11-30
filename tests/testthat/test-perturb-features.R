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

test_that("perturb_features multiplies the listed feature and min-max scales all scaled features", {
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

test_that("perturb_features with multiplier 1 equals plain scaling; unscaled features pass through", {
  X <- perturb_features(stands, perturb_feats = "stem_number.ha_raw",
                        multipliers = 1, scalers = scalers,
                        feature_order = c("slope_deg", "stem_number.ha_raw"))
  expect_identical(colnames(X), c("slope_deg", "stem_number.ha_raw"))
  expect_identical(unname(X[, "slope_deg"]), c(10, 30))   # no scaler: unchanged
  expect_equal(unname(X[, "stem_number.ha_raw"]), (c(400, 800) - 100) / 1900,
               tolerance = 1e-12)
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
