# deepReveal 0.2.0.9000 (development version)

## Known issues in v0.1.0 and v0.2.0

This list names every bug found so far that can change a result (a number, a
category or a plot) without an error message. It comes from an independent
code review of 23 November 2026 and the checks that followed. Each entry
says what happens, which function and versions are affected, who is
affected, and the fix status. "Fix planned for v0.3.0" means that the fix is
not yet in a release; v0.3.0 is planned for the end of January 2027. "Fixed
in the development version (from <date>)" means that the fix is on the main
branch of the GitHub repository from that date (install it with
`remotes::install_github("uhiltner/deepReveal")`) and will be part of
v0.3.0. Unless an entry says that it is fixed in the development version,
the issue also applies to the development version. This list is updated
whenever a fix is released.

The paper this package was developed with (Hiltner et al., neural-network
prediction of stem size distributions; it cites deepReveal v0.1.0) did not
compute its results with these package functions. It used separate, extended
copies of the functions in the project's own analysis code. These copies
avoid four of the issues below: the paper classified stem counts rather than
class shares, reported the realised shape of each generated reference stand,
excluded stands whose basal area could not be met, and drew an independent
noise factor for each stand. Its feature value sensitivity analysis applied
the ±10 % and ±20 % changes to the min-max-scaled inputs, as the paper's
supplement states. These points were checked on 23 November 2026; the other
issues below were not systematically checked against the project copies.

Abbreviations: SSD = stem size distribution (stems per diameter class);
DBH = diameter at breast height; N = stem density (stems/ha); BA = basal area
(m²/ha); KL = Kullback-Leibler divergence; JSD = Jensen-Shannon divergence;
RMSE = root mean squared error; R² = coefficient of determination.

### Stand-structure functions (Workflow 4, new in v0.2.0)

