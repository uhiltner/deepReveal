library(deepReveal)

# ==============================================================================
# Tests for: SSD constants
# ==============================================================================

test_that("SG_DBH_BREAKS has 11 elements ending in Inf", {
  expect_length(SG_DBH_BREAKS, 11)
  expect_equal(SG_DBH_BREAKS[1], 8)
  expect_true(is.infinite(SG_DBH_BREAKS[11]))
})

test_that("SG_DBH_MIDPOINTS has 10 elements in ascending order", {
  expect_length(SG_DBH_MIDPOINTS, 10)
  expect_true(all(diff(SG_DBH_MIDPOINTS) > 0))
})

test_that("SG_DBH_THETA equals 8", {
  expect_equal(SG_DBH_THETA, 8L)
})

# ==============================================================================
# Tests for: stand_qmd() and stand_basal_area()
# ==============================================================================

test_that("stand_qmd returns correct QMD from N and BA", {
  dG <- stand_qmd(N_target = 400, BA_target = 28)
  expect_true(is.numeric(dG))
  expect_gt(dG, 0)
  # QMD = sqrt(4 * BA / (pi * N)) * 100; round-trip check
  expected <- sqrt(4 * 28 / (pi * 400)) * 100
  expect_equal(dG, expected, tolerance = 1e-6)
})

test_that("stand_basal_area computes correct BA from absolute SSD", {
  # 10 stems/ha in the first class (midpoint 9.75 cm) and 2 in the open class
  # (55 cm): BA = sum(n * pi / 4 * (d / 100)^2)
  counts <- c(10, 0, 0, 0, 0, 0, 0, 0, 0, 2)
  expected <- 10 * pi / 4 * 0.0975^2 + 2 * pi / 4 * 0.55^2
  expect_lt(abs(stand_basal_area(counts) - expected), 1e-12)
  # same formula with user-supplied midpoints
  expect_lt(abs(stand_basal_area(c(1, 1), midpoints_cm = c(10, 20)) -
                  pi / 4 * (0.1^2 + 0.2^2)), 1e-12)
})

# ==============================================================================
# Tests for: jsd_divergence()
# ==============================================================================

test_that("jsd_divergence returns 0 for identical distributions", {
  p <- c(0.1, 0.3, 0.4, 0.2)
  expect_equal(jsd_divergence(p, p), 0, tolerance = 1e-9)
})

test_that("jsd_divergence is symmetric", {
  p <- c(0.1, 0.3, 0.4, 0.2)
  q <- c(0.4, 0.2, 0.1, 0.3)
  expect_equal(jsd_divergence(p, q), jsd_divergence(q, p), tolerance = 1e-12)
})

test_that("jsd_divergence is bounded in [0, log(2)]", {
  p <- c(1, 0, 0, 0)
  q <- c(0, 0, 0, 1)
  jsd <- jsd_divergence(p, q)
  expect_gte(jsd, 0)
  expect_lte(jsd, log(2) + 1e-9)
})

test_that("jsd_divergence returns positive value for different distributions", {
  p <- c(0.5, 0.3, 0.2)
  q <- c(0.1, 0.1, 0.8)
  expect_gt(jsd_divergence(p, q), 0)
})

# ==============================================================================
# Tests for: SSD generators — N and BA conservation
# ==============================================================================

# testthat tolerances are RELATIVE: expect_equal(x, 400, tolerance = 2) accepts
# anything within 200 % (review finding C4). The generators conserve N and BA
# exactly for feasible targets, so the checks below use absolute errors.

test_that("generate_ssd_weibull conserves N and BA exactly (absolute error < 1e-8)", {
  ssd <- generate_ssd_weibull(c_shape = 2.5, N_target = 400, BA_target = 28)
  expect_length(ssd, 10)
  expect_lt(abs(sum(ssd) - 400), 1e-8)
  expect_lt(abs(stand_basal_area(ssd) - 28), 1e-8)
})

test_that("generate_ssd_reverse_j conserves N and BA exactly (absolute error < 1e-8)", {
  ssd <- generate_ssd_reverse_j(q = 1.3, N_target = 300, BA_target = 20)
  expect_length(ssd, 10)
  expect_lt(abs(sum(ssd) - 300), 1e-8)
  expect_lt(abs(stand_basal_area(ssd) - 20), 1e-8)
})

test_that("generate_ssd_bimodal conserves N and BA exactly (absolute error < 1e-8)", {
  ssd <- generate_ssd_bimodal(r1 = 0.5, r2 = 1.5, N_target = 400, BA_target = 28)
  expect_length(ssd, 10)
  expect_lt(abs(sum(ssd) - 400), 1e-8)
  expect_lt(abs(stand_basal_area(ssd) - 28), 1e-8)
})

test_that("generators stop when dbh_rep and breaks_cm describe different classes (O-3)", {
  # v0.2.0: 12 class diameters with the 10 default classes returned 10 values
  expect_error(generate_ssd_weibull(2.5, 400, 28, dbh_rep = c(SG_DBH_MIDPOINTS, 60, 70)),
               "`breaks_cm` must have one value more than `dbh_rep`")
  expect_error(generate_ssd_bimodal(N_target = 800, BA_target = 35,
                                    dbh_rep = c(SG_DBH_MIDPOINTS, 60)),
               "`breaks_cm` must have one value more than `dbh_rep`")
  # v0.2.0: a class diameter of 16 cm for the 11.5-15 cm class gave an SSD
  expect_error(generate_ssd_weibull(2.5, 400, 28, dbh_rep = replace(SG_DBH_MIDPOINTS, 2, 16)),
               "`dbh_rep\\[2\\]` = 16 cm lies outside its class 11.5-15 cm")
  expect_error(generate_ssd_reverse_j(1.3, 400, 20, dbh_rep = rev(SG_DBH_MIDPOINTS)),
               "increasing")
  expect_error(generate_ssd_weibull(2.5, 400, 28, breaks_cm = rev(SG_DBH_BREAKS)),
               "increasing")
  # a consistent user grid (e.g. 12 cm threshold, 4 classes) works
  ssd <- generate_ssd_weibull(2.5, 300, 25, dbh_rep = c(14, 22.5, 32.5, 45),
                              breaks_cm = c(12, 17, 27.5, 37.5, Inf))
  expect_length(ssd, 4)
  expect_lt(abs(sum(ssd) - 300), 1e-8)
})

test_that("generate_ssd_weibull: theta_cm sets where the distribution starts (O-3)", {
  # default theta_cm = SG_DBH_THETA = 8 cm gives the same SSD as before
  expect_identical(generate_ssd_weibull(2.5, 400, 28),
                   generate_ssd_weibull(2.5, 400, 28, theta_cm = 8))
  # a 12 cm inventory threshold: the Weibull seed starts at 12 cm, so the
  # 12-17 cm class holds less of the seed than with theta 8 cm
  grid <- list(dbh_rep = c(14.5, 22.25, 32.5, 45), breaks_cm = c(12, 17, 27.5, 37.5, Inf))
  p8  <- deepReveal:::weibull_class_probs_(deepReveal:::siipilehto_scale_(stand_qmd(300, 25), 2.5),
                                           2.5, theta = 8,  breaks_cm = grid$breaks_cm)
  p12 <- deepReveal:::weibull_class_probs_(deepReveal:::siipilehto_scale_(stand_qmd(300, 25), 2.5),
                                           2.5, theta = 12, breaks_cm = grid$breaks_cm)
  expect_lt(p12[1], p8[1])
  ssd12 <- generate_ssd_weibull(2.5, 300, 25, dbh_rep = grid$dbh_rep,
                                breaks_cm = grid$breaks_cm, theta_cm = 12)
  ssd8  <- generate_ssd_weibull(2.5, 300, 25, dbh_rep = grid$dbh_rep,
                                breaks_cm = grid$breaks_cm)
  expect_false(isTRUE(all.equal(as.numeric(ssd12), as.numeric(ssd8))))
  expect_lt(abs(sum(ssd12) - 300), 1e-8)
  expect_error(generate_ssd_weibull(2.5, 300, 25, theta_cm = -1), "`theta_cm` must be")
})