- **`classify_ssd()`: class shares that sum slightly below 1 are classified
  "Irregular"** (v0.2.0)
  - What happens: if the values you pass add up to less than 1, the function
    treats the stand as empty and returns "Irregular", without a warning.
    Class shares from a neural network often add up to 0.9999999 instead of
    exactly 1 because of rounding. In the bundled example data, 35 of the 70
    observed test stands and 40 of the 70 stored predictions
    (`top_model_predictions`) were affected: as shares, 37 observed and 42
    predicted stands were "Irregular", as stem counts 2 each.
  - Who is affected: only users who pass class shares (proportions). Stem
    counts (stems/ha) are not affected. Workaround for v0.2.0: pass stem
    counts (shares multiplied by the stand's stem density).
  - Fix status: fixed in the development version (from 14 December 2026).
    Only an SSD whose classes are all 0 or `NA` is treated as empty; whether
    a stand is too sparse is decided from `stem_number` only. Shares and stem
    counts of the same stand now give the same category.

- **`compute_prediction_metrics()`: all four metrics are `NA` for observed
  class shares that sum slightly below 1** (v0.2.0)
  - What happens: with observed shares and the default `N_total`
    (= the sum of the observed values, here just below 1), the function
    returns `NA` for KL, JSD, RMSE and R², without a warning. In the bundled
    example data, 35 of the 70 test stands were affected.
  - Who is affected: only users who pass observed shares as `true_abs` and
    leave `N_total` at its default. Workaround for v0.2.0: pass observed stem
    counts and the stand's stem density as `N_total`.
  - Fix status: fixed in the development version (from 14 December 2026).
    Only `N_total` that is `NA` or not positive gives a row of `NA`. With
    observed shares and the default `N_total`, RMSE is on the share scale.

- **`compute_prediction_metrics()`: RMSE and R² are wrong if the observed
  values and `N_total` are on different scales** (v0.2.0)
  - What happens: RMSE and R² compare the observed values with the predicted
    shares multiplied by `N_total`. If the observed values are shares but
    `N_total` is a stem density (or the observed values are counts per plot
    but `N_total` is per hectare), the two are on different scales. The
    function does not notice; the RMSE can look plausible although it is
    wrong. KL and JSD change only slightly (by less than 1 % on the example
    data).
  - Who is affected: only users who mix scales in this way.
  - Fix status: fix planned for v0.3.0 (a warning when the two scales
    differ).

- **SSD generators: the realised shape can differ from the named archetype**
  (`generate_ssd_weibull()`, `generate_ssd_reverse_j()`,
  `generate_ssd_bimodal()`; v0.2.0)
  - What happens: the generators meet the target N and BA exactly, but to do
    so they can bend the shape. For example,
    `generate_ssd_reverse_j(q = 1.3, N_target = 400, BA_target = 28)`, used
    in the README and the vignette, declines only up to the 35-40 cm class
    (24.5 stems/ha) and then rises again to 36.7 stems/ha in the open class
    above 50 cm, and `classify_ssd()` calls it "Bimodal". A
    Weibull stand can get a second bump in the open class above 50 cm.
  - Who is affected: anyone who uses the generated SSDs as reference
    archetypes. Workaround: check the realised shape of each generated SSD
    with `classify_ssd()`.
  - Fix status: reported in the development version (from 21 December
    2026): by design (N and BA are kept exact) the shape can still bend, but
    every generated SSD now carries its realised shape (attribute
    `realised_shape`), and the help pages, README and vignette explain why.
    The example above is reported as "Bimodal"; with 20 instead of 28 m²/ha
    the same q = 1.3 gives a "Reverse-J".

- **SSD generators: impossible N and BA targets give a wrong BA without a
  warning** (`generate_ssd_weibull()`, `generate_ssd_reverse_j()`,
  `generate_ssd_bimodal()`; v0.2.0)
  - What happens: the 10 DBH classes are represented by their midpoints,
    from 9.75 cm to 55 cm. If the quadratic mean diameter of the target
    (`stand_qmd(N, BA)`) lies outside this range, no SSD can meet both
    targets. The functions then return an SSD with the right N but a wrong
    BA. Example: 600 stems/ha with 2 m²/ha returns 4.48 m²/ha.
  - Who is affected: very dense young stands (quadratic mean diameter below
    9.75 cm) and stands of a few very large trees (above 55 cm). Workaround:
    check `stand_qmd()` before, or `stand_basal_area()` of the result after,
    generating.
  - Fix status: fixed in the development version (from 21 December 2026).
    The functions now warn and set `attr(x, "targets_met")` to `FALSE`; the
    BA actually reached is in `attr(x, "ba_realised")` (4.48 m²/ha in the
    example). N is still kept, and the SSD is still returned.

- **`generate_ssd_bimodal()` switches to a single-peaked distribution
  without telling you** (v0.2.0)
  - What happens: when the two cohorts cannot be separated (the smaller
    cohort too close to the 8 cm threshold, or the two cohorts too close to
    each other), the function returns a Weibull distribution instead. The
    help page describes this fallback, but you are not told when it happens.
    Example: 1200 stems/ha with 15 m²/ha gives a declining, not a two-peaked,
    SSD.
  - Who is affected: users who build sets of two-cohort reference stands.
    Workaround: check each result with `classify_ssd()`.
  - Fix status: fixed in the development version (from 21 December 2026).
    The function now warns and gives the reason (for example "the
    understory mode (r1 x dG = 6.31 cm) lies below ..."), and the result
    carries `attr(x, "weibull_fallback")` (`TRUE` or `FALSE`) and its
    realised shape ("Reverse-J" in the example).

- **`perturb_features()`: one factor for all stands, and incomplete inputs
  give `NA` or unscaled values** (v0.2.0)
  - What happens: each feature is multiplied by one factor for the whole data
    set, so every stand gets the same error. This simulates a systematic
    bias, not independent measurement errors per stand. In addition, a
    `multipliers` vector shorter than `perturb_feats` gives `NA` columns, and
    features missing from `scalers` are passed on unscaled; neither gives an
    error or a warning.
  - Who is affected: users who simulate measurement errors with this
    function; the second part only if the inputs are incomplete.
  - Fix status: fixed in the development version (from 21 December 2026).
    The new argument `noise_level` draws an independent random factor for
    each stand and feature (for example `noise_level = 0.1` for factors
    between 0.9 and 1.1); `factor_per = "data_set"` keeps one factor per
    feature for all stands, and a matrix of `multipliers` gives one factor
    per stand and feature. A `multipliers` vector of the wrong length and
    feature names that are not columns of the data now stop with an error;
    features without scalers give a warning.

- **Vectors of different length are not rejected** (`stand_basal_area()`,
  `jsd_divergence()`, `compute_prediction_metrics()`; v0.2.0)
  - What happens: if the two vectors (for example counts and class
    midpoints, or observed and predicted SSD) have different lengths, R
    silently reuses the shorter one, and a number is returned.
  - Who is affected: only users who pass vectors of different length by
    mistake.
  - Fix status: fixed in the development version (from 21 December 2026):
    vectors of different length stop with an error that gives both lengths.
    The class order is still not checked.

- **Negative or infinite values give a category or numbers**
  (`classify_ssd()`, `compute_prediction_metrics()`; v0.2.0)
  - What happens: a negative class value is read as a stem count, and an
    infinite one as a very large count, without an error. Examples: an SSD
    with one negative class was classified "Unimodal", one with an infinite
    class "Irregular"; `compute_prediction_metrics()` with `N_total = Inf`
    returned a KL of 1.39, an RMSE of `Inf` and an R² of `-Inf`.
  - Who is affected: only users whose data contain such values by mistake
    (for example from a failed unit conversion).
  - Fix status: fixed in the development version (from 21 December 2026):
    negative and infinite values stop with an error that names the class.
    `NA` values are treated as before.

### Sensitivity and evaluation functions (Workflows 1-3)

- **`kl_divergence_metric()` returns 0 for two plain vectors** (v0.1.0,
  v0.2.0)
  - What happens: a plain vector is read as many one-class distributions,
    one per value, so any two vectors give a KL of 0, which reads as a
    perfect fit. The same happens for a one-column matrix or data frame, for
    example `matrix(obs)` or `cbind(obs)`. Matrices and data frames with one
    distribution per row give the correct result.
  - Who is affected: only users who pass plain vectors or one-column
    matrices, for example the observed and predicted SSD of one stand.
    Inside `permutation_feature_importance()` the function receives matrices
    with one row per stand and is not affected. Workaround:
    `kl_divergence_metric(matrix(obs, nrow = 1), matrix(pred, nrow = 1))`.
  - Fix status: plain vectors are fixed in the development version (from
    14 December 2026): a plain vector is one distribution, and two plain
    vectors give the KL of the pair. One-column matrices and data frames
    still give 0; fix planned for v0.3.0.

- **`kl_divergence_metric()` leaves out rows with missing values without a
  warning** (v0.1.0, v0.2.0)
  - What happens: rows with `NA` or `NaN` values (and all-zero rows with
    `smoothing_value = 0`) are dropped, and the mean is taken over the
    remaining rows. You are not told that the mean covers fewer stands.
    This holds with philentropy 0.10 or later; with older philentropy
    versions the function stopped with an error for such rows.
  - Who is affected: only users whose data contain missing values or
    all-zero rows.
  - Fix status: fixed in the development version (from 14 December 2026).
    The rows are still left out of the mean, but a warning now gives the
    number of dropped rows.

- **`permutation_feature_importance()`: the help page gives the wrong
  default for `higher_is_better`** (v0.2.0)
  - What happens: since v0.2.0 the default is `FALSE` (lower is better, as
    for KL divergence), but the help page still says `TRUE`. If you use a
    metric where higher is better (for example R²) and rely on the help page,
    the importances come out with the wrong sign and the ranking is
    reversed. In v0.1.0 the default was `TRUE`, as documented; with an error
    metric such as KL divergence you had to set `FALSE` yourself.
  - Who is affected: users of v0.2.0 who use a metric where higher is
    better (for example R²) and leave `higher_is_better` at its default, and
    code written for v0.1.0 that relied on the old default `TRUE`. With KL
    divergence or RMSE the v0.2.0 default is right. Workaround: always set
    `higher_is_better`.
  - Fix status: fix planned for v0.3.0.

- **`feature_value_sensitivity()`: the baseline stand and the "error effect"
  are not what the names suggest** (v0.1.0, v0.2.0)
  - What happens: (1) the baseline stand is the mean of every input column,
    including coded categorical inputs such as species or region codes (a
    mean code is not a species), and when one share input (for example the
    share of the main species) is varied, the other shares stay fixed, so
    the shares no longer add up to 100 %; the response curves therefore
    describe the model at input combinations that no real stand has.
    (2) The "+-10 %" error effect multiplies the input values as they are
    stored in the data object. If the inputs are scaled (as in the bundled
    example data, where the continuous inputs are scaled to 0-1), this is
    10 % of the scaled value, not 10 % of the measured value. (3) If `target_labels` names only some of the
    targets, the plots leave out all other targets; the returned data are
    complete.
  - Who is affected: (1) all users whose models have categorical or share
    inputs; (2) users whose model inputs are scaled; (3) users who label only
    some targets.
  - Fix status: fix planned for v0.3.0.

- **`analyze_and_visualize_predictions()`: the per-class "KL" does not
  measure how well an SSD is predicted** (v0.1.0, v0.2.0)
  - What happens: the `KL` column of `class_stats` compares how one DBH class
    is spread across all stands, observed versus predicted, so it says
    nothing about the fit of a stand's SSD. In v0.2.0 it does not even
    change when all predictions of that class are doubled. The same column is written to
    the per-class CSV file of `generate_feature_set_prediction_plots()`.
    R², RMSE, MSE and MAE are not affected (in v0.2.0).
  - Who is affected: anyone who reads this column as a measure of fit.
  - Fix status: fix planned for v0.3.0.

- **`analyze_and_visualize_predictions()`: R² was the squared correlation**
  (v0.1.0 only)
  - What happens: in v0.1.0, R² per stand and per class was computed as the
    squared correlation between observed and predicted values. This
    overstates the fit when predictions are biased (for example all too
    high).
  - Who is affected: users of v0.1.0 who report these R² values.
  - Fix status: fixed in v0.2.0 (R² = 1 - residual sum of squares / total
    sum of squares).

- **`analyze_and_visualize_predictions()`: duplicated stand IDs are pooled,
  and `features_to_exclude` is ignored** (v0.1.0, v0.2.0)
  - What happens: rows with the same stand ID are merged into one stand in
    `stand_stats`. The argument `features_to_exclude` (also passed on by
    `generate_feature_set_prediction_plots()`) is accepted but has no effect;
    the excluded classes stay in the statistics.
  - Who is affected: only users whose stand IDs are not unique, or who pass
    `features_to_exclude` to these two functions.
  - Fix status: fix planned for v0.3.0.

- **`run_feature_set_sensitivity_training()`: an existing model file is
  kept, and one training run per feature set** (v0.1.0, v0.2.0)
  - What happens: if a model file with the same name already exists in
    `save_trained_models_path`, the new model is not saved (only a warning),
    so the folder keeps the model of an earlier run while the results file
    holds the new run. In addition, each feature set is trained once, with
    one seed, and scored by its lowest validation loss over the epochs; the
    differences between feature sets can be smaller than the differences
    between two runs of the same set with different seeds.
  - Who is affected: users who rerun into the same folder and later reload
    the saved models; anyone who ranks feature sets by these losses.
  - Fix status: fix planned for v0.3.0.

### Tests

- Some tests in v0.1.0 and v0.2.0 could not fail: the tests of the SSD
  generators used tolerances of up to 200 %, two tests of `classify_ssd()`
  accepted every possible category, and the only test of
  `kl_divergence_metric()` with plain vectors used two identical vectors,
  for which 0 is the right answer. They therefore did not detect the bugs
  above. Fix status: fixed in the development version (from 14 December
  2026) for the tests named here: N and BA are checked with absolute
  errors below 1e-8, the two `classify_ssd()` tests expect one category
  each, and `kl_divergence_metric()` is tested with two different vectors
  and with a pair that fixes the direction KL(observed || predicted). Each
  fix of the development version comes with a test that fails on the old
  code. Not yet fixed: several exported functions that need Keras or saved
  results have no tests; tests planned for v0.3.0.

## Changes

Behaviour changes in the development version (from 21 December 2026). They
fix the known issues above or add options; code that relied on the old
behaviour can give a different result, an error or a warning:

- SSD generators (`generate_ssd_weibull()`, `generate_ssd_reverse_j()`,
  `generate_ssd_bimodal()`): the returned vector is unchanged, but it now
  carries the attributes `realised_shape`, `ba_realised` and `targets_met`
  (`generate_ssd_bimodal()` also `weibull_fallback`). Targets that cannot be
  met and the bimodal fallback now give a warning. Code that compares
  generator output with stored plain numbers (`identical()`, `all.equal()`,
  `testthat::expect_equal()`) must apply `as.numeric()` first, because the
  attributes make the comparison fail. New errors: N or BA
  targets that are not one positive, finite number; `dbh_rep` and
  `breaks_cm` that describe different classes (for example different
  lengths, or a class diameter outside its class).
- `generate_ssd_weibull()`: new argument `theta_cm`, the DBH where the
  Weibull distribution starts (default 8 cm, `SG_DBH_THETA`, as before), as
  `generate_ssd_bimodal()` already had.
- `classify_ssd()`: new argument `exclude_open_class` (default `FALSE`, as
  before). With `TRUE`, the open top class (> 50 cm) is left out of the
  shape rules, so many large trees in that class no longer form an extra
  peak at the edge. The help page explains this edge effect.
- `classify_ssd()` and `compute_prediction_metrics()`: negative or infinite
  values stop with an error; `compute_prediction_metrics()` also stops for
  an `N_total` that is not one number or is infinite.
- `stand_basal_area()`, `jsd_divergence()`, `compute_prediction_metrics()`:
  vectors of different length stop with an error.
- `perturb_features()`: new arguments `noise_level` (random factors) and
  `factor_per` (default `"stand"`: one factor per stand and feature;
  `"data_set"`: one factor per feature for all stands, the v0.2.0 design).
  `multipliers` can be a matrix with one factor per stand and feature. When
  factors are drawn, they are returned in `attr(x, "multipliers")`. New
  errors: `multipliers` of the wrong length, both or neither of
  `multipliers` and `noise_level`, feature names that are not columns of
  the data. New warning: features without scalers (give a feature
  `min = 0` and `max = 1` to pass it on unchanged on purpose). A single
  feature now keeps its column name.
- `SG_DBH_BREAKS` help page: gives the true class widths (two 3.5 cm
  classes, seven 5 cm classes, one open class above 50 cm).
- README, vignette and paper: the generators are no longer said to meet N
  and BA exactly in every case, and the realised shape of the reverse-J
  example is shown ("Bimodal" at 28 m²/ha, "Reverse-J" at 20 m²/ha).

Behaviour changes in the development version (from 14 December 2026):

- `classify_ssd()`: an SSD whose sum is positive but below 1 (for example
  class shares that add up to 0.9999999) is now classified by its shape; it
  was "Irregular" before. Only an SSD whose classes are all 0 or `NA` is
  treated as empty. Sparse stands are recognised from `stem_number` only,
  as before.
- `compute_prediction_metrics()`: an `N_total` between 0 and 1 (for example
  the default `sum(true_abs)` with observed shares) now gives the four
  metrics; it gave a row of `NA` before. Only `N_total` that is `NA` or not
  positive gives a row of `NA`.
- `kl_divergence_metric()`: a plain vector is one distribution. Two plain
  vectors give the KL of the pair (it was 0), and a plain vector together
  with a one-row matrix works (it stopped with an error before). A plain
  vector together with a one-column matrix (n x 1) now stops with an error
  about the dimensions; it returned 0 before. Rows that cannot be computed
  (missing values, all-zero rows with `smoothing_value = 0`) are still left
  out of the mean, but now with a warning that gives their number.
- `kl_divergence_metric()` help page: the default smoothing constant stays
  `1e-9`. The help page now says that the permutation feature importance of
  the paper (Hiltner et al.) used `1e-6`, and that
  `smoothing_value = 1e-6` reproduces those numbers.

Earlier changes in the development version:

- Dependencies: the packages philentropy and Metrics were replaced by a few
  lines of base R; the results are identical to philentropy 0.10 or later
  (checked against 0.10.0 and 0.10.1) and Metrics 0.1.4. The unused import
  cowplot was removed.
- Help-page examples: broken examples were fixed
  (`analyze_and_visualize_predictions()`, `compile_fit_predict_nn()`,
  `run_feature_set_sensitivity_training()`, `feature_value_sensitivity()`,
  `generate_feature_set_prediction_plots()`,
  `permutation_feature_importance()`). The examples that need no Keras now
  run (`analyze_and_visualize_predictions()`,
  `generate_feature_set_prediction_plots()`, `perturb_features()`, and a new
  example for `plot_feature_set_val_loss_heatmap()`).
- Tests: new tests check the results (values, not only that the code runs)
  of the help-page examples that need no Keras.
- Example model and data: the bundled example model is now the benchmark
  network (37 inputs) of Hiltner et al., retrained on 18 November 2026 after
  a correction of the conifer species coding. The inputs and targets of the
  example data are unchanged; the stored predictions
  (`top_model_predictions`) and training history (`top_model_metrics`) now
  come from the retrained network, so examples that use them give slightly
  different numbers. The data documentation now gives the correct number of
  plots (50, not 30).
- Continuous integration: GitHub Actions runs `R CMD check` on Ubuntu and
  Windows for every push to the main branch and every pull request.
- README: installation from GitHub (the main repository); citation year of
  the Zenodo record corrected to 2026; new section "Scope and limitations";
  link for reporting bugs.
- New: this NEWS file and a bug report template for GitHub issues.
- Licence field written in the standard R form `GPL-3`; the licence terms
  are unchanged. Builds from a clone of the repository now leave out the
  development files.

# deepReveal 0.2.0

Version of 8 July 2026 (git tag set on 30 November 2026); no archived
release.

- New stand-structure functions (Workflow 4): `classify_ssd()`,
  `generate_ssd_weibull()`, `generate_ssd_reverse_j()`,
  `generate_ssd_bimodal()`, `compute_prediction_metrics()`,
  `jsd_divergence()`, `stand_qmd()`, `stand_basal_area()`,
  `perturb_features()`, and the DBH class constants `SG_DBH_BREAKS`,
  `SG_DBH_MIDPOINTS`, `SG_DBH_THETA`. See the vignette, Part 4.
- `permutation_feature_importance()`: the default of `higher_is_better` is
  now `FALSE` (lower is better, as for KL divergence).
- `analyze_and_visualize_predictions()`: R² is now
  1 - residual sum of squares / total sum of squares (was the squared
  correlation); the per-class KL uses the same smoothing as the other KL
  functions.
- `compile_fit_predict_nn()` no longer prints the model summary, and works on
  R versions before 4.4.0.
- The package entropy is no longer needed.

# deepReveal 0.1.0

Released 16 April 2026; archived on Zenodo (doi:10.5281/zenodo.19607469).

- First release: permutation feature importance, feature value sensitivity,
  feature-set comparison (training, validation-loss heatmap, prediction
  plots), training with `compile_fit_predict_nn()`, and the KL divergence
  metric `kl_divergence_metric()`.