# Collects warning messages and returns the value with them (works under
# testthat edition 2 and 3).
with_warnings <- function(expr) {
  msgs <- character(0)
  value <- withCallingHandlers(expr, warning = function(w) {
    msgs <<- c(msgs, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  list(value = value, warnings = msgs)
}

test_that("generators return the realised shape, the realised BA and targets_met (R-2, C2)", {
  rj28 <- with_warnings(generate_ssd_reverse_j(q = 1.3, N_target = 400, BA_target = 28))
  rj20 <- with_warnings(generate_ssd_reverse_j(q = 1.3, N_target = 400, BA_target = 20))
  wb   <- with_warnings(generate_ssd_weibull(c_shape = 2.5, N_target = 400, BA_target = 28))
  bm   <- with_warnings(generate_ssd_bimodal(N_target = 800, BA_target = 35))
  for (r in list(rj28, rj20, wb, bm)) {
    x <- r$value
    expect_length(r$warnings, 0)
    expect_identical(attr(x, "targets_met"), TRUE)
    expect_lt(abs(attr(x, "ba_realised") - stand_basal_area(as.numeric(x))), 1e-12)
    # the attribute is the classification of the returned stem numbers
    expect_identical(attr(x, "realised_shape"),
                     classify_ssd(as.numeric(x), stem_number = sum(x))$category)
  }
  # q = 1.3 with 28 m2/ha: the solver raises the large classes (U-shape)
  expect_identical(attr(rj28$value, "realised_shape"), "Bimodal")
  expect_gt(rj28$value[10], rj28$value[7])
  # q = 1.3 with 20 m2/ha stays a declining reverse-J
  expect_identical(attr(rj20$value, "realised_shape"), "Reverse-J")
  expect_true(all(diff(as.numeric(rj20$value)) <= 0))
  expect_identical(attr(wb$value, "realised_shape"), "Unimodal")
  expect_identical(attr(bm$value, "realised_shape"), "Bimodal")
  expect_lt(abs(attr(rj28$value, "ba_realised") - 28), 1e-8)
  # the stem numbers themselves are unchanged (v0.2.0 values)
  expect_lt(max(abs(as.numeric(rj28$value) -
                      c(84.4043, 62.6027, 46.8285, 36.1355, 29.3031,
                        25.6077, 24.4923, 25.5288, 28.3878, 36.7093))), 1e-4)
})

test_that("generators warn and flag targets that cannot be met (R-2, C3)", {
  # 600 stems/ha with 2 m2/ha: QMD 6.51 cm < 9.75 cm (smallest class diameter).
  # v0.2.0 returned BA 4.48 without a warning.
  ba_600_in_class1 <- 600 * pi / 4 * 0.0975^2      # 4.4797 m2/ha
  for (gen in list(function() generate_ssd_weibull(2.5, 600, 2),
                   function() generate_ssd_reverse_j(1.5, 600, 2),
                   function() generate_ssd_bimodal(N_target = 600, BA_target = 2))) {
    r <- with_warnings(gen())
    expect_true(any(grepl("cannot both be met", r$warnings)))
    expect_true(any(grepl("quadratic mean diameter (6.51 cm)", r$warnings, fixed = TRUE)))
    expect_identical(attr(r$value, "targets_met"), FALSE)
    expect_lt(abs(sum(r$value) - 600), 1e-8)                       # N kept
    expect_lt(abs(attr(r$value, "ba_realised") - ba_600_in_class1), 1e-10)
  }
  # 100 stems/ha with 60 m2/ha: QMD 87.4 cm > 55 cm (open class diameter)
  big <- with_warnings(generate_ssd_weibull(2.5, 100, 60))
  expect_true(any(grepl("quadratic mean diameter (87.40 cm)", big$warnings, fixed = TRUE)))
  expect_identical(attr(big$value, "targets_met"), FALSE)
  expect_lt(abs(attr(big$value, "ba_realised") - 100 * pi / 4 * 0.55^2), 1e-10)
})

test_that("generators: targets just inside the class-diameter range are met without a warning", {
  ba_for_qmd <- function(n, qmd) n * pi / 4 * (qmd / 100)^2
  inside_hi <- with_warnings(generate_ssd_weibull(2.5, 100, ba_for_qmd(100, 54.9)))
  inside_lo <- with_warnings(generate_ssd_reverse_j(1.5, 600, ba_for_qmd(600, 9.8)))
  for (r in list(inside_hi, inside_lo)) {
    expect_length(r$warnings, 0)
    expect_identical(attr(r$value, "targets_met"), TRUE)
  }
  outside <- with_warnings(generate_ssd_weibull(2.5, 100, ba_for_qmd(100, 55.5)))
  expect_identical(attr(outside$value, "targets_met"), FALSE)
  expect_length(outside$warnings, 1)
})

test_that("generators work on a grid with 2 classes; realised_shape is NA there (MF-1)", {
  # With 2 classes, N and BA fix the two stem numbers:
  # n1 + n2 = 300 and pi / 4 * (0.12^2 * n1 + 0.30^2 * n2) = 10.
  # v0.2.0 returned them; 6974c97 stopped with an error of classify_ssd().
  g <- c(12, 30); b <- c(8, 20, Inf)
  n2 <- (10 / (pi / 4) - 0.12^2 * 300) / (0.30^2 - 0.12^2)
  by_hand <- c(300 - n2, n2)
  for (r in list(with_warnings(generate_ssd_weibull(2.5, 300, 10, dbh_rep = g, breaks_cm = b)),
                 with_warnings(generate_ssd_reverse_j(1.5, 300, 10, dbh_rep = g)),
                 with_warnings(generate_ssd_bimodal(r1 = 0.6, r2 = 1.5, N_target = 300,
                                                    BA_target = 10, dbh_rep = g,
                                                    breaks_cm = b)))) {
    expect_length(r$warnings, 0)
    expect_lt(max(abs(as.numeric(r$value) - by_hand)), 1e-8)
    expect_lt(max(abs(as.numeric(r$value) - c(188.7249, 111.2751))), 1e-4)
    expect_identical(attr(r$value, "realised_shape"), NA_character_)
    expect_identical(attr(r$value, "targets_met"), TRUE)
  }
})

test_that("realised_shape uses the default classifier, with the open top class (MF-2)", {
  # Weibull c = 2.5 with 300 stems/ha and 28 m2/ha: 51.8 stems/ha in the open
  # class above 50 cm against 8.4 in the 45-50 cm class. The default rules
  # (as in Paper 1) see a second peak; without the open class it is Unimodal.
  x <- generate_ssd_weibull(c_shape = 2.5, N_target = 300, BA_target = 28)
  expect_identical(attr(x, "realised_shape"), "Bimodal")
  expect_identical(attr(x, "realised_shape"),
                   classify_ssd(as.numeric(x), stem_number = 300)$category)
  expect_identical(classify_ssd(as.numeric(x), stem_number = 300,
                                exclude_open_class = TRUE)$category, "Unimodal")
  expect_gt(x[10], x[9])
})

test_that("generators flag a QMD between 8 and 9.75 cm, with the class-diameter reason (N-3)", {
  # QMD 9 cm: above the 8 cm inventory threshold, but below the smallest
  # class diameter (9.75 cm), as for the stands Paper 1 flagged.
  ba_qmd9 <- 600 * pi / 4 * 0.09^2                   # 3.817 m2/ha
  expect_lt(abs(stand_qmd(600, ba_qmd9) - 9), 1e-12)
  for (gen in list(function() generate_ssd_weibull(2.5, 600, ba_qmd9),
                   function() generate_ssd_reverse_j(1.5, 600, ba_qmd9))) {
    r <- with_warnings(gen())
    expect_length(r$warnings, 1)
    expect_true(grepl(paste0("quadratic mean diameter (9.00 cm) lies outside the range ",
                             "of the class diameters (9.75 to 55 cm)"),
                      r$warnings[1], fixed = TRUE))
    expect_identical(attr(r$value, "targets_met"), FALSE)
    expect_lt(abs(attr(r$value, "ba_realised") - 600 * pi / 4 * 0.0975^2), 1e-10)
  }
})

test_that("generate_ssd_bimodal reports the Weibull fallback with a warning and an attribute (M2)", {
  # 1200 stems/ha, 15 m2/ha: understory mode 6.3 cm < theta_cm + sigma.
  # v0.2.0 returned the Weibull SSD without any notice.
  fb <- with_warnings(generate_ssd_bimodal(N_target = 1200, BA_target = 15))
  expect_length(fb$warnings, 1)
  expect_true(grepl("two cohorts cannot be separated", fb$warnings[1], fixed = TRUE))
  expect_true(grepl("understory mode (r1 x dG = 6.31 cm)", fb$warnings[1], fixed = TRUE))
  expect_identical(attr(fb$value, "weibull_fallback"), TRUE)
  expect_identical(attr(fb$value, "targets_met"), TRUE)
  expect_identical(attr(fb$value, "realised_shape"), "Reverse-J")
  # the returned SSD is the Weibull (c = 2.5) SSD for the same targets
  expect_identical(as.numeric(fb$value),
                   as.numeric(generate_ssd_weibull(2.5, 1200, 15)))
  # modes too close: r1 = 0.9, r2 = 1.1 are 0.2 dG apart < 2.5 x 0.12 dG
  close <- with_warnings(generate_ssd_bimodal(r1 = 0.9, r2 = 1.1,
                                              N_target = 400, BA_target = 28))
  expect_true(grepl("less than 2.5 x sigma", close$warnings[1], fixed = TRUE))
  expect_identical(attr(close$value, "weibull_fallback"), TRUE)
  # no fallback: FALSE and no warning
  ok <- with_warnings(generate_ssd_bimodal(N_target = 800, BA_target = 35))
  expect_length(ok$warnings, 0)
  expect_identical(attr(ok$value, "weibull_fallback"), FALSE)
})

test_that("generators stop on targets that are not one positive number", {
  expect_error(generate_ssd_weibull(2.5, 0, 28), "must each be one positive, finite number")
  expect_error(generate_ssd_reverse_j(1.3, 400, -1), "must each be one positive, finite number")
  expect_error(generate_ssd_bimodal(N_target = NA, BA_target = 28),
               "must each be one positive, finite number")
  expect_error(generate_ssd_weibull(2.5, c(400, 500), 28), "must each be one positive")
})

test_that("generators return non-negative stem counts", {
  expect_true(all(generate_ssd_weibull(2.5, 400, 28) >= 0))
  expect_true(all(generate_ssd_reverse_j(1.3, 300, 20) >= 0))
  expect_true(all(generate_ssd_bimodal(r1 = 0.5, r2 = 1.5,
                                       N_target = 400, BA_target = 28) >= 0))
})

# ==============================================================================
# Tests for: classify_ssd()
# ==============================================================================

test_that("classify_ssd returns a list with $category", {
  ssd <- generate_ssd_weibull(c_shape = 2.5, N_target = 400, BA_target = 28)
  result <- classify_ssd(ssd_abs = ssd, stem_number = 400)
  expect_true(is.list(result))
  expect_identical(names(result), c("category", "n_peaks", "spearman_rho",
                                    "class1_prop", "secondary_peak_ratio"))
  expect_true(result$category %in% c("Irregular", "Reverse-J", "Bimodal", "Unimodal"))
})

test_that("classify_ssd categorises a geometric-decay SSD as Reverse-J", {
  ssd <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  result <- classify_ssd(ssd_abs = ssd, stem_number = 788)
  expect_equal(result$category, "Reverse-J")
})

test_that("classify_ssd categorises a bimodal SSD correctly", {
  # documented two-cohort example (a fixed vector, so the test does not depend
  # on the generators' shape, review finding C2 / Package C)
  ssd <- c(50, 30, 10, 5, 20, 60, 40, 15, 5, 2)
  result <- classify_ssd(ssd_abs = ssd, stem_number = 237)
  expect_identical(result$category, "Bimodal")
  expect_gte(result$n_peaks, 2L)
  expect_gte(result$secondary_peak_ratio, 0.15)
  # raising the threshold above the observed ratio removes the Bimodal call
  higher <- classify_ssd(ssd, stem_number = 237,
                         threshold_secondary = result$secondary_peak_ratio + 0.01)
  expect_false(identical(higher$category, "Bimodal"))
})

test_that("classify_ssd: the default secondary-peak threshold 0.15 decides between two vectors (J-38 C)", {
  # The documented bimodal example has a secondary-peak ratio of 1.0, so it
  # cannot test the default 0.15. Two vectors with ratios on both sides of it:
  # smoothed class 1 = (100 + 80) / 2 = 90 in both;
  # smoothed class 6 = (10 + 20 + 26) / 3 = 56 / 3 -> ratio 0.2074
  above <- c(100, 80, 40, 15, 10, 20, 26, 8, 4, 2)
  # smoothed class 6 = (10 + 12 + 16) / 3 = 38 / 3 -> ratio 0.1407
  below <- c(100, 80, 40, 15, 10, 12, 16, 5, 2, 1)

  ra <- classify_ssd(above, stem_number = sum(above))
  rb <- classify_ssd(below, stem_number = sum(below))
  expect_lt(abs(ra$secondary_peak_ratio - (56 / 3) / 90), 1e-12)
  expect_lt(abs(rb$secondary_peak_ratio - (38 / 3) / 90), 1e-12)
  expect_identical(ra$category, "Bimodal")
  expect_identical(rb$category, "Reverse-J")
  # moving the threshold across each ratio flips the call
  expect_identical(classify_ssd(above, sum(above), threshold_secondary = 0.21)$category,
                   "Reverse-J")
  expect_identical(classify_ssd(below, sum(below), threshold_secondary = 0.14)$category,
                   "Bimodal")
})

test_that("classify_ssd categorises a single-cohort SSD as Unimodal", {
  ssd <- c(5, 20, 60, 100, 60, 20, 5, 2, 1, 0)
  result <- classify_ssd(ssd_abs = ssd, stem_number = 273)
  expect_identical(result$category, "Unimodal")
  expect_identical(result$n_peaks, 1L)
})

test_that("classify_ssd: first-class dominance and a flat SSD give Irregular", {
  dom <- classify_ssd(c(95, 2, 1, 1, 1, 0, 0, 0, 0, 0), stem_number = 100)
  expect_identical(dom$category, "Irregular")
  expect_identical(dom$n_peaks, 1L)
  expect_equal(dom$class1_prop, 0.95, tolerance = 1e-12)
  flat <- classify_ssd(rep(10, 10), stem_number = 100)
  expect_identical(flat$category, "Irregular")
  expect_identical(flat$n_peaks, 0L)
})

test_that("classify_ssd classifies shares summing a hair below 1 like stem counts (C1, R-1)", {
  counts <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  shares <- counts / sum(counts)
  # float32-like rounding: the sum is 1 - 1e-7, not 1
  expect_equal(classify_ssd(shares * (1 - 1e-7), stem_number = 788)$category,
               "Reverse-J")
  expect_equal(classify_ssd(shares * (1 - 1e-7), stem_number = 788),
               classify_ssd(counts, stem_number = 788), tolerance = 1e-12)
  # any positive scale gives the same result (classification is scale-free)
  expect_identical(classify_ssd(shares * 0.3, stem_number = 788)$category,
                   "Reverse-J")
})

test_that("classify_ssd gives the same category for shares and counts on the bundled test data (C1)", {
  data("deepReveal_example_data", package = "deepReveal")
  targets <- as.matrix(
    deepReveal_example_data$test_data[, deepReveal_example_data$target_features]
  )
  # The bundled targets are shares; 35 of the 70 rows sum to less than 1
  expect_gt(sum(rowSums(targets) < 1), 0)
  cat_shares <- apply(targets, 1, function(r) classify_ssd(r, stem_number = 800)$category)
  cat_counts <- apply(targets, 1, function(r) classify_ssd(r * 800, stem_number = 800)$category)
  expect_identical(unname(cat_shares), unname(cat_counts))
})

test_that("classify_ssd decides sparsity from stem_number only, and an empty SSD is Irregular", {
  shares <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0) / 788
  sparse <- classify_ssd(shares, stem_number = 30)
  expect_identical(sparse$category, "Irregular")
  expect_true(is.na(sparse$n_peaks))
  expect_identical(classify_ssd(shares, stem_number = NA)$category, "Irregular")
  empty <- classify_ssd(rep(0, 10), stem_number = 800)
  expect_identical(empty$category, "Irregular")
  expect_true(is.na(empty$n_peaks))
  expect_identical(classify_ssd(rep(NA_real_, 10), stem_number = 800)$category,
                   "Irregular")
})

test_that("classify_ssd: exclude_open_class leaves the open top class out of the shape rules (R-3)", {
  # Declining stand with a heavy open class: second peak at the edge
  heavy_bimodal <- c(200, 140, 95, 65, 45, 30, 20, 14, 10, 70)
  def <- classify_ssd(heavy_bimodal, stem_number = 689)
  expect_identical(def$category, "Bimodal")          # default = Appendix S4.2
  expect_identical(as.integer(def$n_peaks), 2L)
  exc <- classify_ssd(heavy_bimodal, stem_number = 689, exclude_open_class = TRUE)
  expect_identical(exc$category, "Reverse-J")
  expect_identical(as.integer(exc$n_peaks), 1L)
  expect_lt(abs(exc$spearman_rho - (-1)), 1e-12)     # classes 1-9 strictly decreasing
  # the first-class share still uses all classes
  expect_lt(abs(exc$class1_prop - 200 / 689), 1e-15)

  # Declining stand whose open class lowers the Spearman rho to -0.78 (> -0.80)
  heavy_unimodal <- c(300, 167, 93, 51, 29, 16, 9, 5, 10, 40)
  def2 <- classify_ssd(heavy_unimodal, stem_number = 720)
  expect_identical(def2$category, "Unimodal")
  expect_gt(def2$spearman_rho, -0.80)
  exc2 <- classify_ssd(heavy_unimodal, stem_number = 720, exclude_open_class = TRUE)
  expect_identical(exc2$category, "Reverse-J")
  expect_lt(abs(exc2$spearman_rho - cor(1:9, heavy_unimodal[1:9], method = "spearman")), 1e-12)
})

test_that("classify_ssd: exclude_open_class does not change stands without an open-class effect", {
  for (ssd in list(c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0),
                   c(5, 20, 60, 100, 60, 20, 5, 2, 1, 0),
                   c(50, 30, 10, 5, 20, 60, 40, 15, 5, 2))) {
    expect_identical(classify_ssd(ssd, sum(ssd), exclude_open_class = TRUE)$category,
                     classify_ssd(ssd, sum(ssd))$category)
  }
  # the default is FALSE: same list as without the argument
  expect_identical(classify_ssd(c(200, 140, 95, 65, 45, 30, 20, 14, 10, 70), 689),
                   classify_ssd(c(200, 140, 95, 65, 45, 30, 20, 14, 10, 70), 689,
                                exclude_open_class = FALSE))
  expect_error(classify_ssd(c(10, 5, 2), 100, exclude_open_class = TRUE), "at least 4")
  expect_error(classify_ssd(c(10, 5, 2, 1), 100, exclude_open_class = NA),
               "must be TRUE or FALSE")
})

test_that("classify_ssd with very few stems returns Irregular", {
  ssd <- c(5, 3, 1, 0, 1, 0, 0, 0, 0, 0)
  result <- classify_ssd(ssd_abs = ssd, stem_number = 10)
  expect_identical(result$category, "Irregular")
  expect_true(is.na(result$n_peaks))
  # the limit is strict: stem_number == sparse_limit is not sparse
  expect_false(is.na(classify_ssd(ssd, stem_number = 10, sparse_limit = 10)$n_peaks))
})

# ==============================================================================
# Tests for: compute_prediction_metrics()
# ==============================================================================

test_that("compute_prediction_metrics returns a one-row tibble with 4 metrics", {
  true_abs <- generate_ssd_weibull(c_shape = 2.5, N_target = 400, BA_target = 28)
  pred_rel <- true_abs / sum(true_abs)
  m <- compute_prediction_metrics(true_abs = true_abs, pred_rel = pred_rel, N_total = 400)
  expect_equal(nrow(m), 1)
  expect_true(all(c("kl", "jsd", "rmse", "r2") %in% names(m)))
})

test_that("compute_prediction_metrics: perfect prediction gives KL≈0, JSD≈0, R²≈1", {
  true_abs <- generate_ssd_weibull(c_shape = 2.5, N_target = 400, BA_target = 28)
  pred_rel <- true_abs / sum(true_abs)
  m <- compute_prediction_metrics(true_abs = true_abs, pred_rel = pred_rel, N_total = 400)
  expect_lt(abs(m$kl),  1e-12)
  expect_lt(abs(m$jsd), 1e-12)
  expect_lt(abs(m$r2 - 1), 1e-12)
  expect_lt(m$rmse, 1e-10)
})

test_that("compute_prediction_metrics equals the documented formulas", {
  obs  <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  pred <- c(0.52, 0.25, 0.11, 0.05, 0.025, 0.015, 0.01, 0.005, 0.003, 0.002)
  m <- compute_prediction_metrics(obs, pred, N_total = 788)
  p <- (obs / 788 + 1e-9) / sum(obs / 788 + 1e-9)
  q <- (pred + 1e-9) / sum(pred + 1e-9)
  expect_equal(m$kl, sum(p * log(p / q)), tolerance = 1e-12)
  expect_equal(m$jsd, jsd_divergence(obs / 788, pred), tolerance = 1e-12)
  expect_equal(m$rmse, sqrt(mean((obs - pred * 788)^2)), tolerance = 1e-12)
  expect_equal(m$r2, 1 - sum((obs - pred * 788)^2) / sum((obs - mean(obs))^2),
               tolerance = 1e-12)
})

test_that("compute_prediction_metrics: different shape gives positive KL and JSD", {
  true_abs <- generate_ssd_weibull(c_shape = 2.5, N_target = 400, BA_target = 28)
  pred_ssd <- generate_ssd_weibull(c_shape = 4.0, N_target = 400, BA_target = 28)
  pred_rel <- pred_ssd / sum(pred_ssd)
  m <- compute_prediction_metrics(true_abs = true_abs, pred_rel = pred_rel, N_total = 400)
  expect_gt(m$kl,  0)
  expect_gt(m$jsd, 0)
  expect_gte(m$rmse, 0)
})

test_that("compute_prediction_metrics accepts observed shares summing a hair below 1 (C1, R-1)", {
  counts <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
  pred   <- c(0.52, 0.25, 0.11, 0.05, 0.025, 0.015, 0.01, 0.005, 0.003, 0.002)
  shares <- counts / sum(counts) * (1 - 1e-7)   # float32-like sum
  m_sh <- compute_prediction_metrics(shares, pred)
  m_ct <- compute_prediction_metrics(counts, pred)
  expect_false(anyNA(unlist(m_sh)))
  # KL, JSD and R2 do not depend on the scale; RMSE scales with N_total
  expect_equal(m_sh$kl,  m_ct$kl,  tolerance = 1e-10)
  expect_equal(m_sh$jsd, m_ct$jsd, tolerance = 1e-10)
  expect_equal(m_sh$r2,  m_ct$r2,  tolerance = 1e-10)
  expect_equal(m_sh$rmse * sum(counts) / (1 - 1e-7), m_ct$rmse, tolerance = 1e-10)
})

test_that("compute_prediction_metrics: shares on the bundled test data give no NA rows (C1)", {
  data("deepReveal_example_data", package = "deepReveal")
  obj   <- deepReveal_example_data
  obs   <- as.matrix(obj$test_data[, obj$target_features])
  preds <- as.matrix(obj$top_model_predictions[, paste0(obj$target_features, "_pred")])
  kl <- vapply(seq_len(nrow(obs)), function(i)
    compute_prediction_metrics(obs[i, ], preds[i, ])$kl, numeric(1))
  expect_false(anyNA(kl))
})

test_that("compute_prediction_metrics returns NA row when N_total <= 0 or NA", {
  true_abs <- c(0.1, 0.2, 0.3, 0.2, 0.1, 0.05, 0.02, 0.01, 0.01, 0.01)
  m_na <- compute_prediction_metrics(true_abs, true_abs, N_total = NA)
  expect_true(all(is.na(unlist(m_na))))
  m_neg <- compute_prediction_metrics(true_abs, true_abs, N_total = -1)
  expect_true(all(is.na(unlist(m_neg))))
  m_empty <- compute_prediction_metrics(rep(0, 10), true_abs)
  expect_true(all(is.na(unlist(m_empty))))
})

test_that("compute_prediction_metrics returns NA row when N_total = 0", {
  true_abs <- c(0.1, 0.2, 0.3, 0.2, 0.1, 0.05, 0.02, 0.01, 0.01, 0.01)
  pred_rel <- true_abs / sum(true_abs)
  m <- compute_prediction_metrics(true_abs = true_abs, pred_rel = pred_rel, N_total = 0)
  expect_true(all(is.na(unlist(m))))
})

test_that("compute_prediction_metrics: KL >= 0, JSD in [0, log(2)], RMSE >= 0, R2 <= 1", {
  true_abs <- generate_ssd_reverse_j(q = 1.3, N_target = 300, BA_target = 20)
  pred_ssd <- generate_ssd_weibull(c_shape = 3.0, N_target = 300, BA_target = 20)
  pred_rel <- pred_ssd / sum(pred_ssd)
  m <- compute_prediction_metrics(true_abs = true_abs, pred_rel = pred_rel, N_total = 300)
  expect_gte(m$kl,   0)
  expect_gte(m$jsd,  0)
  expect_lte(m$jsd,  log(2) + 1e-9)
  expect_gte(m$rmse, 0)
  expect_lte(m$r2,   1 + 1e-9)
})

# ==============================================================================
# Wrong inputs stop with an error (Package C: J-37 (2), J-38 (C), O-4)
# Before Package C each of these returned a category or a number.
# ==============================================================================

obs_ssd  <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
pred_ssd <- c(0.52, 0.25, 0.11, 0.05, 0.025, 0.015, 0.01, 0.005, 0.003, 0.002)

test_that("classify_ssd stops on negative or infinite stem counts", {
  # v0.2.0 returned "Unimodal" for the negative value and "Irregular" for Inf
  expect_error(classify_ssd(replace(obs_ssd, 3, -100), stem_number = 588),
               "negative values \\(class 3\\)")
  expect_error(classify_ssd(replace(obs_ssd, 3, Inf), stem_number = 588),
               "infinite values \\(class 3\\)")
  expect_error(classify_ssd(c(10, 5), stem_number = 100), "at least 3")
  # NA is still treated as 0 (documented), not an error
  expect_identical(classify_ssd(replace(obs_ssd, 10, NA), stem_number = 788)$category,
                   "Reverse-J")
})

test_that("compute_prediction_metrics stops on vectors of different length", {
  # v0.2.0: R recycled the shorter vector and returned four numbers
  expect_error(compute_prediction_metrics(obs_ssd, pred_ssd[1:5]),
               "`true_abs` has 10 values but `pred_rel` has 5")
  expect_error(compute_prediction_metrics(obs_ssd, pred_ssd[1:4]),
               "`true_abs` has 10 values but `pred_rel` has 4")
})

test_that("compute_prediction_metrics stops on negative or infinite values and N_total = Inf", {
  # v0.2.0: N_total = Inf gave kl 1.39, rmse Inf, r2 -Inf without an error
  expect_error(compute_prediction_metrics(obs_ssd, pred_ssd, N_total = Inf),
               "`N_total` must be one finite number")
  expect_error(compute_prediction_metrics(replace(obs_ssd, 3, -100), pred_ssd),
               "`true_abs` contains negative values")
  expect_error(compute_prediction_metrics(obs_ssd, replace(pred_ssd, 3, -0.1)),
               "`pred_rel` contains negative values")
  expect_error(compute_prediction_metrics(replace(obs_ssd, 3, Inf), pred_ssd),
               "`true_abs` contains infinite values")
  # unchanged: NA or non-positive N_total still gives a row of NA
  expect_true(all(is.na(unlist(compute_prediction_metrics(obs_ssd, pred_ssd, N_total = NA)))))
  expect_true(all(is.na(unlist(compute_prediction_metrics(obs_ssd, pred_ssd, N_total = 0)))))
})

test_that("stand_basal_area and jsd_divergence stop on vectors of different length", {
  # v0.2.0: 5 counts with the 10 default midpoints gave 85.5 m2/ha silently
  expect_error(stand_basal_area(c(200, 150, 100, 80, 50)),
               "`counts` has 5 values but `midpoints_cm` has 10")
  expect_error(stand_basal_area(c(200, 150, 100, 80)),
               "`counts` has 4 values but `midpoints_cm` has 10")
  expect_error(jsd_divergence(c(1, 2, 3, 4), c(1, 2)),
               "`true_dist` has 4 values but `pred_dist` has 2")
  # equal lengths are unchanged
  expect_lt(abs(stand_basal_area(c(1, 1), midpoints_cm = c(10, 20)) -
                  pi / 4 * (0.1^2 + 0.2^2)), 1e-12)
})
