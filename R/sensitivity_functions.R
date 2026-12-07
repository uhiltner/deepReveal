#' @title Perform Permutation Feature Importance for a Keras Model
#'
#' @description This function calculates feature importance for a trained Keras
#'   model using a permutation-based approach. It systematically shuffles each
#'   predictor variable, measures the resulting decrease in model performance
#'   using a specified metric (e.g., KL divergence), and ranks features by their
#'   importance. The function handles loading the model and data, performs the
#'   permutations, and can save a publication-quality bar plot of the results.
#'
#' @details The importance of a feature is quantified as the average change in
#'   the performance metric when that feature's values are permuted. If
#'   `higher_is_better = TRUE` (e.g., for R-squared), importance is calculated as
#'   `(baseline_performance - permuted_performance)`. If `FALSE` (e.g., for an
#'   error metric like KL divergence or RMSE), importance is calculated as
#'   `(permuted_performance - baseline_performance)`. A positive importance score
#'   always indicates that the feature contributes positively to the model's performance.
#'
#' @section Handling Custom Loss Functions:
#'   If the Keras model was trained with a custom loss function, this function
#'   can load it correctly, provided the loss function follows the structure of
#'   a weighted sum of KL divergence and Mean Absolute Error. To enable this,
#'   the `custom_loss_alpha` parameter must be provided with the same alpha
#'   value that was used during training.
#'
#' @section Python Backend Setup:
#' This function requires a working Python environment with the TensorFlow
#' library installed. It is designed to work with either the `keras` or `keras3`
#' R package. It is recommended that users install one of these packages and
#' configure their Python environment before use (e.g., via `keras::install_keras()`).
#'
#' @param model_path A string specifying the full path to the saved Keras model
#'   in the `.keras` directory format.
#' @param model_data_path A string specifying the full path to the `.RData` file
#'   containing the data object specified in `model_data_name`.
#' @param model_data_name A string specifying the name of the R object within the
#'   `.RData` file that contains the data (e.g., "model_data").
#' @param custom_loss_alpha An optional numeric value. If the model was trained with the custom
#'   combined KLD+MAE loss, provide the alpha weight used during training here.
#'   Defaults to `NULL`, assuming a standard loss function.
#' @param input_feature_set A string identifying the set of input features to use.
#'   This can be a key like "full.inputs" to use `loaded_data_object$input_features`,
#'   a name of a list element within `loaded_data_object$feature_sets`, or a
#'   character vector of feature names.
#' @param target_features An optional character vector of target feature names.
#'   If `NULL` (the default), the function attempts to retrieve them from
#'   `loaded_data_object$target_features`.
#' @param metric_function A function used to calculate the model's performance metric.
#'   This function must accept two arguments, `(y_true, y_pred)`, and return a single
#'   numeric value. Required.
#' @param higher_is_better A logical value. Set to `TRUE` if a higher score from
#'   `metric_function` indicates better model performance (e.g., R-squared), or
#'   `FALSE` if a lower score is better (e.g., RMSE, KL divergence).
#'   Defaults to `TRUE`.
#' @param feature_labels An optional named character vector to provide user-friendly
#'   labels for features in the output plot. The names should be the raw feature
#'   names (e.g., `c("stem_number.ha" = "Stem Number / ha")`). If `NULL`, raw
#'   feature names are used. Defaults to `NULL`.
#' @param plot_filename An optional string for the desired filename of the output
#'   plot (e.g., "pfi_plot.pdf"). If `NULL`, the plot is not saved to disk.
#'   Defaults to `NULL`.
#' @param plot_save_path A string for the directory path where the plot will be saved.
#'   Required if `plot_filename` is not `NULL`.
#' @param bar_color The fill color for the bars in the plot. Can be "orange",
#'   "grey", or a custom hex color code (e.g., "#1f77b4"). Defaults to "grey".
#' @param n_permutations An integer specifying the number of permutations to
#'   perform for each feature. Defaults to 5.
#' @param seed An optional integer to set the random seed for reproducibility.
#'   Defaults to `NULL`.
#' @param plot_width The width of the saved plot. Defaults to 8.
#' @param plot_height The height of the saved plot. Defaults to 8.
#' @param plot_units A string specifying the units for plot dimensions (e.g., "cm", "in").
#'   Defaults to "cm".
#'
#' @return A list containing:
#'   \item{results}{A data frame with two columns: `Feature` and `Importance`, sorted from most to least important.}
#'   \item{plot}{The ggplot object for the feature importance plot. Can be further customized.}
#'
#' @importFrom ggplot2 ggplot aes geom_bar coord_flip labs theme_classic theme element_text rel margin element_line element_blank ggsave
#' @importFrom stats predict na.omit
#' @importFrom rlang .data
#'
#' @examples
#' \dontrun{
#' # Needs keras3 (or keras) with a working Python backend.
#' # Uses the example data and model provided in the 'deepReveal' package and
#' # the package's KL divergence metric, kl_divergence_metric().
#'
#' # Path to the example Keras model included in the package
#' model_path <- system.file("extdata", "deepReveal_example_model.keras",
#'                           package = "deepReveal")
#'
#' # To use this function, the example data needs to be saved to a temporary
#' # .RData file first, as the function reads data from a path.
#' data("deepReveal_example_data")
#' temp_data_path <- file.path(tempdir(), "model_data.RData")
#' save(deepReveal_example_data, file = temp_data_path)
#'
#' # Run the permutation feature importance
#' # For a model with a custom loss, specify custom_loss_alpha
#' pfi_output <- permutation_feature_importance(
#'   model_path = model_path,
#'   model_data_name = "deepReveal_example_data",
#'   model_data_path = temp_data_path,
#'   custom_loss_alpha = 0.1, # Example alpha for custom loss
#'   input_feature_set = "full.inputs",
#'   metric_function = kl_divergence_metric,
#'   higher_is_better = FALSE,
#'   n_permutations = 10,
#'   seed = 123
#' )
#'
#' # View the results data frame
#' head(pfi_output$results)
#'
#' # Display the plot
#' print(pfi_output$plot)
#' }
#' @export
permutation_feature_importance <- function(model_path,
                                           model_data_path,
                                           model_data_name,
                                           custom_loss_alpha = NULL,
                                           input_feature_set,
                                           target_features = NULL,
                                           metric_function,
                                           higher_is_better = FALSE,
                                           feature_labels = NULL,
                                           plot_filename = NULL,
                                           plot_save_path = NULL,
                                           bar_color = "grey",
                                           n_permutations = 5,
                                           seed = NULL,
                                           plot_width = 8,
                                           plot_height = 8,
                                           plot_units = "cm") {

  # --- 0. Argument validation ---
  if (missing(metric_function) || !is.function(metric_function)) {
    stop("`metric_function` must be a function and is a required argument.")
  }
  if (!is.numeric(n_permutations) || length(n_permutations) != 1 || n_permutations < 1) {
    stop("`n_permutations` must be a single positive integer.")
  }
  n_permutations <- as.integer(n_permutations)
  if (!is.null(plot_filename) && is.null(plot_save_path)) {
    stop("`plot_save_path` must be provided when `plot_filename` is specified.")
  }
  if (!requireNamespace("ggplot2", quietly = TRUE)) {
    stop("Package 'ggplot2' is needed for plotting. Please install it.", call. = FALSE)
  }

  # --- 1. Set seed ---
  if (!is.null(seed)) set.seed(seed)

  # --- 2. Load Model ---
  message(paste("Loading model from:", model_path))
  if (!file.exists(model_path)) stop(paste("Model file not found at:", model_path))

  model <- NULL

  load_model_func <- NULL

  # This block dynamically loads the model using the appropriate package
  # to avoid R CMD check NOTEs for suggested packages.
  if (requireNamespace("keras3", quietly = TRUE)) {
    message("Using 'keras3' package to load model.")
    load_model_func <- get("load_model", asNamespace("keras3"))
    loss_kl_divergence <- get("loss_kl_divergence", asNamespace("keras3"))
    loss_mean_absolute_error <- get("loss_mean_absolute_error", asNamespace("keras3"))
  } else if (requireNamespace("keras", quietly = TRUE)) {
    message("Using 'keras' package as a fallback to load model.")
    load_model_func <- get("load_model", asNamespace("keras"))
    loss_kl_divergence <- get("loss_kullback_leibler_divergence", asNamespace("keras"))
    loss_mean_absolute_error <- get("loss_mean_absolute_error", asNamespace("keras"))
  } else {
    stop("Neither 'keras3' nor 'keras' package is available to load the model.")
  }

  tryCatch({
    if (!is.null(custom_loss_alpha)) {
      message("Defining custom loss function for model loading...")
      loss_combined_kld_mae <- function(y_true, y_pred) {
        kld_loss <- loss_kl_divergence(y_true, y_pred)
        mae_loss <- loss_mean_absolute_error(y_true, y_pred)
        (custom_loss_alpha * kld_loss) + ((1 - custom_loss_alpha) * mae_loss)
      }
      model <- load_model_func(
        model_path,
        custom_objects = c("custom_loss" = loss_combined_kld_mae)
      )
    } else {
      model <- load_model_func(model_path)
    }
    message("Model loaded successfully.")
  }, error = function(e) {
    stop(paste("Failed to load model. Error:", e$message))
  })

  if (is.null(model)) stop("Model could not be loaded.")

  # --- 3. Load Data ---
  message(paste("Loading data from:", model_data_path))
  if (!file.exists(model_data_path)) stop(paste("Data file not found at:", model_data_path))
  data_env <- new.env(); load(model_data_path, envir = data_env)
  if (!model_data_name %in% ls(envir = data_env)) stop(paste("Object '", model_data_name, "' not found in loaded RData file."))
  loaded_data_object <- data_env[[model_data_name]]; message("Data loaded successfully.")
  if (is.null(loaded_data_object$test_data)) stop(paste0("`test_data` not found in '", model_data_name, "' object."))
  test_data_df <- loaded_data_object$test_data
  if (!is.data.frame(test_data_df) && !is.matrix(test_data_df)) stop("`test_data` must be a data frame or matrix.")

  # --- 4. Determine Target Features ---
  actual_target_features <- NULL
  if (!is.null(target_features)) {
    if (is.character(target_features) && length(target_features) > 0) {
      actual_target_features <- target_features
      message("Using `target_features` from function call.")
    } else {
      stop("Provided `target_features` must be a character vector.")
    }
  } else {
    if (!is.null(loaded_data_object$target_features)) {
      actual_target_features <- loaded_data_object$target_features
      message(paste("Using `target_features` from '", model_data_name, "$target_features'.", sep=""))
    } else {
      stop(paste0("`target_features` not in call and not in '", model_data_name, "$target_features'."))
    }
  }

  # --- 5. Determine Actual Input Features ---
  actual_input_features <- NULL
  if (is.character(input_feature_set) && length(input_feature_set) > 1) {
    actual_input_features <- input_feature_set
    message("Using `input_feature_set` directly as the vector of feature names.")
  } else if (is.character(input_feature_set) && length(input_feature_set) == 1) {
    if (input_feature_set %in% names(loaded_data_object)) {
      actual_input_features <- loaded_data_object[[input_feature_set]]
      message(paste("Using input features from `", model_data_name, "$", input_feature_set, "`.", sep=""))
    } else if (!is.null(loaded_data_object$feature_sets) && input_feature_set %in% names(loaded_data_object$feature_sets)) {
      actual_input_features <- loaded_data_object$feature_sets[[input_feature_set]]
      message(paste("Using input feature set key '", input_feature_set, "' from `", model_data_name, "$feature_sets`.", sep=""))
    }
  }

  if (is.null(actual_input_features)) {
    if (!is.null(loaded_data_object$input_features)) {
      actual_input_features <- loaded_data_object$input_features
      message(paste("Using `input_features` from `", model_data_name, "$input_features` as fallback.", sep=""))
    } else {
      stop("Could not determine `actual_input_features`.")
    }
  }

  # --- 6. Prepare test_x and test_y ---
  missing_inputs <- actual_input_features[!actual_input_features %in% colnames(test_data_df)]
  if (length(missing_inputs) > 0) {
    stop(paste("Input features not found in `test_data_df`:", paste(missing_inputs, collapse=", ")))
  }
  missing_targets <- actual_target_features[!actual_target_features %in% colnames(test_data_df)]
  if (length(missing_targets) > 0) {
    stop(paste("Target features not found in `test_data_df`:", paste(missing_targets, collapse=", ")))
  }
  test_x <- as.matrix(test_data_df[, actual_input_features, drop = FALSE])
  test_y <- as.matrix(test_data_df[, actual_target_features, drop = FALSE])
  message(paste("Prepared test_x (", nrow(test_x), "x", ncol(test_x), ") and test_y (", nrow(test_y), "x", ncol(test_y), ").", sep=""))

  # --- 7. Calculate baseline performance ---
  message("Calculating baseline performance...")
  baseline_predictions <- stats::predict(model, test_x) #baseline_predictions <- stats::predict(model, test_x)
  baseline_performance <- metric_function(test_y, baseline_predictions)
  message(paste("Baseline performance:", round(baseline_performance, 4)))

  # --- 8. Initialize importances ---
  feature_importances_raw <- vector("list", length(actual_input_features))
  names(feature_importances_raw) <- actual_input_features

  # --- 9. Permutation loop ---
  message("Starting permutation importance calculation...")
  for (j in seq_along(actual_input_features)) {
    current_feature_name <- actual_input_features[j]
    message(paste("  Permuting feature:", current_feature_name, "(", j, "/", length(actual_input_features), ")"))
    permuted_performances_for_feature <- numeric(n_permutations)
    for (i in 1:n_permutations) {
      test_x_permuted <- test_x
      test_x_permuted[, j] <- sample(test_x_permuted[, j])
      permuted_predictions <- as.matrix(stats::predict(model, test_x_permuted))#permuted_predictions <- stats::predict(model, test_x_permuted)
      permuted_performances_for_feature[i] <- metric_function(test_y, permuted_predictions)
    }
    avg_permuted_performance <- mean(permuted_performances_for_feature, na.rm = TRUE)

    if (higher_is_better) {
      feature_importances_raw[[current_feature_name]] <- baseline_performance - avg_permuted_performance
    } else {
      feature_importances_raw[[current_feature_name]] <- avg_permuted_performance - baseline_performance
    }
  }
  message("Permutation importance calculation complete.")

  final_importances_vec <- unlist(feature_importances_raw)
  sorted_indices <- order(final_importances_vec, decreasing = TRUE, na.last = TRUE)
  results_df <- data.frame(Feature = names(final_importances_vec)[sorted_indices],
                           Importance = final_importances_vec[sorted_indices],
                           row.names = NULL)

  # --- 10. Plotting (Enhanced for Publication) ---
  message("Generating plot...")
  plot_df <- results_df

  # Apply custom labels if provided
  if (!is.null(feature_labels)) {
    if (!is.character(feature_labels) || is.null(names(feature_labels))) {
      warning("`feature_labels` should be a named character vector. Ignoring.")
    } else {
      matched_indices <- match(plot_df$Feature, names(feature_labels))
      plot_df$Feature[!is.na(matched_indices)] <- feature_labels[stats::na.omit(matched_indices)]
    }
  }

  fill_color <- switch(tolower(bar_color), "orange" = "#E69F00", "grey" = "#666666", bar_color)
  if (is.null(fill_color)) {
    warning(paste("`bar_color` '", bar_color, "' not recognized. Defaulting to grey.", sep=""))
    fill_color <- "#666666"
  }

  plot_df$Feature <- factor(plot_df$Feature, levels = rev(plot_df$Feature))

  p <- ggplot2::ggplot(plot_df, ggplot2::aes(x = .data$Feature, y = .data$Importance)) +
    ggplot2::geom_bar(stat = "identity", fill = fill_color, width = 0.7, na.rm = TRUE) +
    ggplot2::coord_flip() +
    ggplot2::labs(x = NULL, y = "Importance (Change in Performance)") +
    ggplot2::theme_classic(base_size = 10) +
    ggplot2::theme(
      plot.title = ggplot2::element_text(hjust = 0.5, face = "bold", size = ggplot2::rel(1.2)),
      axis.title.x = ggplot2::element_text(size = ggplot2::rel(1), margin = ggplot2::margin(t = 10)),
      axis.text = ggplot2::element_text(color = "black"),
      panel.grid.major.x = ggplot2::element_line(color = "grey90", linetype = "dotted"),
      plot.margin = ggplot2::margin(10, 10, 10, 10)
    )

  if (!is.null(plot_filename)) {
    if (!dir.exists(plot_save_path)) {
      message(paste("Creating directory:", plot_save_path))
      dir.create(plot_save_path, recursive = TRUE)
    }
    full_plot_path <- file.path(plot_save_path, plot_filename)
    ggplot2::ggsave(
      filename = full_plot_path, plot = p,
      width = plot_width, height = plot_height, units = plot_units, dpi = 300
    )
    message(paste("Plot saved to:", full_plot_path))
  }

  # --- 11. Return Results ---
  return(invisible(list(
    results = results_df,
    plot = p
  )))
}



#' @title Analyze and Plot Feature Value Sensitivity for a Keras Model
#'
#' @description Performs two types of sensitivity analysis for a trained Keras
#'   model to explore its response to variations in its most important input
#'   features. It generates and saves two plots: a "range-response" plot and an
#'   "error effect" (percentage change) plot.
#'
#' @details This function is a core component of the sensitivity analysis
#'   framework.
#'   1.  **Range-Response Analysis:** Varies each top feature across its full
#'       observed range (min to max) in the test data, while holding other
#'       features at their baseline (mean) values. It plots the direct model
#'       predictions for each target variable, showing the learned functional
#'       relationship. The x-axis is normalized to [0,1] for comparability.
#'   2.  **Error Effect Analysis:** Varies each top numeric feature by fixed
#'       percentages (e.g., +/- 10%, +/- 20%) from its mean value. It plots the
#'       resulting percentage change in the model's predictions, simulating the
#'       impact of measurement errors or small shifts in input data.
#'
#' @section Handling Custom Loss Functions:
#'   If the Keras model was trained with a custom loss function, this function
#'   can load it correctly, provided the loss function follows the structure of
#'   a weighted sum of KL divergence and Mean Absolute Error. To enable this,
#'   the `custom_loss_alpha` parameter must be provided with the same alpha
#'   value that was used during training.
#'
#' @section Python Backend Setup:
#' This function requires a working Python environment with TensorFlow installed.
#' It is designed to work with either the `keras` or `keras3` R package.
#'
#' @param model_path A string specifying the full path to the saved Keras model
#'   in the `.keras` directory format.
#' @param model_data_path A string specifying the full path to the `.RData` file
#'   containing the data object.
#' @param model_data_name A string specifying the name of the R object within the
#'   `.RData` file. This object must contain `test_data`, `input_features`, and `target_features`.
#' @param custom_loss_alpha An optional numeric value. If the model was trained with the custom
#'   combined KLD+MAE loss, provide the alpha weight used during training here.
#'   Defaults to `NULL`, assuming a standard loss function.
#' @param importance_results A data frame with a 'Feature' column, typically the
#'   output from `permutation_feature_importance()`, used to select top features.
#' @param top_n_features An integer specifying the number of top features from
#'   `importance_results` to analyze. Defaults to 5.
#' @param target_features An optional character vector of target feature names.
#'   If `NULL` (the default), the function retrieves them from `loaded_data_object$target_features`.
#' @param features_to_exclude An optional character vector of target features to
#'   exclude from the analysis and plots. Defaults to `NULL`.
#' @param target_labels An optional named character vector to provide user-friendly
#'   labels for target variables in plots. The names must correspond to the raw
#'   target feature names (e.g., `c("stems.ha_dbhclass10" = "DBH: (8, 11.5] cm")`).
#'   If `NULL`, raw feature names are used. Defaults to `NULL`.
#' @param n_steps_per_feature An integer specifying the number of steps for the
#'   range-response analysis. Defaults to 20.
#' @param percent_changes A numeric vector of relative changes for the error
#'   effect analysis (e.g., c(-0.2, -0.1, 0.1, 0.2)). Defaults to `c(-0.20, -0.10, 0.10, 0.20)`.
#' @param plot_filename_base An optional string used as the base for output plot
#'   filenames. Suffixes ("_range_response.pdf", "_error_effect.pdf") are appended.
#'   If `NULL`, plots are not saved to disk. Defaults to `NULL`.
#' @param plot_save_path A string for the directory path where plots will be saved.
#'   Required if `plot_filename_base` is not `NULL`.
#' @param line_color_palette A string specifying the color palette. Can be a
#'   `viridis` option, an `RColorBrewer` palette, a single color, or a vector
#'   of hex codes. Defaults to "turbo".
#' @param plot_width The width of the saved plots. Defaults to 17.
#' @param plot_height The height of the saved plots. Defaults to 20.
#' @param plot_units A string specifying the units for plot dimensions ("cm", "in").
#'   Defaults to "cm".
#' @param seed An optional integer to set the random seed. Defaults to `NULL`.
#'
#' @return An invisible list containing:
#'   \item{range_sensitivity_data}{Data frame from the range-response analysis.}
#'   \item{percent_change_data}{Data frame from the error effect analysis.}
#'   \item{range_plot}{The ggplot object for the range-response plot.}
#'   \item{percent_change_plot}{The ggplot object for the error effect plot.}
#'
#' @importFrom dplyr select all_of bind_rows mutate case_when mutate_all
#' @importFrom magrittr %>%
#' @importFrom tidyr pivot_longer
#' @importFrom ggplot2 ggplot aes geom_line geom_point facet_wrap labs theme_classic theme element_text rel margin guide_legend scale_shape_manual scale_x_continuous guides geom_bar position_dodge element_rect element_line element_blank unit ggsave scale_fill_manual scale_color_manual
#' @importFrom stats setNames predict
#' @importFrom viridis scale_fill_viridis scale_color_viridis
#' @importFrom RColorBrewer brewer.pal brewer.pal.info
#' @importFrom rlang .data
#' @importFrom utils head
#'
#' @examples
#' \dontrun{
#' # Needs keras3 (or keras) with a working Python backend.
#'
#' # Path to the example Keras model
#' model_path <- system.file("extdata", "deepReveal_example_model.keras", package = "deepReveal")
#'
#' # Create a temporary data file path
#' data("deepReveal_example_data")
#' temp_data_path <- file.path(tempdir(), "model_data.RData")
#' save(deepReveal_example_data, file = temp_data_path)
#'
#' # Feature ranking from permutation_feature_importance()
#' pfi_results <- permutation_feature_importance(
#'   model_path = model_path,
#'   model_data_name = "deepReveal_example_data",
#'   model_data_path = temp_data_path,
#'   input_feature_set = "full.inputs",
#'   metric_function = kl_divergence_metric,
#'   n_permutations = 2,
#'   seed = 123
#' )$results
#'
#' # Define custom labels for a more readable plot legend
#' custom_labels <- c("stems.ha_dbhclass10" = "DBH: (8, 11.5] cm",
#'                    "stems.ha_dbhclass27" = "DBH: (25, 30] cm",
#'                    "stems.ha_dbhclass42" = "DBH: (40, 45] cm")
#'
#' sensitivity_output <- feature_value_sensitivity(
#'   model_path = model_path,
#'   model_data_name = "deepReveal_example_data",
#'   model_data_path = temp_data_path,
#'   custom_loss_alpha = 0.1, # Example for a model with a custom loss
#'   importance_results = pfi_results,
#'   top_n_features = 4,
#'   target_labels = custom_labels,
#'   features_to_exclude = "stems.ha_dbhclass52", # e.g. the open top class
#'   plot_filename_base = "feature_sensitivity_example",
#'   plot_save_path = tempdir(),
#'   seed = 123
#' )
#'
#' # The plot objects are returned and can be displayed
#' print(sensitivity_output$range_plot)
#' print(sensitivity_output$percent_change_plot)
#' }
#' @export
feature_value_sensitivity <- function(model_path,
                                      model_data_path,
                                      model_data_name,
                                      custom_loss_alpha = NULL, # MODIFIED: Added parameter
                                      importance_results,
                                      top_n_features = 5,
                                      target_features = NULL,
                                      features_to_exclude = NULL,
                                      target_labels = NULL,
                                      n_steps_per_feature = 20,
                                      percent_changes = c(-0.20, -0.10, 0.10, 0.20),
                                      plot_filename_base = NULL,
                                      plot_save_path = NULL,
                                      line_color_palette = "turbo",
                                      plot_width = 17,
                                      plot_height = 20,
                                      plot_units = "cm",
                                      seed = NULL) {

  # --- 0. Argument validation and Setup ---
  if (!is.data.frame(importance_results) || !"Feature" %in% colnames(importance_results)) stop("`importance_results` must be a data frame with a 'Feature' column.")
  if (!is.null(plot_filename_base) && is.null(plot_save_path)) stop("`plot_save_path` must be provided when `plot_filename_base` is specified.")
  pkg_needed <- c("ggplot2", "dplyr", "tidyr", "stringr")
  for (pkg in pkg_needed) if (!requireNamespace(pkg, quietly = TRUE)) stop(paste("Package '", pkg, "' is needed."), call. = FALSE)
  if (!is.null(seed)) set.seed(seed)

  # --- 1. Load Model (CMD Check Safe) ---
  message(paste("Loading model from:", model_path))
  if (!file.exists(model_path)) stop(paste("Model file not found at:", model_path))

  model <- NULL

  load_model_func <- NULL
  if (requireNamespace("keras3", quietly = TRUE)) {
    message("Using 'keras3' package to load model.")
    load_model_func <- get("load_model", asNamespace("keras3"))
    loss_kl_divergence <- get("loss_kl_divergence", asNamespace("keras3"))
    loss_mean_absolute_error <- get("loss_mean_absolute_error", asNamespace("keras3"))
  } else if (requireNamespace("keras", quietly = TRUE)) {
    message("Using 'keras' package as a fallback to load model.")
    load_model_func <- get("load_model", asNamespace("keras"))
    loss_kl_divergence <- get("loss_kullback_leibler_divergence", asNamespace("keras"))
    loss_mean_absolute_error <- get("loss_mean_absolute_error", asNamespace("keras"))
  } else {
    stop("Neither 'keras3' nor 'keras' package is available to load the model.")
  }

  tryCatch({
    if (!is.null(custom_loss_alpha)) {
      message("Defining custom loss function for model loading...")
      loss_combined_kld_mae <- function(y_true, y_pred) {
        kld_loss <- loss_kl_divergence(y_true, y_pred)
        mae_loss <- loss_mean_absolute_error(y_true, y_pred)
        (custom_loss_alpha * kld_loss) + ((1 - custom_loss_alpha) * mae_loss)
      }
      model <- load_model_func(
        model_path,
        custom_objects = c("custom_loss" = loss_combined_kld_mae)
      )
    } else {
      model <- load_model_func(model_path)
    }
    message("Model loaded successfully.")
  }, error = function(e) {
    stop(paste("Failed to load model. Error:", e$message))
  })
  if (is.null(model)) stop("Model could not be loaded.")


  # --- 2. Load and Prepare Data ---
  message(paste("Loading data from:", model_data_path))
  data_env <- new.env(); load(model_data_path, envir = data_env)
  loaded_data_object <- data_env[[model_data_name]]
  test_data_df <- loaded_data_object$test_data
  actual_input_features <- loaded_data_object$input_features
  if(is.null(actual_input_features)) stop("`input_features` not found in the loaded data object.")

  # --- 3. Determine and Filter Target Features ---
  all_target_features <- target_features
  if (is.null(all_target_features)) {
    all_target_features <- loaded_data_object$target_features
    if(is.null(all_target_features)) stop("`target_features` not provided and not found in the loaded data object.")
  }

  if (!is.null(features_to_exclude)) {
    original_count <- length(all_target_features)
    all_target_features <- all_target_features[!all_target_features %in% features_to_exclude]
    message(paste("Excluded", original_count - length(all_target_features), "features based on `features_to_exclude`."))
  }
  if (length(all_target_features) == 0) stop("No target features remaining to analyze.")


  # --- 4. Select Top N Features for Analysis ---
  features_to_analyze <- head(importance_results$Feature, top_n_features)
  message(paste("Selected top", length(features_to_analyze), "features:", paste(features_to_analyze, collapse=", ")))

  # --- 5. Baseline Instance and Predictions ---
  baseline_instance_list <- sapply(test_data_df[, actual_input_features, drop=FALSE], function(col) if(is.numeric(col)) mean(col, na.rm=TRUE) else col[1], simplify=FALSE)
  baseline_instance_df <- as.data.frame(baseline_instance_list)[, actual_input_features, drop=FALSE]
  baseline_predictions_matrix <- stats::predict(model, as.matrix(baseline_instance_df))
  colnames(baseline_predictions_matrix) <- loaded_data_object$target_features
  baseline_predictions_df <- as.data.frame(baseline_predictions_matrix)[, all_target_features, drop=FALSE]

  # --- 6. Perform Range-Based Sensitivity Analysis ---
  message("Starting range-based sensitivity analysis...")
  all_range_data_list <- list()
  for (feature in features_to_analyze) {
    if (!is.numeric(test_data_df[[feature]])) {
      warning(paste("Feature '", feature,"' not numeric. Skipping range sensitivity.")); next
    }
    min_val <- min(test_data_df[[feature]], na.rm=TRUE); max_val <- max(test_data_df[[feature]], na.rm=TRUE)
    val_seq <- seq(min_val, max_val, length.out=n_steps_per_feature)
    temp_data <- lapply(val_seq, function(v) {
      instance <- baseline_instance_df; instance[[feature]] <- v
      preds_matrix <- stats::predict(model, as.matrix(instance))
      colnames(preds_matrix) <- loaded_data_object$target_features
      preds_df <- as.data.frame(preds_matrix)[, all_target_features, drop=FALSE]
      preds_df$Varied_Feature <- feature
      preds_df$Varied_Feature_Value <- v
      preds_df$Varied_Feature_Value_Normalized <- if(max_val == min_val) 0.5 else (v - min_val) / (max_val - min_val)
      return(preds_df)
    })
    all_range_data_list[[feature]] <- dplyr::bind_rows(temp_data)
  }
  final_range_df <- dplyr::bind_rows(all_range_data_list)

  # --- 7. Perform Percentage-Change Sensitivity Analysis ---
  message("Starting percentage-change sensitivity analysis...")
  all_percent_change_list <- list()
  for (feature in features_to_analyze) {
    if (!is.numeric(test_data_df[[feature]])) {
      warning(paste("Feature '", feature,"' not numeric. Skipping % change sensitivity.")); next
    }
    mean_val <- baseline_instance_df[[feature]]
    temp_data <- lapply(percent_changes, function(pc) {
      instance <- baseline_instance_df; instance[[feature]] <- mean_val * (1 + pc)
      preds_matrix <- stats::predict(model, as.matrix(instance))
      colnames(preds_matrix) <- loaded_data_object$target_features
      preds_df <- as.data.frame(preds_matrix)[, all_target_features, drop=FALSE]
      baseline_no_zero <- dplyr::mutate_all(baseline_predictions_df, ~ifelse(abs(.) < 1e-9, NA_real_, .))
      percent_change_preds <- (preds_df - baseline_predictions_df) / baseline_no_zero * 100
      percent_change_preds$Varied_Feature <- feature
      percent_change_preds$Percent_Change_Input <- pc * 100
      return(percent_change_preds)
    })
    all_percent_change_list[[feature]] <- dplyr::bind_rows(temp_data)
  }
  final_percent_change_df <- dplyr::bind_rows(all_percent_change_list)

  # --- 8. Prepare Plotting Labels ---
  if (!is.null(target_labels) && is.character(target_labels) && !is.null(names(target_labels))) {
    plot_labels <- target_labels[names(target_labels) %in% all_target_features]
  } else {
    plot_labels <- stats::setNames(all_target_features, all_target_features)
  }
  sorted_plot_labels <- plot_labels[order(names(plot_labels))]

  # --- 9. Plotting Helpers ---
  apply_color_scale_to_plot <- function(p, num_colors, palette, is_fill = FALSE) {
    scale_func <- if (is_fill) ggplot2::scale_fill_manual else ggplot2::scale_color_manual
    viridis_func <- if (is_fill) viridis::scale_fill_viridis else viridis::scale_color_viridis

    if (palette %in% c("viridis", "plasma", "turbo", "magma", "inferno", "cividis")) {
      p <- p + viridis_func(discrete = TRUE, option = palette, name = "Target Variable", labels = sorted_plot_labels)
    } else if (suppressWarnings(palette %in% rownames(RColorBrewer::brewer.pal.info))) {
      colors <- RColorBrewer::brewer.pal(n = num_colors, name = palette)
      p <- p + scale_func(values = colors, name = "Target Variable", labels = sorted_plot_labels)
    } else { # Assume it's a hex code or single color name
      p <- p + scale_func(values = rep(palette, num_colors), name = "Target Variable", labels = sorted_plot_labels)
    }
    return(p)
  }

  # --- 10. Generate Plots ---
  # Range-Response Plot
  range_plot_data <- final_range_df %>%
    tidyr::pivot_longer(cols = all_of(all_target_features), names_to = "Target_Variable", values_to = "Predicted_Value") %>%
    dplyr::mutate(
      Target_Variable_Formatted = factor(.data$Target_Variable, levels = names(sorted_plot_labels), labels = sorted_plot_labels),
      Varied_Feature = factor(.data$Varied_Feature, levels = features_to_analyze)
    )

  num_targets <- length(sorted_plot_labels)
  shape_vals <- rep(c(16,17,15,3,7,8,18,1:2,4:6), length.out = num_targets)

  range_plot <- ggplot2::ggplot(range_plot_data, ggplot2::aes(x=.data$Varied_Feature_Value_Normalized, y=.data$Predicted_Value, group=.data$Target_Variable_Formatted, color=.data$Target_Variable_Formatted, shape=.data$Target_Variable_Formatted)) +
    ggplot2::geom_line(linewidth=0.5) + ggplot2::geom_point(size=2, alpha=0.8) +
    ggplot2::facet_wrap(~.data$Varied_Feature, scales="free_y") +
    ggplot2::labs(x="Normalized Feature Value (0 = Min, 1 = Max)", y="Predicted Target Value", color="Target Variable", shape="Target Variable") +
    ggplot2::theme_classic(base_size=10) +
    ggplot2::theme(legend.position="bottom") +
    ggplot2::scale_shape_manual(values=shape_vals, name="Target Variable", labels = sorted_plot_labels)
  range_plot <- apply_color_scale_to_plot(range_plot, num_targets, line_color_palette, is_fill = FALSE)

  # Percent-Change Plot
  percent_plot_data <- final_percent_change_df %>%
    tidyr::pivot_longer(cols = all_of(all_target_features), names_to = "Target_Variable", values_to = "Percent_Change_Prediction") %>%
    dplyr::mutate(
      Target_Variable_Formatted = factor(.data$Target_Variable, levels = names(sorted_plot_labels), labels = sorted_plot_labels),
      Varied_Feature = factor(.data$Varied_Feature, levels = features_to_analyze),
      Percent_Change_Input_Factor = factor(paste0(.data$Percent_Change_Input, "%"), levels = paste0(sort(unique(.data$Percent_Change_Input)), "%"))
    )

  percent_change_plot <- ggplot2::ggplot(percent_plot_data, ggplot2::aes(x=.data$Target_Variable_Formatted, y=.data$Percent_Change_Prediction, fill=.data$Percent_Change_Input_Factor)) +
    ggplot2::geom_bar(stat="identity", position=ggplot2::position_dodge(width=0.9)) +
    ggplot2::facet_wrap(~.data$Varied_Feature, scales="free_y") +
    ggplot2::labs(x="Target Variable", y="% Change in Prediction", fill="Input Change") +
    ggplot2::theme_classic(base_size=10) +
    ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 45, hjust = 1), legend.position = "bottom")

  # --- 11. Save plots if requested ---
  if(!is.null(plot_filename_base)) {
    if (!dir.exists(plot_save_path)) {
      message(paste("Creating directory:", plot_save_path))
      dir.create(plot_save_path, recursive = TRUE)
    }
    full_range_path <- file.path(plot_save_path, paste0(plot_filename_base, "_range_response.pdf"))
    ggplot2::ggsave(full_range_path, range_plot, width = plot_width, height = plot_height, units = plot_units)
    message(paste("Range sensitivity plot saved to:", full_range_path))

    full_percent_path <- file.path(plot_save_path, paste0(plot_filename_base, "_error_effect.pdf"))
    ggplot2::ggsave(full_percent_path, percent_change_plot, width = plot_width, height = plot_height, units = plot_units)
    message(paste("Percent change plot saved to:", full_percent_path))
  }

  # --- 12. Return Results ---
  return(invisible(list(
    range_sensitivity_data = final_range_df,
    percent_change_data = final_percent_change_df,
    range_plot = range_plot,
    percent_change_plot = percent_change_plot
  )))
}


#' @title Run and Evaluate Neural Network Training for Multiple Feature Sets
#'
#' @description This function serves as a sensitivity analysis tool to evaluate
#'   model performance across different subsets of input features. It iterates
#'   through a provided list of feature sets, retrains a neural network for
#'   each, and saves the results.
#'
#' @details The function systematically trains a new model for each feature set
#'   using a consistent neural network architecture and hyperparameters, as
#'   defined in the `nn_config`. It extracts key performance indicators like the
#'   minimum validation loss and saves predictions for later analysis. Optionally,
#'   the fully trained Keras model for each feature set can be saved to disk.
#'
#' @section Python Backend Setup:
#'   This function orchestrates the training of Keras models and therefore
#'   requires a working Python environment with TensorFlow installed. It is
#'   designed to work with either the `keras` or `keras3` R package.
#'
#' @param model_data_path A string specifying the full path to the main `.RData`
#'   file.
#' @param model_data_name A string specifying the name of the R object within the
#'   `.RData` file (e.g., "model_data"). This object must contain `train_data`,
#'   `val_data`, `test_data`, `input_features`, and `target_features`.
#' @param feature_sets_list A named list where each element is a character vector
#'   representing a subset of input feature names to be used for training.
#' @param nn_config A list of parameters to be passed to the
#'   `compile_fit_predict_nn_func`. This list must contain either an `architecture`
#'   string (e.g., "manuscript_model_v3") OR a `build_model_func` function. It
#'   should also include `build_params`, `fit_params`, `loss`, etc.
#' @param compile_fit_predict_nn_func The user-provided function that handles the
#'   entire NN training and prediction workflow, typically `deepReveal::compile_fit_predict_nn`.
#' @param stand_id_col A string specifying the name of the column in the data
#'   splits that contains the unique stand identifier. Defaults to "inventory_id".
#' @param base_model_name_prefix A string prefix used for internal model naming
#'   and for the filenames of saved models. Defaults to "fs_sensitivity_model_".
#' @param output_rdata_path A string specifying the full path where the main
#'   results list will be saved as an `.RData` file.
#' @param save_trained_models_path An optional string specifying a directory path.
#'   If provided, the trained Keras model for each feature set will be saved in
#'   `.keras` format in this directory. Defaults to `NULL`.
#' @param feature_set_model_data_save_path An optional string specifying a
#'   directory path. If provided, an `.RData` file containing the specific data
#'   configuration for each feature set will be saved here. Defaults to `NULL`.
#'
#' @return The path to the saved `output_rdata_path` file, invisibly.
#'
#' @examples
#' \dontrun{
#' # Needs keras3 (or keras) with a working Python backend; trains one
#' # network per feature set.
#' data("deepReveal_example_data")
#' temp_data_path <- file.path(tempdir(), "model_data_for_fs_sens.RData")
#' save(deepReveal_example_data, file = temp_data_path)
#'
#' # 1. Define feature sets to test (e.g., from PFI results)
#' feature_sets <- list(
#'   Top2 = c("stem_number.ha_raw", "basal_area.m2.ha_raw"),
#'   Top4 = c("stem_number.ha_raw", "basal_area.m2.ha_raw", "hmax.m",
#'            "conifer_share.prct")
#' )
#'
#' # 2. Define the neural network configuration using the built-in model
#' nn_configuration <- list(
#'   architecture = "manuscript_model_v3",
#'   build_params = list(lambda1 = 1e-5, lambda2 = 1e-5, activation = "relu"),
#'   fit_params = list(epochs = 50, batch_size = 2),
#'   loss = "kl_divergence",
#'   seed = 42
#' )
#'
#' # 3. Run the feature set sensitivity training
#' run_feature_set_sensitivity_training(
#'   model_data_name = "deepReveal_example_data",
#'   model_data_path = temp_data_path,
#'   feature_sets_list = feature_sets,
#'   nn_config = nn_configuration,
#'   output_rdata_path = file.path(tempdir(), "fs_sensitivity_results.RData"),
#'   save_trained_models_path = file.path(tempdir(), "fs_models"),
#'   compile_fit_predict_nn_func = deepReveal::compile_fit_predict_nn
#' )
#' }
#' @export
run_feature_set_sensitivity_training <- function(model_data_path,
                                                 model_data_name,
                                                 feature_sets_list,
                                                 nn_config,
                                                 compile_fit_predict_nn_func,
                                                 stand_id_col = "inventory_id",
                                                 base_model_name_prefix = "fs_sensitivity_model_",
                                                 output_rdata_path,
                                                 save_trained_models_path = NULL,
                                                 feature_set_model_data_save_path = NULL) {

  # --- 0. Argument Validation ---
  if (!is.list(feature_sets_list) || is.null(names(feature_sets_list))) stop("`feature_sets_list` must be a named list.")
  if (!is.function(compile_fit_predict_nn_func)) stop("`compile_fit_predict_nn_func` must be a function.")

  if (!dir.exists(dirname(output_rdata_path))) {
    dir.create(dirname(output_rdata_path), recursive = TRUE)
  }
  if (!is.null(save_trained_models_path) && !dir.exists(save_trained_models_path)) {
    dir.create(save_trained_models_path, recursive = TRUE)
  }
  if (!is.null(feature_set_model_data_save_path) && !dir.exists(feature_set_model_data_save_path)) {
    dir.create(feature_set_model_data_save_path, recursive = TRUE)
  }

  # --- 1. Load Main Data Object ---
  message(paste("Loading main data from:", model_data_path))
  data_env <- new.env(); load(model_data_path, envir = data_env)
  main_model_data <- data_env[[model_data_name]]

  for(split_name in c("train_data", "val_data", "test_data")){
    if(is.null(main_model_data[[split_name]])) stop(paste("`main_model_data` missing", split_name))
    if (!stand_id_col %in% colnames(main_model_data[[split_name]])) {
      stop(paste0("`main_model_data$", split_name, "` must contain the stand ID column: '", stand_id_col, "'"))
    }
  }

  # --- 2. Loop Through Feature Sets ---
  all_results_list <- list()

  for (set_name in names(feature_sets_list)) {
    current_input_features <- feature_sets_list[[set_name]]
    message(paste("\nProcessing feature set:", set_name))

    cols_for_nn <- c(current_input_features, main_model_data$target_features)
    current_train_df <- main_model_data$train_data[, cols_for_nn, drop = FALSE]
    current_val_df <- main_model_data$val_data[, cols_for_nn, drop = FALSE]
    current_test_df <- main_model_data$test_data[, cols_for_nn, drop = FALSE]

    nn_args <- c(
      list(
        train_data = current_train_df, validation_data = current_val_df,
        test_data = current_test_df, input_features = current_input_features,
        target_features = main_model_data$target_features
      ),
      nn_config
    )

    nn_output <- tryCatch({
      do.call(compile_fit_predict_nn_func, nn_args)
    }, error = function(e) {
      warning(paste("Error training NN for set '", set_name, "': ", e$message), call. = FALSE)
      return(NULL)
    })

    if (is.null(nn_output)) next

    # --- 3. Process and Store Results ---
    true_values_df <- as.data.frame(main_model_data$test_data[, main_model_data$target_features, drop = FALSE])
    inventory_ids_for_set <- main_model_data$test_data[[stand_id_col]]
    predicted_values_df <- nn_output$predictions

    min_val_loss <- NA_real_
    if (!is.null(nn_output$history$metrics$val_loss)) {
      min_val_loss <- min(nn_output$history$metrics$val_loss, na.rm = TRUE)
    }

    if (!is.null(save_trained_models_path) && !is.null(nn_output$model)) {
      sane_set_name <- gsub("[^A-Za-z0-9_.-]", "_", set_name)
      model_filename <- paste0(base_model_name_prefix, sane_set_name, "_model.keras")
      model_save_path <- file.path(save_trained_models_path, model_filename)

      save_model_func <- NULL
      if (requireNamespace("keras3", quietly = TRUE)) {
        save_model_func <- get("save_model", asNamespace("keras3"))
      } else if (requireNamespace("keras", quietly = TRUE)) {
        save_model_func <- get("save_model", asNamespace("keras"))
      }

      if(!is.null(save_model_func)){
        tryCatch({
          save_model_func(nn_output$model, filepath = model_save_path)
          message(paste("Saved trained model for set '", set_name, "' to: ", model_save_path))
        }, error = function(e){
          warning(paste("Failed to save model: ", e$message), call. = FALSE)
        })
      } else {
        warning("Could not save model: neither 'keras3' nor 'keras' is available.", call. = FALSE)
      }
    }

    all_results_list[[set_name]] <- list(
      feature_set_name = set_name, inventory_ids = inventory_ids_for_set,
      true_values = true_values_df, predicted_values = predicted_values_df,
      input_features_used = current_input_features,
      min_val_loss = min_val_loss
    )
    message(paste("Completed processing for feature set:", set_name))
  }

  # --- 4. Save Aggregated Results ---
  message(paste("\nSaving all feature set sensitivity training results to:", output_rdata_path))
  save(all_results_list, file = output_rdata_path)

  return(invisible(output_rdata_path))
}


#' @title Plot a Heatmap of Minimum Validation Loss Across Feature Sets
#'
#' @description This function loads the results from
#'   `run_feature_set_sensitivity_training` and generates a heatmap to visualize
#'   the minimum validation loss (`min_val_loss`) achieved by models trained
#'   with different feature sets.
#'
#' @details The heatmap organizes feature sets (columns) from best-performing
#'   (lowest average validation loss) to worst-performing. The input features
#'   (rows) are ordered by their global importance. Each colored tile indicates
#'   that a feature was part of a given set, with the color intensity representing
#'   the validation loss. The function can also annotate the `min_val_loss` value
#'   for each feature set's column.
#'
#' @param sensitivity_results_rdata_path A string specifying the full path to the
#'   `.RData` file created by `run_feature_set_sensitivity_training`.
#' @param importance_results A data frame with 'Feature' and 'Importance' columns,
#'   used to order the features on the y-axis of the heatmap.
#' @param plot_filename An optional string for the desired filename of the output
#'   plot. If `NULL`, the plot is not saved to disk. Defaults to `NULL`.
#' @param plot_save_path A string for the directory path where the plot will be
#'   saved. Required if `plot_filename` is provided.
#' @param heatmap_color_palette A string specifying the color palette for the
#'   heatmap fill. See `ggplot2` documentation for options. Defaults to "turbo".
#' @param plot_title An optional main title for the plot. Defaults to `NULL`.
#' @param x_axis_label A string for the x-axis title. Defaults to a descriptive
#'   label about feature set ordering.
#' @param y_axis_label A string for the y-axis title. Defaults to a descriptive
#'   label about feature importance ordering.
#' @param legend_title A string for the legend title. Defaults to "Min. Validation Loss".
#' @param show_annotation A logical value indicating whether to display the
#'   minimum validation loss value as text on the heatmap. Defaults to `TRUE`.
#' @param plot_width The width of the saved plot. Defaults to 17.
#' @param plot_height The height of the saved plot. If `NULL` (default), the height
#'   is calculated automatically based on the number of features.
#' @param plot_units A string specifying the units for plot dimensions ("cm", "in").
#'   Defaults to "cm".
#'
#' @return An invisible list containing:
#'   \item{plot_data}{The data frame used for plotting.}
#'   \item{plot}{The ggplot object for the heatmap, which can be further customized.}
#'
#' @importFrom dplyr bind_rows group_by summarise arrange desc pull filter mutate first
#' @importFrom ggplot2 ggplot aes geom_tile geom_text labs theme_minimal theme element_blank element_text rel element_rect margin scale_fill_gradient2 scale_fill_gradient guide_colorbar scale_fill_distiller ggsave
#' @importFrom viridis scale_fill_viridis
#' @importFrom RColorBrewer brewer.pal.info
#' @importFrom rlang .data
#'
#' @examples
#' # Toy results file with made-up validation losses. In practice this file is
#' # written by run_feature_set_sensitivity_training() and the importance
#' # ranking comes from permutation_feature_importance().
#' all_results_list <- list(
#'   Top2 = list(input_features_used = c("stem_number.ha_raw", "basal_area.m2.ha_raw"),
#'               min_val_loss = 0.12),
#'   Top3 = list(input_features_used = c("stem_number.ha_raw", "basal_area.m2.ha_raw",
#'                                       "hmax.m"),
#'               min_val_loss = 0.10)
#' )
#' results_path <- file.path(tempdir(), "fs_results_toy.RData")
#' save(all_results_list, file = results_path)
#'
#' importance <- data.frame(
#'   Feature = c("stem_number.ha_raw", "basal_area.m2.ha_raw", "hmax.m"),
#'   Importance = c(0.30, 0.20, 0.05)
#' )
#' heatmap_output <- plot_feature_set_val_loss_heatmap(
#'   sensitivity_results_rdata_path = results_path,
#'   importance_results = importance
#' )
#' heatmap_output$plot_data
#'
#' @export
plot_feature_set_val_loss_heatmap <- function(sensitivity_results_rdata_path,
                                              importance_results,
                                              plot_filename = NULL,
                                              plot_save_path = NULL,
                                              heatmap_color_palette = "turbo",
                                              plot_title = NULL,
                                              x_axis_label = "Feature Set (Ordered by Avg. Min Validation Loss)",
                                              y_axis_label = "Input Feature (Ordered by Permutation Importance)",
                                              legend_title = "Min. Validation Loss",
                                              show_annotation = TRUE,
                                              plot_width = 17,
                                              plot_height = NULL,
                                              plot_units = "cm") {

  # --- 0. Argument Validation ---
  if (!file.exists(sensitivity_results_rdata_path)) stop("Sensitivity results file not found.")
  if (!is.data.frame(importance_results) || !all(c("Feature", "Importance") %in% colnames(importance_results))) stop("`importance_results` must have 'Feature' and 'Importance' columns.")
  if (!is.null(plot_filename) && is.null(plot_save_path)) stop("`plot_save_path` must be provided with `plot_filename`.")

  # --- 1. Load Sensitivity Results ---
  message(paste("Loading sensitivity results from:", sensitivity_results_rdata_path))
  load_env <- new.env(); load(sensitivity_results_rdata_path, envir = load_env)
  all_results_list <- load_env$all_results_list

  # --- 2. Prepare Data for Heatmap ---
  plot_data_list <- lapply(names(all_results_list), function(set_name) {
    res <- all_results_list[[set_name]]
    if(is.null(res$input_features_used)) return(NULL)
    data.frame(Feature_Set=set_name, Input_Feature=res$input_features_used, Min_Val_Loss=res$min_val_loss)
  })
  plot_data <- dplyr::bind_rows(plot_data_list)
  plot_data <- plot_data[!is.na(plot_data$Min_Val_Loss), ]

  avg_loss_per_set <- plot_data %>%
    dplyr::group_by(.data$Feature_Set) %>%
    dplyr::summarise(Avg_Min_Val_Loss = mean(.data$Min_Val_Loss, na.rm = TRUE)) %>%
    dplyr::arrange(.data$Avg_Min_Val_Loss)
  plot_data$Feature_Set <- factor(plot_data$Feature_Set, levels = avg_loss_per_set$Feature_Set)

  ordered_features <- importance_results %>% dplyr::arrange(dplyr::desc(.data$Importance)) %>% dplyr::pull(.data$Feature)
  plot_data$Input_Feature <- factor(plot_data$Input_Feature, levels = rev(ordered_features))

  # --- 3. Generate Heatmap ---
  message("Generating validation loss heatmap...")
  heatmap_plot <- ggplot2::ggplot(plot_data, ggplot2::aes(x = .data$Feature_Set, y = .data$Input_Feature, fill = .data$Min_Val_Loss)) +
    ggplot2::geom_tile(color = "grey50", linewidth = 0.25) +
    ggplot2::labs(
      title = plot_title, x = x_axis_label, y = y_axis_label, fill = legend_title
    ) +
    ggplot2::theme_minimal(base_size = 10) +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 60, hjust = 1),
      axis.title = ggplot2::element_text(face = "bold"),
      legend.position = "bottom"
    )

  if (show_annotation) {
    annotation_data <- plot_data %>%
      dplyr::group_by(.data$Feature_Set) %>%
      dplyr::summarise(
        Min_Loss_To_Display = dplyr::first(.data$Min_Val_Loss),
        Annotation_Label = sprintf("%.3f", .data$Min_Loss_To_Display)
      ) %>%
      dplyr::mutate(Input_Feature_For_Annotation = factor(rev(levels(plot_data$Input_Feature))[1], levels = levels(plot_data$Input_Feature)))

    heatmap_plot <- heatmap_plot +
      ggplot2::geom_text(data = annotation_data,
                         aes(x = .data$Feature_Set, # <-- THIS LINE WAS ADDED
                             label = .data$Annotation_Label,
                             y = .data$Input_Feature_For_Annotation),
                         color = "white", size = 2.2, inherit.aes = FALSE)
  }

  current_limits <- range(plot_data$Min_Val_Loss, na.rm = TRUE)
  palette_name_lower <- tolower(heatmap_color_palette)

  if (palette_name_lower %in% c("viridis", "plasma", "turbo", "magma", "inferno", "cividis")) {
    heatmap_plot <- heatmap_plot + viridis::scale_fill_viridis(
      option = palette_name_lower, name = legend_title, limits = current_limits,
      guide = ggplot2::guide_colorbar(direction = "horizontal", title.position = "top")
    )
  } else if (suppressWarnings(palette_name_lower %in% tolower(rownames(RColorBrewer::brewer.pal.info)))) {
    palette_info <- RColorBrewer::brewer.pal.info[tolower(rownames(RColorBrewer::brewer.pal.info)) == palette_name_lower, ]
    direction <- if(palette_info$category == "seq") 1 else -1
    heatmap_plot <- heatmap_plot + ggplot2::scale_fill_distiller(
      palette = heatmap_color_palette, direction = direction, name = legend_title,
      limits = current_limits,
      guide = ggplot2::guide_colorbar(direction = "horizontal", title.position = "top")
    )
  } else if (is.character(heatmap_color_palette) && length(heatmap_color_palette) %in% c(2,3)) {
    if(length(heatmap_color_palette) == 2){
      heatmap_plot <- heatmap_plot + ggplot2::scale_fill_gradient(
        low = heatmap_color_palette[1], high = heatmap_color_palette[2], name = legend_title,
        limits = current_limits, guide = ggplot2::guide_colorbar(direction = "horizontal", title.position = "top")
      )
    } else {
      heatmap_plot <- heatmap_plot + ggplot2::scale_fill_gradient2(
        low = heatmap_color_palette[1], mid = heatmap_color_palette[2], high = heatmap_color_palette[3],
        midpoint = median(plot_data$Min_Val_Loss, na.rm = TRUE), name = legend_title,
        limits = current_limits, guide = ggplot2::guide_colorbar(direction = "horizontal", title.position = "top")
      )
    }
  } else {
    warning(paste("Palette '", heatmap_color_palette, "' not recognized. Using ggplot default."))
  }

  # --- 4. Save Plot ---
  if (!is.null(plot_filename)) {
    if (is.null(plot_height)) {
      num_y <- length(levels(plot_data$Input_Feature))
      plot_height <- max(8, 5 + num_y * 0.45)
    }
    if (!dir.exists(plot_save_path)) dir.create(plot_save_path, recursive = TRUE)
    full_plot_path <- file.path(plot_save_path, plot_filename)
    ggplot2::ggsave(filename = full_plot_path, plot = heatmap_plot, width = plot_width, height = plot_height, units = plot_units)
    message(paste("Validation loss heatmap saved to:", full_plot_path))
  }

  return(invisible(list(plot_data = plot_data, plot = heatmap_plot)))
}



#' @title Generate Detailed Prediction Plots for Each Feature Set
#'
#' @description This function orchestrates the generation of detailed evaluation
#'   plots and statistics for each model trained with a different feature set. It
#'   loads the results from `run_feature_set_sensitivity_training` and then,
#'   for each feature set, calls a user-provided analysis and visualization
#'   function to create detailed outputs.
#'
#' @details This function acts as a batch processor. It loops through the list
#'   of results, prepares the necessary data (e.g., joining predictions with
#'   true values), and then passes this data to the
#'   `analyze_and_visualize_predictions_func` for detailed plotting and statistical
#'   analysis. It creates a separate subdirectory for each feature set.
#'
#' @param sensitivity_results_rdata_path A string specifying the full path to
#'   the `.RData` file produced by `run_feature_set_sensitivity_training`.
#' @param analyze_and_visualize_predictions_func The function that
#'   will perform the detailed analysis and plotting for a single model's
#'   predictions. It is passed as an argument to maintain modularity.
#' @param plot_save_path_base A string specifying the base directory where
#'   subdirectories for each feature set's plots will be created.
#' @param stand_id_col A string specifying the name of the column in the data
#'   that contains the unique stand identifier. Defaults to "inventory_id".
#' @param stemsstand_csv_path An optional string specifying the full path to a
#'   raw stems data file (e.g., "stemsStands.csv"), which can be used by the
#'   `analyze_and_visualize_predictions_func` for creating detailed plots. If
#'   `NULL`, this data is not loaded. Defaults to `NULL`.
#' @param features_to_exclude An optional character vector of target features to
#'   exclude from the analysis and plots. This is passed down to the analysis
#'   function. Defaults to `NULL`.
#' @param num_stands_for_histograms An integer specifying the number of stands to
#'   randomly sample for generating detailed histogram plots. Defaults to 16.
#' @param stand_sampling_seed An optional integer to set the random seed for
#'   reproducible sampling of stands for histogram generation. Defaults to `NULL`.
#' @param plot_options A list of common plotting parameters (e.g., widths, heights)
#'   to be passed down to the `analyze_and_visualize_predictions_func`.
#'
#' @return An invisible list where each element contains the statistics
#'   returned by `analyze_and_visualize_predictions_func` for each
#'   successfully processed feature set.
#'
#' @importFrom dplyr inner_join filter
#' @importFrom readr read_csv
#' @importFrom stringr str_sort
#'
#' @examples
#' # A results file in the format written by
#' # run_feature_set_sensitivity_training(), built here from the benchmark
#' # predictions stored with the example data (one feature set, no Keras needed).
#' data("deepReveal_example_data")
#' ex <- deepReveal_example_data
#' tf <- ex$target_features
#' all_results_list <- list(
#'   full = list(
#'     feature_set_name = "full",
#'     inventory_ids = ex$test_data$inventory_id,
#'     true_values = as.data.frame(ex$test_data[, tf]),
#'     predicted_values = ex$top_model_predictions[, paste0(tf, "_pred")],
#'     input_features_used = ex$input_features,
#'     min_val_loss = NA_real_
#'   )
#' )
#' results_path <- file.path(tempdir(), "fs_results_example.RData")
#' save(all_results_list, file = results_path)
#'
#' # Writes plots and statistics into one subdirectory per feature set
#' all_stats <- generate_feature_set_prediction_plots(
#'   sensitivity_results_rdata_path = results_path,
#'   analyze_and_visualize_predictions_func = analyze_and_visualize_predictions,
#'   plot_save_path_base = file.path(tempdir(), "fs_plots"),
#'   num_stands_for_histograms = 4,
#'   stand_sampling_seed = 456
#' )
#' head(all_stats$full$stand_stats)
#' @export
generate_feature_set_prediction_plots <- function(
    sensitivity_results_rdata_path,
    analyze_and_visualize_predictions_func,
    plot_save_path_base,
    stand_id_col = "inventory_id",
    stemsstand_csv_path = NULL,
    features_to_exclude = NULL,
    num_stands_for_histograms = 16,
    stand_sampling_seed = NULL,
    plot_options = list(
      scatterplot_width = 17, scatterplot_panel_height = 5, ncol_scatter = 3,
      histogram_width = 17, histogram_panel_height = 5, ncol_hist = 4,
      plot_units = "cm"
    )) {

  # --- 0. Argument Validation ---
  if (!file.exists(sensitivity_results_rdata_path)) stop("Sensitivity results file not found.")
  if (!is.function(analyze_and_visualize_predictions_func)) stop("`analyze_and_visualize_predictions_func` must be a function.")
  if (!dir.exists(plot_save_path_base)) {
    dir.create(plot_save_path_base, recursive = TRUE)
  }

  # --- 1. Load Sensitivity Results ---
  message(paste("Loading sensitivity results from:", sensitivity_results_rdata_path))
  load_env <- new.env(); load(sensitivity_results_rdata_path, envir = load_env)
  all_results_list <- load_env$all_results_list

  # --- 2. Load auxiliary stemsstand data if path is provided ---
  test_data_stemsstand_full <- NULL
  if (!is.null(stemsstand_csv_path)) {
    if(file.exists(stemsstand_csv_path)){
      message(paste("Loading stemsstand data from:", stemsstand_csv_path))
      test_data_stemsstand_full <- readr::read_csv(stemsstand_csv_path, show_col_types = FALSE)
      if (!stand_id_col %in% colnames(test_data_stemsstand_full)) {
        stop(paste0("`stemsstand_csv_path` file must contain the stand ID column: '", stand_id_col, "'"))
      }
      test_data_stemsstand_full[[stand_id_col]] <- as.character(test_data_stemsstand_full[[stand_id_col]])
    } else {
      warning("`stemsstand_csv_path` provided but file not found. Skipping.")
    }
  }

  all_set_stats <- list()

  # --- 3. Loop Through Each Feature Set's Results ---
  for (set_name in names(all_results_list)) {
    message(paste("\nGenerating detailed plots for feature set:", set_name))
    result_item <- all_results_list[[set_name]]

    # --- 3a. Prepare `test_data_with_predictions` ---
    current_target_features <- colnames(result_item$true_values)

    true_df_with_id <- result_item$true_values
    true_df_with_id[[stand_id_col]] <- as.character(result_item$inventory_ids)

    pred_df_with_id <- result_item$predicted_values
    pred_df_with_id[[stand_id_col]] <- as.character(result_item$inventory_ids)

    current_test_data_with_predictions <- dplyr::inner_join(
      as.data.frame(true_df_with_id),
      as.data.frame(pred_df_with_id),
      by = stand_id_col
    )

    # --- 3b. Filter test_data.stemsstand for the current set ---
    current_test_data_stemsstand <- NULL
    if (!is.null(test_data_stemsstand_full)) {
      current_test_data_stemsstand <- test_data_stemsstand_full %>%
        dplyr::filter(.data[[stand_id_col]] %in% result_item$inventory_ids)
    }

    # --- 3c. Select stands for histograms ---
    unique_ids_in_set <- unique(as.character(result_item$inventory_ids))
    num_to_sample <- min(num_stands_for_histograms, length(unique_ids_in_set))

    if (!is.null(stand_sampling_seed)) {
      set.seed(stand_sampling_seed)
    }
    current_selected_stands <- if (num_to_sample > 0) sample(unique_ids_in_set, num_to_sample) else character(0)

    # --- 3d. Create subdirectory and define filenames ---
    sane_set_name <- gsub("[^A-Za-z0-9_.-]", "_", set_name)
    current_plot_save_path <- file.path(plot_save_path_base, sane_set_name)
    if (!dir.exists(current_plot_save_path)) dir.create(current_plot_save_path, recursive = TRUE)

    # --- 3e. Call the analysis and visualization function ---
    message(paste("  Calling analysis function for set:", set_name))

    # MODIFIED: The arguments are now assembled correctly, passing plot_options as a single list.
    avp_args <- list(
      test_data_with_predictions = current_test_data_with_predictions,
      test_data_stemsstand = current_test_data_stemsstand,
      target_features = current_target_features,
      features_to_exclude = features_to_exclude,
      selected_stands = current_selected_stands,
      stand_id_col = stand_id_col,
      scatterplot_filename = file.path(current_plot_save_path, paste0("preds_vs_true_", sane_set_name, "_scatter.pdf")),
      histogram_filename = file.path(current_plot_save_path, paste0("preds_vs_true_", sane_set_name, "_selected_hist.pdf")),
      dbhclass_stats_filename = file.path(current_plot_save_path, paste0("stats_", sane_set_name, "_per_dbhclass.csv")),
      stand_stats_filename = file.path(current_plot_save_path, paste0("stats_", sane_set_name, "_per_stand.csv")),
      plot_options = plot_options
    )

    set_stats <- tryCatch({
      do.call(analyze_and_visualize_predictions_func, avp_args)
    }, error = function(e) {
      warning(paste("Error in analyze_and_visualize_predictions_func for set '", set_name, "': ", e$message), call. = FALSE); return(NULL)
    })

    if(!is.null(set_stats)) all_set_stats[[set_name]] <- set_stats
  }

  message("\nDetailed prediction analysis and plotting for all feature sets complete.")
  return(invisible(all_set_stats))
}

#' @title Analyze and Visualize Prediction Results
#'
#' @description Performs a comprehensive analysis of prediction results. It
#'   calculates accuracy metrics (R-squared, RMSE, KL Divergence), generates
#'   and saves publication-quality plots, and produces detailed
#'   statistics files.
#'
#' @details This function is the primary tool for evaluating and visualizing the
#'   outputs from the `compile_fit_predict_nn` function. It takes a data frame
#'   of true and predicted values and produces:
#'   \itemize{
#'     \item A grid of scatterplots comparing true vs. predicted values for each
#'       target variable.
#'     \item A grid of histograms comparing true and predicted distributions for
#'       a user-specified subset of stands.
#'     \item CSV files with detailed performance statistics aggregated per target
#'       class and per stand.
#'   }
#'
#' @param test_data_with_predictions A data frame containing an identifier column,
#'   true target values, and predicted values with a `_pred` suffix. This is
#'   typically created by merging the test set with the `predictions` output
#'   from `compile_fit_predict_nn`.
#' @param target_features A character vector of the target variable column names.
#' @param selected_stands A character vector of stand IDs to be plotted in detail
#'   in the histogram grid.
#' @param stand_id_col A string specifying the name of the column that contains
#'   the unique stand identifier. Defaults to "inventory_id".
#' @param test_data_stemsstand An optional data frame with auxiliary data for plot
#'   annotations. Must contain the `stand_id_col` and any columns needed for
#'   annotations (e.g., `stem_number.ha`). Defaults to `NULL`.
#' @param features_to_exclude An optional character vector of target features to
#'   exclude from analysis and plotting. Defaults to `NULL`.
#' @param target_labels An optional named character vector to provide user-friendly
#'   labels for target variables in plots. Names must match `target_features`.
#'   If `NULL`, raw feature names are used. Defaults to `NULL`.
#' @param target_order An optional character vector specifying the desired order of
#'   target variables for plotting. If `NULL`, a default sort is used. Defaults to `NULL`.
#' @param scatterplot_filename Optional. Full path and filename for the scatterplot PDF.
#' @param histogram_filename Optional. Full path and filename for the histogram PDF.
#' @param dbhclass_stats_filename Optional. Full path for the per-class statistics CSV file.
#' @param stand_stats_filename Optional. Full path for the per-stand statistics CSV file.
#' @param plot_options A list of plotting parameters (e.g., widths, heights, `ncol`).
#'
#' @return A list containing three data frames:
#'   \item{class_stats}{Statistics aggregated per target class.}
#'   \item{stand_stats}{Statistics aggregated per stand.}
#'   \item{plots}{A list of all generated ggplot objects.}
#'
#' @importFrom dplyr group_by summarize filter c_across all_of pull distinct left_join rename ends_with
#' @importFrom ggplot2 ggplot aes theme_bw coord_fixed geom_point geom_abline geom_ribbon labs theme element_text scale_fill_manual geom_col annotate
#' @importFrom stats cor var na.omit median setNames as.formula
#' @importFrom tidyr pivot_longer
#' @importFrom utils write.csv
#' @importFrom rlang .data :=
#' @importFrom stringr str_sort
#' @importFrom magrittr %>%
#'
#' @examples
#' # 1. Benchmark predictions stored with the example data (no Keras needed):
#' # 70 test stands, observed classes and the matching "_pred" columns.
#' data("deepReveal_example_data")
#' preds <- deepReveal_example_data$top_model_predictions
#' target_features <- deepReveal_example_data$target_features
#'
#' viz_output <- analyze_and_visualize_predictions(
#'   test_data_with_predictions = preds,
#'   target_features = target_features,
#'   selected_stands = preds$inventory_id[1:4],
#'   stand_id_col = "inventory_id"
#' )
#' head(viz_output$stand_stats)
#'
#' \dontrun{
#' # 2. The same for a freshly trained model. Needs keras3 (or keras) with a
#' # working Python backend; uses the built-in "manuscript_model_v3".
#' ex <- deepReveal_example_data
#' training_results <- compile_fit_predict_nn(
#'   train_data = ex$train_data,       # 387 stands
#'   validation_data = ex$val_data,    # 26 stands
#'   test_data = ex$test_data,         # 70 stands
#'   input_features = ex$input_features,
#'   target_features = ex$target_features,
#'   architecture = "manuscript_model_v3",
#'   build_params = list(lambda1 = 1e-5, lambda2 = 1e-5),
#'   fit_params = list(epochs = 20, batch_size = 16),
#'   loss = "kl_divergence",
#'   seed = 123
#' )
#'
#' test_data_with_preds <- dplyr::bind_cols(ex$test_data, training_results$predictions)
#'
#' viz_output <- analyze_and_visualize_predictions(
#'   test_data_with_predictions = test_data_with_preds,
#'   target_features = ex$target_features,
#'   selected_stands = ex$test_data$inventory_id[1:4],
#'   stand_id_col = "inventory_id"
#' )
#' print(viz_output$plots$scatterplot)
#' }
#' @export
analyze_and_visualize_predictions <- function(
    test_data_with_predictions,
    target_features,
    selected_stands,
    stand_id_col = "inventory_id",
    test_data_stemsstand = NULL,
    features_to_exclude = NULL,
    target_labels = NULL,
    target_order = NULL,
    scatterplot_filename = NULL,
    histogram_filename = NULL,
    dbhclass_stats_filename = NULL,
    stand_stats_filename = NULL,
    plot_options = list(
      scatterplot_width = 17, scatterplot_panel_height = 5, ncol_scatter = 3,
      histogram_width = 17, histogram_panel_height = 5, ncol_hist = 4,
      plot_units = "cm"
    )) {

  # --- 1. Calculate Per-Stand Statistics ---
  stand_stats_df <- test_data_with_predictions %>%
    dplyr::group_by(.data[[stand_id_col]]) %>%
    dplyr::summarize(
      R2 = {
        true <- dplyr::c_across(dplyr::all_of(target_features))
        pred <- dplyr::c_across(paste0(target_features, "_pred"))
        ss_tot <- sum((true - mean(true, na.rm = TRUE))^2, na.rm = TRUE)
        if (ss_tot > 1e-9) 1 - sum((true - pred)^2, na.rm = TRUE) / ss_tot else NA_real_
      },
      RMSE = rmse_(dplyr::c_across(dplyr::all_of(target_features)), dplyr::c_across(paste0(target_features, "_pred"))),
      MSE = mse_(dplyr::c_across(dplyr::all_of(target_features)), dplyr::c_across(paste0(target_features, "_pred"))),
      MAE = mae_(dplyr::c_across(dplyr::all_of(target_features)), dplyr::c_across(paste0(target_features, "_pred"))),
      .groups = "drop"
    )

  # --- 2. Calculate Per-Class Statistics ---
  class_stats_list <- lapply(target_features, function(feature) {
    pred_col <- paste0(feature, "_pred")
    true_vals <- test_data_with_predictions[[feature]]
    pred_vals <- test_data_with_predictions[[pred_col]]

    kl_div <- kl_divergence_nats_(true_vals, pred_vals)

    ss_tot_cls <- sum((true_vals - mean(true_vals, na.rm = TRUE))^2, na.rm = TRUE)
    data.frame(
      Target_Feature = feature,
      R2 = if (ss_tot_cls > 1e-9) 1 - sum((true_vals - pred_vals)^2, na.rm = TRUE) / ss_tot_cls else NA_real_,
      RMSE = rmse_(true_vals, pred_vals),
      MSE = mse_(true_vals, pred_vals),
      MAE = mae_(true_vals, pred_vals),
      KL = kl_div
    )
  })
  class_stats_df <- dplyr::bind_rows(class_stats_list)

  # --- 3. Prepare for Plotting ---
  plot_order <- target_order
  if (is.null(plot_order)) {
    plot_order <- stringr::str_sort(target_features, numeric = TRUE)
  }

  plot_labels <- target_labels
  if (is.null(plot_labels)) {
    plot_labels <- stats::setNames(plot_order, plot_order)
  }
  ordered_labels <- plot_labels[plot_order]

  # --- 4. Generate Scatterplots ---
  scatter_data <- test_data_with_predictions %>%
    tidyr::pivot_longer(cols = dplyr::all_of(target_features), names_to = "Target_Feature", values_to = "True_Value") %>%
    tidyr::pivot_longer(cols = dplyr::ends_with("_pred"), names_to = "Pred_Feature_Name", values_to = "Pred_Value") %>%
    dplyr::filter(paste0(.data$Target_Feature, "_pred") == .data$Pred_Feature_Name) %>%
    dplyr::mutate(Target_Feature = factor(.data$Target_Feature, levels = plot_order, labels = ordered_labels))

  scatterplot <- ggplot2::ggplot(scatter_data, ggplot2::aes(x = .data$True_Value, y = .data$Pred_Value)) +
    ggplot2::geom_point(alpha = 0.4, size = 1) +
    ggplot2::geom_abline(slope = 1, intercept = 0, color = "red", linetype = "dashed") +
    ggplot2::facet_wrap(~Target_Feature, scales = "free", ncol = plot_options$ncol_scatter) +
    ggplot2::labs(x = "True Value", y = "Predicted Value", title = "True vs. Predicted Values per Target Class") +
    ggplot2::theme_bw()

  # --- 5. Generate Histograms for Selected Stands ---
  hist_data_long <- test_data_with_predictions %>%
    dplyr::filter(.data[[stand_id_col]] %in% selected_stands) %>%
    tidyr::pivot_longer(
      cols = c(dplyr::all_of(target_features), dplyr::all_of(paste0(target_features, "_pred"))),
      names_to = "Variable",
      values_to = "Value"
    ) %>%
    dplyr::mutate(
      Type = ifelse(grepl("_pred$", .data$Variable), "Predicted", "True"),
      Target_Feature = gsub("_pred$", "", .data$Variable),
      Target_Feature = factor(.data$Target_Feature, levels = plot_order, labels = ordered_labels)
    )

  histogram_plot <- ggplot2::ggplot(hist_data_long, ggplot2::aes(x = .data$Target_Feature, y = .data$Value, fill = .data$Type)) +
    ggplot2::geom_col(position = "dodge") +
    ggplot2::facet_wrap(stats::as.formula(paste0("~", stand_id_col)), ncol = plot_options$ncol_hist) +
    ggplot2::labs(x = "Target Class", y = "Value", fill = "Data Type", title = "True vs. Predicted Distributions for Selected Stands") +
    ggplot2::theme_bw() +
    ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 45, hjust = 1))

  # --- 6. Save Files if Filenames are Provided ---
  if (!is.null(stand_stats_filename)) {
    utils::write.csv(stand_stats_df, stand_stats_filename, row.names = FALSE)
    message(paste("Stand statistics saved to:", stand_stats_filename))
  }
  if (!is.null(dbhclass_stats_filename)) {
    utils::write.csv(class_stats_df, dbhclass_stats_filename, row.names = FALSE)
    message(paste("Class statistics saved to:", dbhclass_stats_filename))
  }
  if (!is.null(scatterplot_filename)) {
    num_rows <- ceiling(length(plot_order) / plot_options$ncol_scatter)
    height <- num_rows * plot_options$scatterplot_panel_height
    ggplot2::ggsave(scatterplot_filename, scatterplot, width = plot_options$scatterplot_width, height = height, units = plot_options$plot_units)
    message(paste("Scatterplot saved to:", scatterplot_filename))
  }
  if (!is.null(histogram_filename)) {
    num_rows_hist <- ceiling(length(selected_stands) / plot_options$ncol_hist)
    height_hist <- num_rows_hist * plot_options$histogram_panel_height
    ggplot2::ggsave(histogram_filename, histogram_plot, width = plot_options$histogram_width, height = height_hist, units = plot_options$plot_units)
    message(paste("Histogram plot saved to:", histogram_filename))
  }

  # --- 7. Return Results ---
  return(invisible(list(
    class_stats = class_stats_df,
    stand_stats = stand_stats_df,
    plots = list(scatterplot = scatterplot, histogram = histogram_plot)
  )))
}

#' @title Compile, Fit, and Predict with a Keras Neural Network
#'
#' @description This function provides a flexible workflow to compile, fit, and
#'   generate predictions from a Keras model. It can operate in two modes:
#'   1.  **Generic Mode (Default):** The user provides their own model-building
#'       function (`build_model_func`) for maximum flexibility.
#'   2.  **Built-in Mode:** The user specifies a pre-defined architecture via the
#'       `architecture` parameter (e.g., "manuscript_model_v3") to easily
#'       replicate a specific model without writing a custom function.
#'
#' @details This function is designed to be the central training engine for the
#'   package. The `deepReveal_example_data`, which contains sample instances,
#'   can be used to test either mode.
#'
#' @section Python Backend Setup:
#'   This function requires a working Python environment with TensorFlow
#'   installed. It is designed to work with either the `keras` or `keras3` R
#'   package, which must be installed by the user.
#'
#' @param train_data A data frame or matrix with the training data.
#' @param validation_data A data frame or matrix with the validation data.
#' @param test_data A data frame or matrix with the test data.
#' @param input_features A character vector specifying the names of the input features.
#' @param target_features A character vector specifying the names of the target features.
#' @param architecture An optional string to select a pre-defined model
#'   architecture. Currently, the only option is "manuscript_model_v3". If set,
#'   `build_model_func` is ignored. Defaults to `NULL`.
#' @param build_model_func A user-defined function to build a Keras model, used
#'   only when `architecture` is `NULL`. The function must accept `input_shape`
#'   and `output_units` as its first two arguments.
#' @param build_params A list of parameters to be passed to the `build_model_func`.
#'   This is where you define hyperparameters for your architecture (e.g.,
#'   `units1`, `activation`, `dropout_rate`). Defaults to an empty list.
#'   If using a `build_model_func`, these are passed to it. If using a built-in
#'   `architecture`, this list must contain necessary hyperparameters (e.g.,
#'   `lambda1`, `lambda2`, `activation`).
#' @param fit_params A list of parameters to be passed to the `keras::fit()`
#'   method (e.g., `epochs`, `batch_size`, `callbacks`). Defaults to a list
#'   with 70 epochs and a batch size of 16.
#' @param loss A string specifying a standard Keras loss (e.g., "kl_divergence")
#'   OR an R function object defining a custom loss. The custom function must
#'   accept `(y_true, y_pred)` as arguments. Defaults to "kl_divergence".
#' @param optimizer A string or a Keras optimizer object. Defaults to "adam".
#' @param metrics A list of metrics to be evaluated during training. Defaults
#'   to `list('mse')`.
#' @param seed An integer to set the seed for reproducibility. Defaults to 13.
#'
#' @return A list containing:
#'   \item{model}{The trained Keras model object.}
#'   \item{history}{The training history object from `fit()`.}
#'   \item{predictions}{A data frame containing the model's predictions on the test set.}
#'
#' @importFrom stats predict
#' @importFrom rlang %||%
#'
#' @examples
#' \dontrun{
#' # Needs keras3 (or keras) with a working Python backend.
#' data("deepReveal_example_data")
#' ex <- deepReveal_example_data
#'
#' # --- Example 1: Using the built-in architecture ---
#' # Define hyperparameters for the built-in model
#' built_in_params <- list(
#'   activation = "relu",
#'   lambda1 = 0.0001,
#'   lambda2 = 0.0001
#' )
#'
#' model_results_v3 <- compile_fit_predict_nn(
#'   train_data = ex$train_data,       # 387 stands
#'   validation_data = ex$val_data,    # 26 stands
#'   test_data = ex$test_data,         # 70 stands
#'   input_features = ex$input_features,
#'   target_features = ex$target_features,
#'   architecture = "manuscript_model_v3", # Select the built-in model
#'   build_params = built_in_params,
#'   fit_params = list(epochs = 50, batch_size = 16),
#'   loss = "kl_divergence", # Or your custom loss function
#'   seed = 123
#' )
#'
#' # --- Example 2: A custom function that builds your own Keras model ---
#' # This function can be as simple or complex as needed. It must accept
#' # `input_shape` and `output_units`; further arguments come from build_params.
#' create_my_nn <- function(input_shape, output_units, units1 = 64, activation = "relu") {
#'   # Check for Keras package availability
#'   if (requireNamespace("keras3", quietly = TRUE)) {
#'     keras_pkg <- "keras3"
#'   } else if (requireNamespace("keras", quietly = TRUE)) {
#'     keras_pkg <- "keras"
#'   } else {
#'     stop("A Keras package ('keras' or 'keras3') is required.")
#'   }
#'
#'   # Dynamically get functions to avoid direct dependencies
#'   keras_model_sequential <- get("keras_model_sequential", asNamespace(keras_pkg))
#'   layer_dense <- get("layer_dense", asNamespace(keras_pkg))
#'
#'   model <- keras_model_sequential(name = "MyCustomModel") |>
#'     layer_dense(units = units1, activation = activation, input_shape = input_shape) |>
#'     layer_dense(units = output_units, activation = "softmax") # Example output layer
#'
#'   return(model)
#' }
#'
#' # Run the training workflow with the custom builder
#' model_results_custom <- compile_fit_predict_nn(
#'   train_data = ex$train_data,
#'   validation_data = ex$val_data,
#'   test_data = ex$test_data,
#'   input_features = ex$input_features,
#'   target_features = ex$target_features,
#'   architecture = NULL, # Explicitly use custom mode
#'   build_model_func = create_my_nn,
#'   build_params = list(units1 = 32),
#'   fit_params = list(epochs = 50, batch_size = 16),
#'   seed = 456
#' )
#'
#' # Inspect results
#' summary(model_results_custom$model)
#' plot(model_results_custom$history)
#' head(model_results_custom$predictions)
#' }
#' @export
compile_fit_predict_nn <- function(train_data,
                                   validation_data,
                                   test_data,
                                   input_features,
                                   target_features,
                                   architecture = NULL,
                                   build_model_func = NULL,
                                   build_params = list(),
                                   fit_params = list(epochs = 70, batch_size = 16),
                                   loss = "kl_divergence",
                                   optimizer = "adam",
                                   metrics = list('mse'),
                                   seed = 13) {

  # --- 0. Argument Validation & Setup ---
  if (is.null(architecture) && !is.function(build_model_func)) {
    stop("You must provide a function to `build_model_func` or specify a built-in `architecture`.")
  }
  if (!is.null(architecture) && is.function(build_model_func)) {
    warning("Both `architecture` and `build_model_func` were provided. The built-in `architecture` will be used.")
  }
  # Check for Keras package availability
  if (requireNamespace("keras3", quietly = TRUE)) {
    keras_pkg <- "keras3"
  } else if (requireNamespace("keras", quietly = TRUE)) {
    keras_pkg <- "keras"
  } else {
    stop("A Keras package ('keras' or 'keras3') is required to run this function.")
  }

  # Dynamically get Keras functions
  # Dynamically get Keras functions
  set_random_seed <- get("set_random_seed", asNamespace(keras_pkg))
  keras_model_sequential <- get("keras_model_sequential", asNamespace(keras_pkg))
  layer_dense <- get("layer_dense", asNamespace(keras_pkg))
  regularizer_l2 <- get("regularizer_l2", asNamespace(keras_pkg))
  compile <- get("compile", asNamespace(keras_pkg))
  fit <- get("fit", asNamespace(keras_pkg))

  # --- 1. Set Seeds for Reproducibility ---
  set.seed(seed)
  set_random_seed(seed)

  # --- 2. Prepare Data ---
  train_x <- as.matrix(train_data[, input_features, drop = FALSE])
  train_y <- as.matrix(train_data[, target_features, drop = FALSE])
  val_x <- as.matrix(validation_data[, input_features, drop = FALSE])
  val_y <- as.matrix(validation_data[, target_features, drop = FALSE])
  test_x <- as.matrix(test_data[, input_features, drop = FALSE])

  input_shape <- ncol(train_x)
  output_units <- ncol(train_y)

  # --- 3. Build Model using User-Provided Function ---
  model <- NULL
  if (!is.null(architecture)) {
    message(paste("Building model using built-in architecture:", architecture))

    if (architecture == "manuscript_model_v3") {
      # This is the architecture from your project script's model_version = 3
      # It uses hyperparameters from the build_params list

      # Helper for rounding units safely
      safe_round_units <- function(val) { max(1, round(val)) }

      # Extract params or use defaults
      act_func <- build_params$activation %||% "relu"
      l2_lambda1 <- build_params$lambda1 %||% 0.0001
      l2_lambda2 <- build_params$lambda2 %||% 0.0001

      model <- keras_model_sequential(name = paste0("manuscript_v3_seed", seed)) %>%
        layer_dense(
          units = safe_round_units(3.0 * output_units),
          activation = act_func,
          input_shape = input_shape,
          kernel_regularizer = regularizer_l2(l2_lambda1)
        ) %>%
        layer_dense(
          units = safe_round_units(2.5 * output_units),
          activation = act_func,
          kernel_regularizer = regularizer_l2(l2_lambda2)
        ) %>%
        layer_dense(units = safe_round_units(2.0 * output_units), activation = act_func) %>%
        layer_dense(units = safe_round_units(1.5 * output_units), activation = act_func) %>%
        layer_dense(units = output_units, activation = 'softmax')

    } else {
      stop(paste("Unknown built-in architecture:", architecture))
    }
  } else {
    message("Building model using user-provided function...")
    build_args <- c(list(input_shape = input_shape, output_units = output_units), build_params)
    model <- tryCatch({
      do.call(build_model_func, build_args)
    }, error = function(e) {
      stop("Error executing `build_model_func`: ", e$message, call. = FALSE)
    })
  }

  if (is.null(model)) {
    stop("Model building failed or did not return a valid Keras model object.")
  }

  # --- 4. Compile Model ---
  message("Compiling model...")
  compile(
    object = model,
    optimizer = optimizer,
    loss = loss,
    metrics = metrics
  )

  # --- 5. Fit Model ---
  message("Fitting model...")
  fit_args <- c(
    list(
      object = model,
      x = train_x,
      y = train_y,
      validation_data = list(val_x, val_y),
      verbose = 1
    ),
    fit_params
  )

  history <- do.call(fit, fit_args)

  # --- 6. Predict on Test Data ---
  message("Generating predictions...")
  predictions_matrix <- stats::predict(model, test_x)
  predictions_df <- as.data.frame(predictions_matrix)
  colnames(predictions_df) <- paste0(target_features, "_pred")

  # --- 7. Return Results ---
  return(list(
    model = model,
    history = history,
    predictions = predictions_df
  ))
}


#' @title Calculate Mean Kullback-Leibler (KL) Divergence Metric
#'
#' @description Calculates the Kullback-Leibler (KL) divergence between true
#'   and predicted probability distributions on a row-wise basis and returns the
#'   mean divergence. This function is designed to be used as a custom
#'   `metric_function` in analyses like `permutation_feature_importance`.
#'
#' @details This function treats each row of the input matrices (`true_y`, `pred_y`)
#'   as a separate probability distribution. For each row, it calculates the
#'   KL divergence DKL(P || Q) and returns the mean of these values.
#'   Before the divergence is computed, `smoothing_value` is added to every
#'   class and each row is renormalised to sum to 1. The result is in nats
#'   (natural logarithm).
#'
#'   \strong{Input shapes.} A matrix or data frame holds one distribution per
#'   row. A plain numeric vector is one distribution (a one-row matrix), so
#'   `kl_divergence_metric(p, q)` for two vectors gives the KL of `p` and `q`.
#'
#'   \strong{Smoothing constant.} The default `smoothing_value = 1e-9` follows
#'   ADR-001. The permutation feature importance of the NN-FFS paper (Hiltner
#'   et al., in review) used a smoothing constant of `1e-6`; pass
#'   `smoothing_value = 1e-6` to reproduce those numbers.
#'
#'   \strong{Missing values, all-zero rows (row policy).} A row whose KL
#'   cannot be computed is dropped from the mean, and a warning gives the
#'   number of dropped rows. This applies to
#'   \itemize{
#'     \item rows with a missing value (`NA` or `NaN`) in `true_y` or
#'       `pred_y`, in any class;
#'     \item rows without missing values whose KL is undefined, for example an
#'       all-zero row with `smoothing_value = 0` (0 / 0 when the row is
#'       renormalised), a row with infinite values, or a row where a negative
#'       value makes the ratio P / Q negative.
#'   }
#'   All other rows are averaged. If no row can be computed, the result is
#'   `NaN` (with the warning); an input with zero rows gives `NA`. Negative
#'   values also give their own warning.
#'
#' @param true_y A numeric matrix or data frame of non-negative true target
#'   values, one distribution per row, or a numeric vector (one distribution).
#' @param pred_y A numeric matrix or data frame of non-negative predicted
#'   target values, same dimensions as `true_y`, or a numeric vector of the
#'   same length.
#' @param smoothing_value A small non-negative constant added to all values
#'   before normalization. Defaults to `1e-9` (ADR-001); see Details for the
#'   value `1e-6` used in the NN-FFS paper.
#'
#' @return A single numeric value: the mean KL divergence (nats) over the rows
#'   that could be computed. `NaN` if no row could be computed, `NA` for an
#'   input with zero rows.
#'
#' @examples
#' # Identical distributions: KL ≈ 0
#' y <- matrix(c(10, 20, 30, 40), nrow = 1)
#' kl_divergence_metric(y, y)
#'
#' # Different distributions: KL > 0
#' true_y <- matrix(c(100,   0,  0,  0), nrow = 1)
#' pred_y <- matrix(c(  0,   0,  0, 100), nrow = 1)
#' kl_divergence_metric(true_y, pred_y)
#'
#' # Two plain vectors are one distribution each: same result as above
#' kl_divergence_metric(c(100, 0, 0, 0), c(0, 0, 0, 100))
#'
#' # Smoothing constant of the NN-FFS paper's permutation feature importance
#' kl_divergence_metric(true_y, pred_y, smoothing_value = 1e-6)
#'
#' # A row with a missing value is dropped from the mean, with a warning
#' obs <- rbind(c(10, 20, 30, 40), c(5, NA, 5, 40))
#' prd <- rbind(c(12, 18, 30, 40), c(6, 49,  5, 40))
#' kl_divergence_metric(obs, prd)  # mean over row 1 only
#'
#' # Use as metric_function in PFI (ADR-001 canonical metric):
#' # permutation_feature_importance(...,
#' #   metric_function  = kl_divergence_metric,
#' #   higher_is_better = FALSE)
#'
#' @export
kl_divergence_metric <- function(true_y, pred_y, smoothing_value = 1e-9) {
  # --- 0. Validation ---
  if (any(true_y < 0, na.rm = TRUE) || any(pred_y < 0, na.rm = TRUE)) {
    warning("Input values contain negative numbers.")
  }

  # --- 1. Ensure inputs are matrices ---
  # A plain vector is ONE distribution, i.e. one row. as.matrix() would make
  # it a column, so that every class became its own one-class distribution
  # and the KL was always 0 (review finding C3). Data frames and matrices are
  # converted as before.
  as_row_matrix <- function(x) {
    if (is.null(dim(x))) matrix(x, nrow = min(1L, length(x))) else as.matrix(x)
  }
  true_y <- as_row_matrix(true_y)
  pred_y <- as_row_matrix(pred_y)

  if (ncol(true_y) != ncol(pred_y) || nrow(true_y) != nrow(pred_y)) {
    stop(paste0("Dimensions of true_y (", nrow(true_y), "x", ncol(true_y),
                ") and pred_y (", nrow(pred_y), "x", ncol(pred_y), ") must match."))
  }

  if (nrow(true_y) == 0) {
    return(NA_real_)
  }

  # --- 2. Calculate KL Divergence for each row ---
  kl_divergences_per_row <- vapply(1:nrow(true_y), function(i) {

    current_true <- true_y[i, ]
    current_pred <- pred_y[i, ]

    if(all(is.na(current_true)) || all(is.na(current_pred))) return(NA_real_)

    smoothed_true <- current_true + smoothing_value
    smoothed_pred <- current_pred + smoothing_value

    norm_true <- smoothed_true / sum( smoothed_true, na.rm = TRUE)
    norm_pred <- smoothed_pred / sum( smoothed_pred, na.rm = TRUE)

    return(kl_pair_log_(norm_true, norm_pred))

  }, FUN.VALUE = numeric(1))

  # --- 3. Drop rows whose KL is undefined, with a warning (decision B-1 (a)) ---
  dropped <- is.na(kl_divergences_per_row)   # NA and NaN alike
  if (any(dropped)) {
    has_missing <- rowSums(is.na(true_y)) > 0 | rowSums(is.na(pred_y)) > 0
    n_missing   <- sum(dropped & has_missing)
    n_undefined <- sum(dropped & !has_missing)
    warning(sprintf(paste0(
      "kl_divergence_metric(): %d of %d rows dropped from the mean ",
      "(%d with missing values (NA/NaN), %d whose KL is undefined, e.g. an ",
      "all-zero row with smoothing_value = 0)."),
      sum(dropped), length(dropped), n_missing, n_undefined), call. = FALSE)
  }

  # --- 4. Return the mean of the KL divergences ---
  mean_kl <- mean(kl_divergences_per_row, na.rm = TRUE)

  return(mean_kl)
}


#' KL divergence of one pair of probability vectors in nats (internal)
#'
#' @description Base-R replacement for
#'   `philentropy::distance(rbind(p, q), method = "kullback-leibler", unit = "log")`
#'   (philentropy >= 0.10.0), introduced when the `philentropy` dependency was
#'   dropped. For inputs without missing values it reproduces that call term
#'   by term, so [kl_divergence_metric()] returns the same numbers as before:
#'   \itemize{
#'     \item a class with `p = 0` and `q = 0` contributes 0;
#'     \item `q = 0` is replaced by `epsilon` (philentropy default `1e-5`);
#'     \item a class with `p / q = 0` contributes 0;
#'     \item negative ratios give `NaN` (no error, no warning);
#'     \item terms are added one after the other in double precision, as in
#'       philentropy's C++ loop (`sum()` would accumulate in long double).
#'   }
#'   One difference: for an `NA` input this helper returns `NaN`, where
#'   philentropy returned `NA`. [kl_divergence_metric()] treats `NA` and
#'   `NaN` alike (the row is dropped from the mean with a warning), so its
#'   result is the same either way.
#'   No renormalisation or smoothing happens here; the caller does that.
#' @param p Numeric vector. Reference distribution P.
#' @param q Numeric vector. Comparison distribution Q, same length as `p`.
#' @param epsilon Numeric. Replacement for `q = 0`. Default `1e-5`.
#' @return Numeric scalar: KL(P || Q) in nats; `NaN` for an `NA` input or a
#'   negative ratio.
#' @examples
#' deepReveal:::kl_pair_log_(c(0.5, 0.5, 0, 0), c(0.5, 0, 0.5, 0))  # 0.5 * log(0.5 / 1e-5)
#' deepReveal:::kl_pair_log_(c(0.5, NA), c(0.5, 0.5))                # NaN
#' @keywords internal
kl_pair_log_ <- function(p, q, epsilon = 1e-5) {
  is_zero <- function(x) !is.na(x) & x == 0
  ratio <- p / ifelse(is_zero(q), epsilon, q)
  log_ratio <- rep(NaN, length(ratio))
  positive <- !is.na(ratio) & ratio > 0
  log_ratio[positive] <- log(ratio[positive])
  terms <- p * log_ratio
  terms[(is_zero(p) & is_zero(q)) | is_zero(ratio)] <- 0
  Reduce(`+`, terms, 0)
}


#' Mean squared, root mean squared and mean absolute error (internal)
#'
#' @description Base-R replacements for `Metrics::mse()`, `Metrics::rmse()`
#'   and `Metrics::mae()` (Metrics 0.1.4), introduced when the `Metrics`
#'   dependency was dropped. Same formulas, same argument order, no `NA`
#'   removal (an `NA` in either input gives `NA`), as in Metrics.
#' @param actual Numeric vector of observed values.
#' @param predicted Numeric vector of predicted values, same length.
#' @return Numeric scalar.
#' @keywords internal
mse_ <- function(actual, predicted) mean((actual - predicted)^2)

#' @rdname mse_
#' @keywords internal
rmse_ <- function(actual, predicted) sqrt(mse_(actual, predicted))

#' @rdname mse_
#' @keywords internal
mae_ <- function(actual, predicted) mean(abs(actual - predicted))


# =============================================================================
# SECTION 6: SSD STRUCTURAL ANALYSIS AND PREDICTION QUALITY
# =============================================================================

# 6a ---- Divergence helpers --------------------------------------------------

#' Stop when two vectors that must match class by class differ in length
#' (internal)
#'
#' @description Without this check, R reuses the shorter vector ("recycling")
#'   and returns a number without an error (review findings m3, m4; plan item
#'   O-4). Used by [stand_basal_area()], [jsd_divergence()] and
#'   [compute_prediction_metrics()].
#' @param x,y Vectors that must have the same length.
#' @param x_name,y_name Character. Argument names used in the error message.
#' @param fun Character. Name of the calling function, for the message.
#' @return `invisible(TRUE)`; stops with an error if the lengths differ.
#' @keywords internal
check_same_length_ <- function(x, y, x_name, y_name, fun) {
  if (length(x) != length(y)) {
    stop(sprintf(paste0(
      "%s(): `%s` has %d values but `%s` has %d. Both must have one value ",
      "per DBH class, in the same class order."),
      fun, x_name, length(x), y_name, length(y)), call. = FALSE)
  }
  invisible(TRUE)
}

#' Stop when an SSD contains negative or infinite values (internal)
#'
#' @description Stem counts and class shares cannot be negative or infinite.
#'   Such values gave a category or a number without an error before
#'   (review finding N-9, plan item J-37 (2)). `NA` is not checked here; each
#'   caller documents how it treats `NA`.
#' @param x Numeric vector.
#' @param x_name Character. Argument name used in the error message.
#' @param fun Character. Name of the calling function, for the message.
#' @return `invisible(TRUE)`; stops with an error otherwise.
#' @keywords internal
check_ssd_values_ <- function(x, x_name, fun) {
  if (!is.numeric(x)) {
    stop(sprintf("%s(): `%s` must be numeric.", fun, x_name), call. = FALSE)
  }
  bad_inf <- which(is.infinite(x))
  if (length(bad_inf)) {
    stop(sprintf("%s(): `%s` contains infinite values (class %s).",
                 fun, x_name, paste(bad_inf, collapse = ", ")), call. = FALSE)
  }
  bad_neg <- which(!is.na(x) & x < 0)
  if (length(bad_neg)) {
    stop(sprintf(paste0(
      "%s(): `%s` contains negative values (class %s). Stem counts and ",
      "class shares cannot be negative."),
      fun, x_name, paste(bad_neg, collapse = ", ")), call. = FALSE)
  }
  invisible(TRUE)
}

#' KL divergence between two distributions in nats (internal)
#'
#' @description Computes KL(true || pred) in nats. Both inputs are
#'   renormalised internally, so absolute stem counts or relative proportions
#'   are both accepted. Additive smoothing prevents log(0) at empty classes.
#' @param true_dist Numeric vector. Reference distribution.
#' @param pred_dist Numeric vector. Predicted distribution, same length.
#' @param eps Numeric. Smoothing constant. Default `1e-9`.
#' @return Numeric scalar: KL divergence in nats.
#' @keywords internal
kl_divergence_nats_ <- function(true_dist, pred_dist, eps = 1e-9) {
  p <- true_dist + eps
  p <- p / sum(p)
  q <- pred_dist + eps
  q <- q / sum(q)
  sum(p * log(p / q))
}


#' Jensen-Shannon divergence between two stem size distributions
#'
#' @description Symmetric, bounded companion metric to [kl_divergence_metric()]
#'   for pairwise SSD comparisons. JSD is bounded in `[0, ln(2)]`
#'   (\eqn{\approx 0.693} nats) regardless of distribution distance, making it
#'   more robust than unbounded KL when comparing predicted and observed stem
#'   size distributions across stands with extreme structural differences.
#'   Both inputs are renormalised internally, so absolute stem counts or
#'   relative proportions are both accepted.
#' @param true_dist Numeric vector. Reference stem size distribution.
#' @param pred_dist Numeric vector. Predicted stem size distribution, same
#'   length and DBH-class order as `true_dist`. Vectors of different length
#'   give an error.
#' @param eps Numeric. Additive smoothing constant applied before
#'   renormalising. Default `1e-9`.
#' @return Numeric scalar: Jensen-Shannon divergence in nats,
#'   bounded `[0, ln(2)]`.
#' @seealso [kl_divergence_metric()] for the row-wise KL metric used in model
#'   training; [compute_prediction_metrics()] for the full per-stand metric
#'   suite.
#' @examples
#' jsd_divergence(c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0),
#'                c(380, 210, 110, 45, 22, 12,  4, 3, 1, 0))
#' @export
jsd_divergence <- function(true_dist, pred_dist, eps = 1e-9) {
  check_same_length_(true_dist, pred_dist, "true_dist", "pred_dist",
                     "jsd_divergence")
  p <- true_dist + eps
  p <- p / sum(p)
  q <- pred_dist + eps
  q <- q / sum(q)
  m <- 0.5 * (p + q)
  0.5 * sum(p * log(p / m)) + 0.5 * sum(q * log(q / m))
}


# 6b ---- SSD structural classification --------------------------------------

#' Moving-average smoother for relative SSD vectors (internal)
#'
#' @description 3-point symmetric moving average to suppress sampling noise
#'   before peak detection. Boundary bins use a 2-point average. Matches the
#'   smoothing step documented in Appendix S4.2.
#' @param x Numeric vector. Relative SSD (sums to 1). Length >= 2.
#' @return Numeric vector, same length as `x`.
#' @keywords internal
smooth_ssd_ <- function(x) {
  n <- length(x)
  s <- numeric(n)
  s[1] <- (x[1] + x[2]) / 2
  for (i in 2:(n - 1)) s[i] <- (x[i - 1] + x[i] + x[i + 1]) / 3
  s[n] <- (x[n - 1] + x[n]) / 2
  s
}


#' Local-maxima detector for smoothed SSD vectors (internal)
#'
#' @description Returns 1-indexed positions of all local maxima. Position `i`
#'   is a maximum if it strictly exceeds both neighbours; boundary positions
#'   are maxima if they exceed their single available neighbour.
#' @param s Numeric vector. Typically the output of [smooth_ssd_()].
#' @return Integer vector of peak positions. `integer(0)` if no peaks.
#' @keywords internal
find_ssd_peaks_ <- function(s) {
  n <- length(s)
  is_peak <- logical(n)
  is_peak[1] <- s[1] > s[2]
  for (i in 2:(n - 1)) is_peak[i] <- s[i] > s[i - 1] && s[i] > s[i + 1]
  is_peak[n] <- s[n] > s[n - 1]
  which(is_peak)
}


#' Classify an SSD into a 4-class structural archetype
#'
#' @description Classifies a stem size distribution into one of four
#'   ecologically distinct structural archetypes using a priority-ordered
#'   decision algorithm:
#'   \enumerate{
#'     \item \strong{Irregular} — stand is sparse (`stem_number` <
#'       `sparse_limit` stems/ha), the SSD is empty (all classes 0 or `NA`),
#'       the smallest DBH class holds > `class1_dom_limit` of stems, or no
#'       local maximum is detectable in the smoothed SSD.
#'     \item \strong{Reverse-J} — dominant peak at DBH class 1 AND Spearman
#'       rank correlation across all classes is < -0.80, confirming a strong
#'       monotone decline.
#'     \item \strong{Bimodal} — two or more local peaks exist and the secondary
#'       peak is at least `threshold_secondary` of the primary peak height,
#'       indicating a multi-cohort structure.
#'     \item \strong{Unimodal} — single dominant peak; none of the above.
#'   }
#'   Algorithm and thresholds match Appendix S4.2 (Hiltner et al., in review).
#'   Default thresholds were calibrated on 10-class SSD vectors (DBH >= 8 cm);
#'   recalibration is recommended for substantially different class counts.
#'
#'   \strong{Stem counts or class shares.} The classification uses only the
#'   shape of `ssd_abs`: the vector is divided by its own sum before any rule
#'   is applied. `ssd_abs` can therefore hold stem counts (stems/ha or any
#'   positive scale) or class shares (proportions, e.g. one row of a softmax
#'   model output). Shares need not sum exactly to 1; float32 rounding (sums
#'   such as `1 - 1e-7`) gives the same category as the exact shares. Whether
#'   a stand is too sparse to classify is decided only from `stem_number`,
#'   never from the sum of `ssd_abs`.
#'
#'   \strong{The open top class (edge effect).} The last class is usually
#'   open (with the default classes: all stems above 50 cm, represented by
#'   55 cm). It collects every large tree, however large, so it can hold more
#'   stems than the 45-50 cm class although the stand thins out towards large
#'   diameters. Because the last class is at the edge of the vector, it
#'   counts as a peak as soon as it is higher than the class before it. A
#'   heavy open class can therefore turn a reverse-J stand into "Bimodal"
#'   (second peak at the open class) or, through the Spearman correlation,
#'   into "Unimodal". The default (`exclude_open_class = FALSE`) keeps the
#'   open class in all rules, as in Appendix S4.2 of Hiltner et al., so that
#'   the package reproduces the paper. With `exclude_open_class = TRUE` the
#'   shape rules (smoothing, peak detection, secondary-peak ratio and the
#'   Spearman correlation) use all classes except the last one, as if the
#'   class grid ended at the last closed class; the sparse-stand rule, the
#'   empty-SSD check and the first-class share still use all classes.
#'   Compare both settings when many stands have a heavy open class.
#'
#'   \strong{Inputs that stop with an error:} negative or infinite values in
#'   `ssd_abs`, and fewer than 3 classes (4 with
#'   `exclude_open_class = TRUE`).
#' @param ssd_abs Numeric vector. Stem counts per DBH class (stems/ha or any
#'   positive scale) or class shares (proportions; rounding allowed). Only the
#'   shape is used. `NA` values are treated as 0. A vector that sums to 0 is an
#'   empty SSD and is classified Irregular. Negative or infinite values give
#'   an error.
#' @param stem_number Numeric scalar. Total stand stem density (stems/ha),
#'   supplied by the user. It is the only input of the sparse-stand check
#'   (`stem_number < sparse_limit`); `NA` gives Irregular.
#' @param threshold_secondary Numeric. Minimum secondary-to-primary peak
#'   height ratio for a Bimodal classification. Default `0.15`.
#' @param sparse_limit Numeric. Stands below this stem density are classified
#'   Irregular. Default `50`.
#' @param class1_dom_limit Numeric. Stands where the first DBH class holds
#'   more than this fraction of total stems are classified Irregular. Default
#'   `0.90`.
#' @param exclude_open_class Logical. If `TRUE`, the last class (the open top
#'   class) is left out of the shape rules: smoothing, peak detection,
#'   secondary-peak ratio and Spearman correlation (see Details, edge
#'   effect). Default `FALSE` (all classes used, as in Appendix S4.2).
#' @return Named list with components:
#'   \describe{
#'     \item{category}{Character. One of "Irregular", "Reverse-J", "Bimodal",
#'       "Unimodal".}
#'     \item{n_peaks}{Integer. Number of local maxima detected (NA if
#'       Irregular due to sparsity or an empty SSD).}
#'     \item{spearman_rho}{Numeric. Spearman rank correlation of stem counts
#'       vs DBH class index across the classes used by the shape rules (all
#'       classes, or all but the last with `exclude_open_class = TRUE`; NA if
#'       Irregular or Bimodal).}
#'     \item{class1_prop}{Numeric. Proportion of stems in the first DBH class.}
#'     \item{secondary_peak_ratio}{Numeric. Height ratio of secondary to
#'       primary smoothed peak (0 if fewer than 2 peaks; NA if Irregular).}
#'   }
#' @importFrom stats cor
#' @examples
#' # Reverse-J stand: most stems in the smallest class, declining monotonically
#' classify_ssd(c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0), stem_number = 788)
#'
#' # Bimodal stand: two distinct cohorts
#' classify_ssd(c(50, 30, 10, 5, 20, 60, 40, 15, 5, 2), stem_number = 237)
#'
#' # Class shares (e.g. a softmax output) whose sum is a hair below 1 give the
#' # same category as the stem counts; sparsity comes from stem_number only
#' shares <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0) / 788
#' classify_ssd(shares * (1 - 1e-7), stem_number = 788)$category  # "Reverse-J"
#' classify_ssd(shares, stem_number = 30)$category                # "Irregular"
#'
#' # A declining stand with a heavy open top class (> 50 cm): the open class
#' # forms a second peak at the edge. Leaving it out of the shape rules
#' # classifies the declining part.
#' heavy_top <- c(200, 140, 95, 65, 45, 30, 20, 14, 10, 70)
#' classify_ssd(heavy_top, stem_number = 689)$category            # "Bimodal"
#' classify_ssd(heavy_top, stem_number = 689,
#'              exclude_open_class = TRUE)$category               # "Reverse-J"
#' @export
classify_ssd <- function(ssd_abs,
                          stem_number,
                          threshold_secondary = 0.15,
                          sparse_limit        = 50,
                          class1_dom_limit    = 0.90,
                          exclude_open_class  = FALSE) {
  # Negative or infinite entries gave a category without an error before
  # (plan items J-37 (2), J-38 (C)); NA stays "treated as 0".
  check_ssd_values_(ssd_abs, "ssd_abs", "classify_ssd")
  if (!is.logical(exclude_open_class) || length(exclude_open_class) != 1L ||
      is.na(exclude_open_class)) {
    stop("classify_ssd(): `exclude_open_class` must be TRUE or FALSE.",
         call. = FALSE)
  }
  n_min <- if (exclude_open_class) 4L else 3L
  if (length(ssd_abs) < n_min) {
    stop(sprintf(paste0(
      "classify_ssd(): `ssd_abs` has %d classes; peak detection needs at ",
      "least %d%s."), length(ssd_abs), n_min,
      if (exclude_open_class) " with exclude_open_class = TRUE" else ""),
      call. = FALSE)
  }

  empty <- list(category = "Irregular", n_peaks = NA_integer_,
                spearman_rho = NA_real_, class1_prop = NA_real_,
                secondary_peak_ratio = NA_real_)

  ssd_abs[is.na(ssd_abs)] <- 0
  total <- sum(ssd_abs)

  # Sparsity is decided from stem_number only; the sum of ssd_abs only has to
  # be positive, so class shares summing to slightly less than 1 are
  # classified like stem counts (decision R-1, 2026-11-30; review finding C1).
  if (is.na(stem_number) || stem_number < sparse_limit || total <= 0) return(empty)

  rel         <- ssd_abs / total
  class1_prop <- rel[1]

  if (class1_prop > class1_dom_limit) {
    return(list(category = "Irregular", n_peaks = 1L,
                spearman_rho = NA_real_, class1_prop = class1_prop,
                secondary_peak_ratio = NA_real_))
  }

  # Decision R-3 (2026-11-30): by default the open top class takes part in
  # the shape rules (= Appendix S4.2); on request it is left out, as if the
  # class grid ended at the last closed class (edge effect, see Details).
  shape <- if (exclude_open_class) rel[-length(rel)] else rel

  s     <- smooth_ssd_(shape)
  peaks <- find_ssd_peaks_(s)
  n_p   <- length(peaks)

  if (n_p == 0) {
    return(list(category = "Irregular", n_peaks = 0L,
                spearman_rho = NA_real_, class1_prop = class1_prop,
                secondary_peak_ratio = 0))
  }

  peak_heights <- sort(s[peaks], decreasing = TRUE)
  sec_ratio    <- if (n_p >= 2) peak_heights[2] / peak_heights[1] else 0

  if (n_p >= 2 && sec_ratio >= threshold_secondary) {
    return(list(category = "Bimodal", n_peaks = n_p,
                spearman_rho = NA_real_, class1_prop = class1_prop,
                secondary_peak_ratio = sec_ratio))
  }

  dominant_pos <- peaks[which.max(s[peaks])]
  rho          <- cor(seq_along(shape), shape, method = "spearman")

  if (dominant_pos == 1L && !is.na(rho) && rho < -0.80) {
    return(list(category = "Reverse-J", n_peaks = 1L,
                spearman_rho = rho, class1_prop = class1_prop,
                secondary_peak_ratio = sec_ratio))
  }

  list(category = "Unimodal", n_peaks = 1L,
       spearman_rho = rho, class1_prop = class1_prop,
       secondary_peak_ratio = sec_ratio)
}


# 6c ---- Stand-level utilities -----------------------------------------------

#' Quadratic mean diameter from stem density and basal area
#'
#' @description Computes the quadratic mean diameter dG (cm) using the
#'   identity \eqn{BA = (\pi/4)(dG/100)^2 \cdot N}, rearranged to
#'   \eqn{dG = \sqrt{4 \cdot BA / (\pi \cdot N)} \times 100}. dG is the
#'   representative diameter that links stem density and basal area, and
#'   anchors the Weibull scale parameter in forward SSD generation.
#' @param N_target Numeric scalar. Stem density (stems/ha, > 0).
#' @param BA_target Numeric scalar. Basal area (m\eqn{^2}/ha, > 0).
#' @return Numeric scalar. Quadratic mean diameter dG (cm).
#' @seealso [stand_basal_area()] for the inverse calculation.
#' @examples
#' stand_qmd(N_target = 600, BA_target = 30)
#' @export
stand_qmd <- function(N_target, BA_target) {
  sqrt(4 * BA_target / (pi * N_target)) * 100
}


#' Basal area from a discretized stem size distribution
#'
#' @description Computes total stand basal area from a stem count vector and
#'   class representative diameters. Applies the individual-tree basal area
#'   formula \eqn{a_i = (\pi/4)(d_i/100)^2} to each class and sums.
#' @param counts Numeric vector. Stems/ha per DBH class.
#' @param midpoints_cm Numeric vector. Class representative diameters (cm),
#'   same length as `counts` (a different length gives an error). Default:
#'   [SG_DBH_MIDPOINTS].
#' @return Numeric scalar. Total basal area (m\eqn{^2}/ha).
#' @seealso [stand_qmd()] for deriving dG from N and BA.
#' @examples
#' stand_basal_area(c(200, 150, 100, 80, 50, 20, 10, 5, 2, 1))
#' @export
stand_basal_area <- function(counts, midpoints_cm = SG_DBH_MIDPOINTS) {
  check_same_length_(counts, midpoints_cm, "counts", "midpoints_cm",
                     "stand_basal_area")
  sum((pi / 4) * (midpoints_cm / 100)^2 * counts)
}


# 6d ---- SSD generator helpers (internal) ------------------------------------

#' Siipilehto (1999) Weibull scale recovery (internal)
#'
#' @description Recovers the Weibull scale parameter b from the basal-area
#'   median diameter and a fixed shape, using the 50th-percentile identity:
#'   b = d_gM / (-ln(0.5))^(1/c). In forward SSD generation, d_gM is
#'   approximated by dG from [stand_qmd()].
#' @param d_gM Numeric. Basal-area median diameter (cm).
#' @param c_shape Numeric. Weibull shape parameter (> 0).
#' @return Numeric scalar. Weibull scale parameter b (cm).
#' @references Siipilehto (1999) Silva Fennica, Eq. 9.
#' @keywords internal
siipilehto_scale_ <- function(d_gM, c_shape) {
  d_gM / ((-log(0.5))^(1 / c_shape))
}


#' Shifted Weibull class probabilities (internal)
#'
#' @description Evaluates a location-shifted two-parameter Weibull over fixed
#'   DBH class breaks and returns class probabilities summing to 1. The
#'   location parameter theta shifts the distribution to start at the minimum
#'   measurable DBH, consistent with the diameter-distribution literature
#'   (Siipilehto 1999).
#' @param b_scale Numeric. Weibull scale (cm), from [siipilehto_scale_()].
#' @param c_shape Numeric. Weibull shape (> 0).
#' @param theta Numeric. Location = minimum DBH (cm). Default: [SG_DBH_THETA].
#' @param breaks_cm Numeric vector. Class break points (cm).
#'   Default: [SG_DBH_BREAKS].
#' @return Numeric vector of class probabilities summing to 1.
#' @importFrom stats pweibull
#' @keywords internal
weibull_class_probs_ <- function(b_scale, c_shape,
                                  theta     = SG_DBH_THETA,
                                  breaks_cm = SG_DBH_BREAKS) {
  L <- breaks_cm[-length(breaks_cm)]
  U <- breaks_cm[-1L]

  Fshift <- function(d) {
    ifelse(is.infinite(d), 1,
           ifelse(d <= theta, 0,
                  pweibull(d - theta, shape = c_shape, scale = b_scale)))
  }

  p <- Fshift(U) - Fshift(L)
  p[p < 0] <- 0
  total <- sum(p)
  if (total <= 0) stop(sprintf(
    "weibull_class_probs_: all-zero probabilities. b_scale=%.2f, c_shape=%.2f",
    b_scale, c_shape))
  p / total
}


#' De Liocourt geometric seed counts (internal)
#'
#' @description Constructs a reverse-J seed stand table using the de Liocourt
#'   q-ratio: the number of stems in class i equals q times the stems in class
#'   i+1; N_target is distributed as a geometric series anchored so the total
#'   exactly equals N_target.
#' @param N_target Numeric. Total stems/ha.
#' @param q Numeric. De Liocourt q-ratio (> 1).
#' @param n_classes Integer. Number of DBH classes. Default: 10.
#' @return Numeric vector of stems/ha per class (index 1 = smallest class).
#' @references Murphy & Farrar (1982) Forest Science.
#' @keywords internal
deliocourt_seeds_ <- function(N_target, q, n_classes = 10L) {
  if (q <= 1) stop("deliocourt_seeds_: q must be > 1.")
  exponents <- 0:(n_classes - 1L)
  denom     <- sum(q^(-exponents))
  N1        <- N_target / denom
  N1 * q^(-exponents)
}


#' Cao-Baldwin constrained least-squares stand table adjustment (internal)
#'
#' @description Adjusts a seed count vector to exactly satisfy N and BA
#'   equality constraints while minimising ||n_hat - n_seed||^2. Uses the
#'   analytical KKT / Lagrange-multiplier solution on the active (non-zero)
#'   class subset; an active-set repair loop clamps negative counts to zero
#'   and re-solves on the remaining classes. A bracketing fallback handles the
#'   rare case where the active set becomes rank-deficient.
#' @param n_seed Numeric vector. Initial stems/ha per DBH class.
#' @param N_target Numeric. Target total stems/ha (equality constraint).
#' @param BA_target Numeric. Target basal area m\eqn{^2}/ha (equality
#'   constraint).
#' @param midpoints_cm Numeric vector. Class representative diameters (cm).
#'   Default: [SG_DBH_MIDPOINTS].
#' @param tol Numeric. Tolerance for detecting negative counts. Default `1e-9`.
#' @param max_iter Integer. Maximum repair iterations. Default 20.
#' @return Numeric vector of adjusted stems/ha satisfying both constraints.
#' @references Cao & Baldwin (1999) Forest Science.
#' @keywords internal
cao_baldwin_solver_ <- function(n_seed, N_target, BA_target,
                                 midpoints_cm = SG_DBH_MIDPOINTS,
                                 tol      = 1e-9,
                                 max_iter = 20L) {
  p  <- length(n_seed)
  a  <- (pi / 4) * (midpoints_cm / 100)^2
  dG <- sqrt(4 * BA_target / (pi * N_target)) * 100

  .solve_cls_2c <- function(n_active, a_active, N_t, BA_t) {
    A   <- rbind(rep(1, length(n_active)), a_active)
    b   <- c(N_t, BA_t)
    rhs <- as.numeric(A %*% n_active) - b
    lam <- solve(A %*% t(A), rhs)
    as.numeric(n_active - t(A) %*% lam)
  }

  .bracketing_fallback <- function() {
    n_out <- rep(0, p)
    k     <- findInterval(dG, midpoints_cm)
    k     <- max(1L, min(k, p - 1L))
    k2    <- k + 1L
    n2    <- (BA_target - a[k]  * N_target) / (a[k2] - a[k])
    n1    <- N_target - n2
    n1    <- max(0, n1); n2 <- max(0, n2)
    tot   <- n1 + n2
    if (tot > 0) { n1 <- n1 / tot * N_target; n2 <- n2 / tot * N_target }
    n_out[k] <- n1; n_out[k2] <- n2
    n_out
  }

  active <- rep(TRUE, p)
  n_hat  <- n_seed

  for (iter in seq_len(max_iter)) {
    idx <- which(active)
    if (length(idx) < 2L) { n_hat <- .bracketing_fallback(); break }

    n_adj_active <- tryCatch(
      .solve_cls_2c(n_seed[idx], a[idx], N_target, BA_target),
      error = function(e) {
        warning(paste("cao_baldwin_solver_: CLS solve failed:",
                      conditionMessage(e)))
        NULL
      }
    )
    if (is.null(n_adj_active)) { n_hat <- .bracketing_fallback(); break }

    n_hat      <- rep(0, p)
    n_hat[idx] <- n_adj_active

    neg_idx <- which(n_hat < -tol)
    if (length(neg_idx) == 0L) break
    active[neg_idx] <- FALSE
  }

  n_hat[n_hat < 0] <- 0
  n_hat
}


#' Check that class diameters and class breaks describe the same classes
#' (internal)
#'
#' @description Used by the SSD generators (plan item O-3). Without this
#'   check, a `dbh_rep` of another length than the classes of `breaks_cm`
#'   gave an SSD of the wrong length or a wrong basal area without an error.
#'   Requires increasing, positive, finite class diameters; if `breaks_cm` is
#'   given, one break more than classes, increasing breaks (the last may be
#'   `Inf` for an open class), and each class diameter inside its class.
#' @param dbh_rep Numeric vector. Class representative diameters (cm).
#' @param breaks_cm Numeric vector of class breaks (cm), or `NULL` to check
#'   `dbh_rep` only.
#' @param fun Character. Name of the calling function, for the message.
#' @return `invisible(TRUE)`; stops with an error otherwise.
#' @keywords internal
check_dbh_grid_ <- function(dbh_rep, breaks_cm = NULL, fun) {
  if (!is.numeric(dbh_rep) || length(dbh_rep) < 2L ||
      any(!is.finite(dbh_rep)) || any(dbh_rep <= 0) ||
      any(diff(dbh_rep) <= 0)) {
    stop(sprintf(paste0(
      "%s(): `dbh_rep` must hold at least 2 increasing, positive, finite ",
      "class diameters (cm), one per DBH class."), fun), call. = FALSE)
  }
  if (is.null(breaks_cm)) return(invisible(TRUE))
  if (!is.numeric(breaks_cm) || anyNA(breaks_cm) ||
      length(breaks_cm) != length(dbh_rep) + 1L) {
    stop(sprintf(paste0(
      "%s(): `breaks_cm` must have one value more than `dbh_rep` (lower ",
      "bounds of the %d classes plus the upper bound of the last class); ",
      "it has %d values."), fun, length(dbh_rep), length(breaks_cm)),
      call. = FALSE)
  }
  if (any(diff(breaks_cm) <= 0)) {
    stop(sprintf("%s(): `breaks_cm` must be increasing.", fun), call. = FALSE)
  }
  lower   <- breaks_cm[-length(breaks_cm)]
  upper   <- breaks_cm[-1L]
  outside <- which(dbh_rep < lower | dbh_rep > upper)
  if (length(outside)) {
    i <- outside[1]
    stop(sprintf(paste0(
      "%s(): class diameter `dbh_rep[%d]` = %g cm lies outside its class ",
      "%g-%g cm of `breaks_cm`. Each class diameter must lie inside its ",
      "class."), fun, i, dbh_rep[i], lower[i], upper[i]), call. = FALSE)
  }
  invisible(TRUE)
}


# 6e ---- SSD generators (exported) ------------------------------------------

#' Check the N and BA targets of an SSD generator (internal)
#'
#' @description Both targets must be one positive, finite number each.
#' @param N_target Target stem density (stems/ha).
#' @param BA_target Target basal area (m\eqn{^2}/ha).
#' @param fun Character. Name of the calling generator, for the message.
#' @return `invisible(TRUE)`; stops with an error otherwise.
#' @keywords internal
check_ssd_targets_ <- function(N_target, BA_target, fun) {
  ok <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x) && x > 0
  if (!ok(N_target) || !ok(BA_target)) {
    stop(sprintf(paste0(
      "%s(): `N_target` and `BA_target` must each be one positive, finite ",
      "number (stems/ha and m2/ha)."), fun), call. = FALSE)
  }
  invisible(TRUE)
}


#' Attach the realised shape and the target check to a generated SSD
#' (internal)
#'
#' @description Last step of the three SSD generators (decision R-2 of
#'   2026-11-30, as Paper 1 fixes C2 and C3). The stem numbers are not
#'   changed. The function adds the attributes `realised_shape`
#'   ([classify_ssd()] of the result with `stem_number = N_target` and the
#'   default thresholds; `NA` for grids with fewer than 3 classes),
#'   `ba_realised` and `targets_met`, and warns when N or
#'   BA differs from its target by more than `tol` (relative error).
#' @param n Numeric vector. Stems/ha per class from the solver.
#' @param N_target Target stem density (stems/ha).
#' @param BA_target Target basal area (m\eqn{^2}/ha).
#' @param dbh_rep Numeric vector. Class representative diameters (cm).
#' @param fun Character. Name of the calling generator, for the message.
#' @param tol Numeric. Relative tolerance for N and BA. Default `1e-6`
#'   (targets that can be met are met to about `1e-13`).
#' @return `n` with the attributes `realised_shape`, `ba_realised` and
#'   `targets_met`.
#' @keywords internal
finish_generated_ssd_ <- function(n, N_target, BA_target, dbh_rep, fun,
                                  tol = 1e-6) {
  n_realised  <- sum(n)
  ba_realised <- stand_basal_area(n, dbh_rep)
  targets_met <- isTRUE(abs(n_realised - N_target) <= tol * N_target &&
                          abs(ba_realised - BA_target) <= tol * BA_target)
  if (!targets_met) {
    qmd <- stand_qmd(N_target, BA_target)
    reason <- if (qmd < min(dbh_rep) || qmd > max(dbh_rep)) {
      sprintf(paste0(
        "their quadratic mean diameter (%.2f cm) lies outside the range of ",
        "the class diameters (%g to %g cm), so no SSD on these classes has ",
        "both"), qmd, min(dbh_rep), max(dbh_rep))
    } else {
      "the solver did not find an SSD that has both"
    }
    warning(sprintf(paste0(
      "%s(): the targets N = %g stems/ha and BA = %g m2/ha cannot both be ",
      "met: %s. The returned SSD has N = %.4g stems/ha and BA = %.4g m2/ha ",
      "(attribute targets_met = FALSE)."),
      fun, N_target, BA_target, reason, n_realised, ba_realised),
      call. = FALSE)
  }
  # classify_ssd() needs at least 3 classes; a coarser grid (allowed by
  # check_dbh_grid_()) gets NA instead of an error.
  attr(n, "realised_shape") <- if (length(n) >= 3L) {
    classify_ssd(n, stem_number = N_target)$category
  } else {
    NA_character_
  }
  attr(n, "ba_realised")    <- ba_realised
  attr(n, "targets_met")    <- targets_met
  n
}


#' Generate a Weibull (unimodal) synthetic SSD for a target N and BA
#'
#' @description Forward generator for even-aged or unimodal stand structures.
#'   \enumerate{
#'     \item [stand_qmd()] links N and BA to a characteristic diameter scale dG.
#'     \item Siipilehto seed: b = dG / (-ln(0.5))^(1/c) provides an initial
#'       Weibull scale approximating the basal-area median diameter.
#'     \item Cao-Baldwin 2-constraint CLS meets sum(n_i) = N and
#'       sum(a_i * n_i) = BA exactly, whenever this is possible with the DBH
#'       classes (see the section on the realised shape).
#'     \item The realised shape of the result is classified and returned with
#'       it, and targets that cannot be met are flagged.
#'   }
#' @section Realised shape and impossible targets:
#'   To meet N and BA exactly, the solver changes the stem numbers of the
#'   seed distribution, most of all in the large classes (their trees have
#'   the largest basal area). The result can therefore have another shape
#'   than the archetype the generator is named after: for example, a
#'   reverse-J whose large classes rise again, or a Weibull with a second
#'   bump in the open top class. The generators keep N and BA exact and
#'   report the shape the stand really has, in the attribute
#'   `realised_shape` ([classify_ssd()] of the result), so that a set of
#'   reference stands can be described by its realised shape rather than by
#'   the generator's name, as in Appendix S4 of Hiltner et al. (decision
#'   R-2).
#'
#'   N and BA can both be met only if the quadratic mean diameter
#'   `stand_qmd(N_target, BA_target)` lies between the smallest and the
#'   largest class diameter (9.75 and 55 cm with the default classes): a
#'   stand cannot have a smaller mean diameter than its smallest class, or a
#'   larger one than its largest. Otherwise the generator warns and returns
#'   an SSD with the right N but another BA, flagged by
#'   `targets_met = FALSE`. Such a stand is not a valid reference for these
#'   targets; leave it out of a reference set (Paper 1 excluded these
#'   stands).
#' @param c_shape Numeric. Weibull shape parameter (> 0). Typical values:
#'   1.5 = right-skewed (young/post-disturbance), 2.5 = symmetric bell
#'   (managed even-aged), 3.5 = narrow bell (uniform plantation).
#' @param N_target Numeric. Target stem density (stems/ha), one positive
#'   number.
#' @param BA_target Numeric. Target basal area (m\eqn{^2}/ha), one positive
#'   number.
#' @param dbh_rep Numeric vector. Class representative diameters (cm).
#'   Default: [SG_DBH_MIDPOINTS].
#' @param breaks_cm Numeric vector. Class break points (cm), one more than
#'   `dbh_rep`; each value of `dbh_rep` must lie inside its class (otherwise
#'   an error). Default: [SG_DBH_BREAKS].
#' @param theta_cm Numeric. Location of the Weibull distribution = minimum
#'   measured DBH (cm), where the distribution starts. Set it together with
#'   `breaks_cm` when the inventory threshold is not 8 cm (for example
#'   `theta_cm = 12` with breaks starting at 12 cm). Default: [SG_DBH_THETA]
#'   (8 cm), the same as in [generate_ssd_bimodal()].
#' @return Numeric vector (length = `length(dbh_rep)`) of stems/ha per class,
#'   with three attributes:
#'   \describe{
#'     \item{realised_shape}{Character. Category of [classify_ssd()] for the
#'       returned SSD (`stem_number = N_target`, default thresholds):
#'       "Unimodal", "Reverse-J", "Bimodal" or "Irregular". It can differ
#'       from the archetype in the generator's name. `NA` for a grid with
#'       fewer than 3 classes, which [classify_ssd()] cannot classify.}
#'     \item{ba_realised}{Numeric. Basal area of the returned SSD
#'       (m\eqn{^2}/ha), computed with `dbh_rep`.}
#'     \item{targets_met}{Logical. `TRUE` if N and BA equal their targets
#'       (relative error at most `1e-6`); `FALSE`, with a warning, if the
#'       targets cannot both be met.}
#'   }
#'   The attributes do not change the stem numbers: `sum()`, arithmetic,
#'   plots and [classify_ssd()] work as before. They are printed with the
#'   vector and dropped by `c()` and `as.numeric()`. They describe the SSD
#'   as generated and are not updated by arithmetic: R copies them to the
#'   result, so `ssd / sum(ssd)` (class shares) or `ssd * 2` still carry
#'   the `ba_realised` of the generated stem numbers. Use
#'   `as.numeric(ssd)` before further calculations or before comparing the
#'   result with stored plain numbers (`identical()`, `all.equal()`,
#'   `testthat::expect_equal()`).
#' @seealso [generate_ssd_reverse_j()], [generate_ssd_bimodal()],
#'   [classify_ssd()], [SG_DBH_MIDPOINTS], [SG_DBH_BREAKS].
#' @examples
#' ssd <- generate_ssd_weibull(c_shape = 2.5, N_target = 600, BA_target = 28)
#' ssd
#' attr(ssd, "realised_shape")   # "Unimodal"
#'
#' # 600 stems/ha with only 2 m2/ha: quadratic mean diameter 6.5 cm, below
#' # the smallest class diameter (9.75 cm). The generator warns, keeps N and
#' # returns another BA, flagged by targets_met = FALSE.
#' young <- suppressWarnings(
#'   generate_ssd_weibull(c_shape = 2.5, N_target = 600, BA_target = 2)
#' )
#' attr(young, "targets_met")    # FALSE
#' attr(young, "ba_realised")    # 4.48 m2/ha instead of 2
#' @export
generate_ssd_weibull <- function(c_shape, N_target, BA_target,
                                  dbh_rep   = SG_DBH_MIDPOINTS,
                                  breaks_cm = SG_DBH_BREAKS,
                                  theta_cm  = SG_DBH_THETA) {
  check_dbh_grid_(dbh_rep, breaks_cm, "generate_ssd_weibull")
  check_ssd_targets_(N_target, BA_target, "generate_ssd_weibull")
  if (!is.numeric(theta_cm) || length(theta_cm) != 1L ||
      !is.finite(theta_cm) || theta_cm < 0) {
    stop("generate_ssd_weibull(): `theta_cm` must be one finite number >= 0 (cm).",
         call. = FALSE)
  }
  dG     <- stand_qmd(N_target, BA_target)
  b      <- siipilehto_scale_(d_gM = dG, c_shape = c_shape)
  p      <- weibull_class_probs_(b_scale = b, c_shape = c_shape,
                                  theta = theta_cm, breaks_cm = breaks_cm)
  n_seed <- p * N_target
  n      <- cao_baldwin_solver_(n_seed, N_target, BA_target,
                                midpoints_cm = dbh_rep)
  finish_generated_ssd_(n, N_target, BA_target, dbh_rep, "generate_ssd_weibull")
}


#' Generate a Reverse-J (de Liocourt) synthetic SSD for a target N and BA
#'
#' @description Forward generator for uneven-aged or reverse-J stand structures
#'   using the BDq (de Liocourt) geometric seed distribution.
#'   \enumerate{
#'     \item De Liocourt seed: N_i = N1 * q^(-(i-1)), with N1 chosen so the
#'       total equals N_target exactly.
#'     \item Cao-Baldwin 2-constraint CLS meets N and BA exactly, whenever
#'       this is possible with the DBH classes.
#'     \item The realised shape of the result is classified and returned with
#'       it, and targets that cannot be met are flagged.
#'   }
#'   Note: q is an independent structural design parameter controlling the
#'   steepness of the reverse-J curve. The same (N, BA) pair is consistent with
#'   different q values (Murphy & Farrar 1982), so q must be supplied as a
#'   separate structural axis. A geometric series with a given q holds a
#'   given basal area; if `BA_target` is much larger, the solver raises the
#'   large classes and the result is no longer a reverse-J (for example
#'   q = 1.3, 400 stems/ha: 20 m\eqn{^2}/ha stays "Reverse-J",
#'   28 m\eqn{^2}/ha becomes "Bimodal"). Check `attr(x, "realised_shape")`.
#' @inheritSection generate_ssd_weibull Realised shape and impossible targets
#' @param q Numeric. De Liocourt q-ratio (> 1). Typical values:
#'   1.2 = gentle decline (old selection forest), 1.5 = typical managed
#'   uneven-aged, 2.0 = steep reverse-J (dense regeneration).
#' @param N_target Numeric. Target stem density (stems/ha), one positive
#'   number.
#' @param BA_target Numeric. Target basal area (m\eqn{^2}/ha), one positive
#'   number.
#' @param dbh_rep Numeric vector. Class representative diameters (cm),
#'   increasing. Default: [SG_DBH_MIDPOINTS].
#' @inherit generate_ssd_weibull return
#' @references Murphy & Farrar (1982) Forest Science.
#' @seealso [generate_ssd_weibull()], [generate_ssd_bimodal()],
#'   [classify_ssd()], [SG_DBH_MIDPOINTS].
#' @examples
#' generate_ssd_reverse_j(q = 1.5, N_target = 800, BA_target = 32)
#'
#' # The same q with more basal area than the series can hold bends the shape
#' attr(generate_ssd_reverse_j(q = 1.3, N_target = 400, BA_target = 20),
#'      "realised_shape")        # "Reverse-J"
#' attr(generate_ssd_reverse_j(q = 1.3, N_target = 400, BA_target = 28),
#'      "realised_shape")        # "Bimodal": the large classes rise again
#' @export
generate_ssd_reverse_j <- function(q, N_target, BA_target,
                                    dbh_rep = SG_DBH_MIDPOINTS) {
  check_dbh_grid_(dbh_rep, NULL, "generate_ssd_reverse_j")
  check_ssd_targets_(N_target, BA_target, "generate_ssd_reverse_j")
  n_seed <- deliocourt_seeds_(N_target, q, n_classes = length(dbh_rep))
  n      <- cao_baldwin_solver_(n_seed, N_target, BA_target,
                                midpoints_cm = dbh_rep)
  finish_generated_ssd_(n, N_target, BA_target, dbh_rep, "generate_ssd_reverse_j")
}


#' Generate a bimodal (two-cohort Gaussian) synthetic SSD for a target N and
#' BA
#'
#' @description Forward generator for two-cohort stand structures with distinct
#'   bimodal diameter distributions. Two Gaussian components replace Weibull
#'   components: Gaussian tails decay faster, producing a sharper inter-cohort
#'   valley and avoiding the right-tail bleed that causes Weibull mixtures to
#'   appear unimodal when cohorts are closely spaced.
#'   \enumerate{
#'     \item [stand_qmd()] anchors both cohort modes relative to dG:
#'       mu1 = r1 * dG (understory), mu2 = r2 * dG (overstory), both with
#'       sigma = sigma_frac * dG.
#'     \item N-split w_N is derived from the condition E_mix[D^2] = dG^2 of
#'       the continuous, untruncated mixture, so that the seed's basal area
#'       is close to BA_target (not exact: the classes and the 8 cm threshold
#'       change it).
#'     \item Cao-Baldwin 2-constraint CLS meets N and BA exactly, whenever
#'       this is possible with the DBH classes.
#'     \item The realised shape of the result is classified and returned with
#'       it, and targets that cannot be met are flagged.
#'   }
#'   Falls back to a Weibull (c = 2.5) when the understory mode falls below
#'   `theta_cm + sigma` (below the measurement threshold) or when mode
#'   separation is < 2.5 * sigma (valley not statistically distinct). The
#'   fallback gives a warning that names the reason, and the result carries
#'   the attribute `weibull_fallback = TRUE` (`FALSE` otherwise). Example:
#'   1200 stems/ha with 15 m\eqn{^2}/ha (quadratic mean diameter 12.6 cm)
#'   puts the understory mode at 6.3 cm, below the 8 cm threshold.
#' @inheritSection generate_ssd_weibull Realised shape and impossible targets
#' @param r1 Numeric. Mode ratio for understory cohort relative to dG
#'   (r1 < 1). Default: 0.50.
#' @param r2 Numeric. Mode ratio for overstory cohort relative to dG
#'   (r2 > 1). Default: 1.50.
#' @param sigma_frac Numeric. Gaussian standard deviation as fraction of dG.
#'   Default: 0.12.
#' @param N_target Numeric. Target stem density (stems/ha), one positive
#'   number.
#' @param BA_target Numeric. Target basal area (m\eqn{^2}/ha), one positive
#'   number.
#' @param dbh_rep Numeric vector. Class representative diameters (cm).
#'   Default: [SG_DBH_MIDPOINTS].
#' @param breaks_cm Numeric vector. Class break points including final `Inf`
#'   (cm), one more than `dbh_rep`; each value of `dbh_rep` must lie inside
#'   its class (otherwise an error). Default: [SG_DBH_BREAKS].
#' @param theta_cm Numeric. Minimum measured DBH (cm); understory mode must
#'   exceed `theta_cm + sigma` to avoid the Weibull fallback.
#'   Default: [SG_DBH_THETA].
#' @return Numeric vector (length = `length(dbh_rep)`) of stems/ha per class,
#'   with the attributes `realised_shape`, `ba_realised` and `targets_met`
#'   (described in [generate_ssd_weibull()]) and
#'   \describe{
#'     \item{weibull_fallback}{Logical. `TRUE` if the two cohorts could not
#'       be separated and a Weibull SSD was returned instead (with a
#'       warning); `FALSE` otherwise.}
#'   }
#'   The attributes do not change the stem numbers; they are dropped by
#'   `c()` and `as.numeric()` and are not updated by arithmetic (see
#'   [generate_ssd_weibull()]).
#' @importFrom stats pnorm
#' @seealso [generate_ssd_weibull()], [generate_ssd_reverse_j()],
#'   [classify_ssd()], [SG_DBH_MIDPOINTS], [SG_DBH_BREAKS], [SG_DBH_THETA].
#' @examples
#' two_cohort <- generate_ssd_bimodal(r1 = 0.50, r2 = 1.50,
#'                                    N_target = 800, BA_target = 35)
#' attr(two_cohort, "realised_shape")    # "Bimodal"
#' attr(two_cohort, "weibull_fallback")  # FALSE
#'
#' # 1200 stems/ha with 15 m2/ha: the cohorts cannot be separated; the
#' # function warns and returns a Weibull SSD
#' dense <- suppressWarnings(generate_ssd_bimodal(N_target = 1200, BA_target = 15))
#' attr(dense, "weibull_fallback")       # TRUE
#' attr(dense, "realised_shape")         # "Reverse-J"
#' @export
generate_ssd_bimodal <- function(r1 = 0.50, r2 = 1.50,
                                  sigma_frac = 0.12,
                                  N_target, BA_target,
                                  dbh_rep   = SG_DBH_MIDPOINTS,
                                  breaks_cm = SG_DBH_BREAKS,
                                  theta_cm  = SG_DBH_THETA) {
  check_dbh_grid_(dbh_rep, breaks_cm, "generate_ssd_bimodal")
  check_ssd_targets_(N_target, BA_target, "generate_ssd_bimodal")
  dG    <- stand_qmd(N_target, BA_target)
  mu1   <- r1 * dG
  mu2   <- r2 * dG
  sigma <- sigma_frac * dG

  too_small  <- mu1 < theta_cm + sigma
  too_close  <- (mu2 - mu1) < 2.5 * sigma
  if (too_small || too_close) {
    # The fallback is reported, not silent (review finding M2, plan J-15).
    reason <- if (too_small) {
      sprintf(paste0("the understory mode (r1 x dG = %.2f cm) lies below ",
                     "theta_cm + sigma (%.2f cm)"), mu1, theta_cm + sigma)
    } else {
      sprintf(paste0("the two modes (%.2f and %.2f cm) are less than ",
                     "2.5 x sigma (%.2f cm) apart"), mu1, mu2, 2.5 * sigma)
    }
    warning(sprintf(paste0(
      "generate_ssd_bimodal(): the two cohorts cannot be separated for ",
      "N = %g stems/ha and BA = %g m2/ha (quadratic mean diameter %.2f cm): ",
      "%s. A Weibull SSD (c_shape = 2.5) is returned instead (attribute ",
      "weibull_fallback = TRUE)."),
      N_target, BA_target, dG, reason), call. = FALSE)
    b_fb <- siipilehto_scale_(d_gM = dG, c_shape = 2.5)
    p_fb <- weibull_class_probs_(b_fb, 2.5, theta = theta_cm,
                                  breaks_cm = breaks_cm)
    n <- cao_baldwin_solver_(p_fb * N_target, N_target, BA_target,
                             midpoints_cm = dbh_rep)
    n <- finish_generated_ssd_(n, N_target, BA_target, dbh_rep,
                               "generate_ssd_bimodal")
    attr(n, "weibull_fallback") <- TRUE
    return(n)
  }

  gauss_class_probs <- function(mu, sigma, breaks) {
    pmax(pnorm(breaks[-1L], mean = mu, sd = sigma) -
           pnorm(breaks[-length(breaks)], mean = mu, sd = sigma), 0)
  }

  w_N <- (dG^2 - mu2^2 - sigma^2) / (mu1^2 - mu2^2)
  w_N <- max(0.05, min(0.95, w_N))

  p1    <- gauss_class_probs(mu1, sigma, breaks_cm)
  p2    <- gauss_class_probs(mu2, sigma, breaks_cm)
  p_mix <- w_N * p1 + (1 - w_N) * p2
  p_mix <- p_mix / sum(p_mix)

  n <- cao_baldwin_solver_(p_mix * N_target, N_target, BA_target,
                           midpoints_cm = dbh_rep)
  n <- finish_generated_ssd_(n, N_target, BA_target, dbh_rep,
                             "generate_ssd_bimodal")
  attr(n, "weibull_fallback") <- FALSE
  n
}


# 6f ---- Prediction quality metrics (exported) -------------------------------

#' Compute a full prediction quality metric suite for one stand
#'
#' @description Evaluates KL divergence, Jensen-Shannon divergence, RMSE, and
#'   R-squared between an observed (absolute) and a predicted (relative) stem
#'   size distribution for a single stand. Designed for use inside
#'   `lapply()` / `purrr::map()` loops over stand lists or validation datasets.
#'
#'   The predicted relative SSD is converted to absolute counts using
#'   `N_total` before computing RMSE and R-squared; KL and JSD receive the
#'   normalised distributions.
#'
#'   \strong{Stem counts or class shares.} `true_abs` can hold stem counts or
#'   class shares (proportions). With shares and the default
#'   `N_total = sum(true_abs)`, a sum slightly below 1 (float32 rounding) is
#'   accepted, and RMSE and R-squared are then on the share scale. RMSE and
#'   R-squared compare `true_abs` with `pred_rel * N_total`, so `true_abs`
#'   must be on the scale of `N_total`: stem counts together with the stand's
#'   stem density, or shares together with the default. KL and JSD do not
#'   depend on the scale.
#'
#'   \strong{Inputs that stop with an error:} `true_abs` and `pred_rel` of
#'   different length, negative or infinite values in either of them, and an
#'   infinite `N_total`.
#'
#' @param true_abs Numeric vector. Observed stem counts per DBH class
#'   (stems/ha or any consistent scale) or observed class shares (see
#'   Details); renormalised internally for KL and JSD.
#' @param pred_rel Numeric vector. Predicted relative SSD (e.g. one row from a
#'   model output matrix), same length as `true_abs`. Need not sum exactly to 1;
#'   KL and JSD renormalise internally.
#' @param N_total Numeric scalar. Total stand stem density used to convert
#'   `pred_rel` to absolute counts for RMSE and R-squared. Defaults to
#'   `sum(true_abs)` (about 1 when `true_abs` holds shares). Must be positive
#'   and finite.
#' @return A one-row [tibble::tibble()] with columns:
#'   \describe{
#'     \item{kl}{KL divergence KL(true || pred) in nats.}
#'     \item{jsd}{Jensen-Shannon divergence in nats, bounded [0, ln(2)].}
#'     \item{rmse}{Root mean squared error of absolute stem counts.}
#'     \item{r2}{R-squared of absolute stem counts (NA if observed variance
#'       is zero).}
#'   }
#'   Returns a row of NA values if `N_total` is `NA` or not positive
#'   (`N_total <= 0`, an empty stand).
#' @importFrom tibble tibble
#' @seealso [jsd_divergence()], [kl_divergence_metric()],
#'   [perturb_features()] for the noise-robustness workflow.
#' @examples
#' obs  <- c(400, 200, 100, 50, 20, 10, 5, 2, 1, 0)
#' pred <- c(0.52, 0.25, 0.11, 0.05, 0.025, 0.015,
#'           0.01, 0.005, 0.003, 0.002)
#' compute_prediction_metrics(obs, pred)
#'
#' # Observed class shares (sum a hair below 1, as in float32 data) with the
#' # default N_total: all four metrics are computed, RMSE on the share scale
#' compute_prediction_metrics(obs / sum(obs) * (1 - 1e-7), pred)
#' @export
compute_prediction_metrics <- function(true_abs, pred_rel,
                                        N_total = sum(true_abs)) {
  # Wrong inputs stop with an error instead of giving a number (plan items
  # J-37 (2), O-4; review finding m4). NA keeps its current handling
  # (plan item J-37 (4), Package E).
  check_same_length_(true_abs, pred_rel, "true_abs", "pred_rel",
                     "compute_prediction_metrics")
  check_ssd_values_(true_abs, "true_abs", "compute_prediction_metrics")
  check_ssd_values_(pred_rel, "pred_rel", "compute_prediction_metrics")
  if (length(N_total) != 1L || isTRUE(is.infinite(N_total))) {
    stop("compute_prediction_metrics(): `N_total` must be one finite number.",
         call. = FALSE)
  }
  na_row <- tibble::tibble(kl = NA_real_, jsd = NA_real_,
                            rmse = NA_real_, r2 = NA_real_)
  # Only an empty stand (N_total <= 0) gives NA; observed class shares whose
  # sum is slightly below 1 are accepted (decision R-1, 2026-11-30; review
  # finding C1).
  if (is.na(N_total) || N_total <= 0) return(na_row)

  pred_abs <- pred_rel * N_total
  true_rel <- true_abs / N_total

  kl  <- kl_divergence_nats_(true_rel, pred_rel)
  jsd <- jsd_divergence(true_rel, pred_rel)

  rmse   <- sqrt(mean((true_abs - pred_abs)^2))
  ss_res <- sum((true_abs - pred_abs)^2)
  ss_tot <- sum((true_abs - mean(true_abs))^2)
  r2     <- if (ss_tot > 0) 1 - ss_res / ss_tot else NA_real_

  tibble::tibble(kl = kl, jsd = jsd, rmse = rmse, r2 = r2)
}


#' Apply multiplicative feature perturbation and re-scale for model input
#'
#' @description Applies multiplicative noise to selected features in a raw
#'   (unscaled) feature data frame, then re-scales all features using training
#'   scalers and returns a matrix ready for model prediction. Designed for
#'   noise-robustness analysis: by changing one or more features and measuring
#'   the resulting prediction change, callers can quantify error propagation
#'   through the neural network.
#'
#'   \strong{Three ways to set the factors.} Give either `multipliers` or
#'   `noise_level`:
#'   \itemize{
#'     \item `multipliers` as a vector, one value per feature: every stand
#'       gets the same fixed factor (for example `1.10` = +10 \% basal area
#'       in all stands). This is a systematic change, the right tool to ask
#'       "what if all inputs were 10 \% too high?".
#'     \item `multipliers` as a matrix with one row per stand and one column
#'       per feature: each stand gets its own factor, drawn by you (any
#'       distribution).
#'     \item `noise_level`: the function draws the factors from a uniform
#'       distribution between `1 - noise_level` and `1 + noise_level`.
#'       With `factor_per = "stand"` (default) each stand gets its own
#'       factor for each feature, i.e. independent measurement errors, as
#'       in Paper 1 since its fix C4 (6 November 2026). With
#'       `factor_per = "data_set"` one factor is drawn per feature and used
#'       for all stands, i.e. one random systematic error for the whole data
#'       set (the design of Paper 1 before fix C4). The draws use R's random
#'       number generator; call `set.seed()` first for reproducible results.
#'       The factors used are returned in the attribute `multipliers`.
#'   }
#'
#'   Features not in `perturb_feats` are passed through unchanged before
#'   scaling. Features absent from `scalers$min` (not normalised during
#'   training) are passed through without scaling, with a warning that names
#'   them (a missing scaler is more often a mistake than a choice). To pass a
#'   feature unchanged on purpose (for example a coded category), give it
#'   `min = 0` and `max = 1` in `scalers`; then no warning is given.
#'
#'   \strong{Inputs that stop with an error:} both or neither of
#'   `multipliers` and `noise_level`; a `multipliers` vector whose length
#'   differs from `perturb_feats`, or a matrix that does not have one row
#'   per stand and one column per feature; non-finite multipliers; a
#'   `noise_level` outside `[0, 1)`; and feature names that are not columns
#'   of `features_raw`.
#'
#'   **No clamping is applied** after scaling. Multipliers that push a raw
#'   value outside the training range produce scaled values outside `[0, 1]`,
#'   constituting deliberate out-of-distribution (OOD) inputs. This is
#'   intentional for stress-testing; callers should interpret OOD results
#'   accordingly.
#'
#' @param features_raw Data frame. Raw (unscaled) feature values, one row per
#'   observation (stand). Column names must match those in `scalers` and
#'   `feature_order`.
#' @param perturb_feats Character vector. Names of features to perturb.
#' @param multipliers Numeric vector with one factor per feature in
#'   `perturb_feats` (same order; the same factor for all stands), or a
#'   numeric matrix with `nrow(features_raw)` rows and
#'   `length(perturb_feats)` columns (one factor per stand and feature).
#'   A value of 1.10 applies a +10\% perturbation. Leave `NULL` when
#'   `noise_level` is given.
#' @param scalers Named list with elements `$min` and `$max`, each a named
#'   numeric vector of per-feature min-max scaling bounds from model training.
#' @param feature_order Character vector. Column order for the output matrix,
#'   matching the input order the model expects.
#' @param noise_level Numeric, one value (all features) or one per feature in
#'   `perturb_feats`, each in `[0, 1)`. If given, the factors are drawn from
#'   a uniform distribution between `1 - noise_level` and `1 + noise_level`
#'   (e.g. `0.1` = up to +-10 \%). Default `NULL` (use `multipliers`).
#' @param factor_per Character, used only with `noise_level`: `"stand"`
#'   (default) draws one factor per stand and feature (independent errors);
#'   `"data_set"` draws one factor per feature for all stands (one systematic
#'   error per feature).
#' @return Numeric matrix with `nrow(features_raw)` rows and
#'   `length(feature_order)` columns, ready for `predict(model, ...)`. With
#'   `noise_level`, the attribute `multipliers` holds the drawn factors
#'   (one row per stand, one column per feature in `perturb_feats`).
#' @importFrom stats runif
#' @seealso [compute_prediction_metrics()] for evaluating the resulting
#'   perturbed predictions.
#' @examples
#' # Two stands with raw (unscaled) inputs and the min-max scalers used in
#' # training (illustrative values)
#' stands <- data.frame(stem_number.ha_raw   = c(400, 800),
#'                      basal_area.m2.ha_raw = c(20, 35))
#' scalers <- list(min = c(stem_number.ha_raw = 100,  basal_area.m2.ha_raw = 5),
#'                 max = c(stem_number.ha_raw = 2000, basal_area.m2.ha_raw = 60))
#'
#' # +10 % basal area in every stand, then min-max scale both features
#' X_perturbed <- perturb_features(
#'   features_raw  = stands,
#'   perturb_feats = "basal_area.m2.ha_raw",
#'   multipliers   = 1.10,
#'   scalers       = scalers,
#'   feature_order = c("stem_number.ha_raw", "basal_area.m2.ha_raw")
#' )
#' X_perturbed
#'
#' # Independent measurement errors of up to +-10 % in both inputs:
#' # one random factor per stand and feature
#' set.seed(1)
#' X_noisy <- perturb_features(
#'   features_raw  = stands,
#'   perturb_feats = c("stem_number.ha_raw", "basal_area.m2.ha_raw"),
#'   scalers       = scalers,
#'   feature_order = c("stem_number.ha_raw", "basal_area.m2.ha_raw"),
#'   noise_level   = 0.10
#' )
#' attr(X_noisy, "multipliers")   # the factors drawn, between 0.9 and 1.1
#'
#' # X_perturbed is the input matrix for a trained model, e.g.
#' # preds <- predict(model, X_perturbed, verbose = 0), and each row of preds
#' # can be compared with the observed SSD via compute_prediction_metrics().
#' @export
perturb_features <- function(features_raw, perturb_feats, multipliers = NULL,
                               scalers, feature_order,
                               noise_level = NULL,
                               factor_per  = c("stand", "data_set")) {
  # Plan item J-16 (initforclim fix C4, 2026-11-06): random factors are drawn
  # per stand by default. To make one factor per feature for the whole data
  # set the default, swap the two values in `factor_per` above (question for
  # Ulrike at S3).
  factor_per <- match.arg(factor_per)
  n_stands <- nrow(features_raw)
  n_feats  <- length(perturb_feats)

  # Incomplete inputs gave NA columns or unscaled values without a message
  # before (review findings m1, m2; plan item O-4).
  not_found <- setdiff(c(perturb_feats, feature_order), names(features_raw))
  if (length(not_found)) {
    stop(sprintf("perturb_features(): not a column of `features_raw`: %s.",
                 paste(not_found, collapse = ", ")), call. = FALSE)
  }
  if (is.null(multipliers) == is.null(noise_level)) {
    stop("perturb_features(): give either `multipliers` or `noise_level`, not both or neither.",
         call. = FALSE)
  }

  drawn <- !is.null(noise_level)
  if (drawn) {
    if (!is.numeric(noise_level) || !(length(noise_level) %in% c(1L, n_feats)) ||
        any(!is.finite(noise_level)) || any(noise_level < 0) ||
        any(noise_level >= 1)) {
      stop(sprintf(paste0(
        "perturb_features(): `noise_level` must be one value or %d values ",
        "(one per feature in `perturb_feats`), each >= 0 and < 1."), n_feats),
        call. = FALSE)
    }
    lev <- rep_len(noise_level, n_feats)
    mult_mat <- if (factor_per == "stand") {
      # column by column: all stands of feature 1, then feature 2, ...
      matrix(stats::runif(n_stands * n_feats,
                          min = rep(1 - lev, each = n_stands),
                          max = rep(1 + lev, each = n_stands)),
             nrow = n_stands, ncol = n_feats)
    } else {
      matrix(rep(stats::runif(n_feats, min = 1 - lev, max = 1 + lev),
                 each = n_stands),
             nrow = n_stands, ncol = n_feats)
    }
  } else if (is.matrix(multipliers)) {
    if (!identical(dim(multipliers), c(n_stands, n_feats))) {
      stop(sprintf(paste0(
        "perturb_features(): the `multipliers` matrix is %d x %d; it must ",
        "have one row per stand and one column per feature in ",
        "`perturb_feats` (%d x %d)."),
        nrow(multipliers), ncol(multipliers), n_stands, n_feats), call. = FALSE)
    }
    mult_mat <- multipliers
  } else {
    if (length(multipliers) != n_feats) {
      stop(sprintf(paste0(
        "perturb_features(): `multipliers` has %d values for %d features in ",
        "`perturb_feats`; give one multiplier per feature, in the same order."),
        length(multipliers), n_feats), call. = FALSE)
    }
    mult_mat <- matrix(rep(multipliers, each = n_stands),
                       nrow = n_stands, ncol = n_feats)
  }
  if (!is.numeric(mult_mat) || any(!is.finite(mult_mat))) {
    stop("perturb_features(): `multipliers` must be finite numbers.",
         call. = FALSE)
  }

  unscaled <- setdiff(feature_order, names(scalers$min))
  if (length(unscaled)) {
    warning(sprintf(paste0(
      "perturb_features(): no scaler for %s; passed to the output unscaled. ",
      "If this is intended, give the feature min = 0 and max = 1 in `scalers`."),
      paste(unscaled, collapse = ", ")), call. = FALSE)
  }

  fn <- features_raw
  for (k in seq_len(n_feats)) {
    feat       <- perturb_feats[k]
    fn[[feat]] <- features_raw[[feat]] * mult_mat[, k]
  }
  fs <- fn
  for (feat_name in colnames(fn)) {
    if (feat_name %in% names(scalers$min)) {
      fs[[feat_name]] <- (fn[[feat_name]] - scalers$min[[feat_name]]) /
                         (scalers$max[[feat_name]] - scalers$min[[feat_name]])
    }
  }
  # drop = FALSE keeps the column name when feature_order has one feature
  out <- as.matrix(fs[, feature_order, drop = FALSE])
  if (drawn) {
    colnames(mult_mat) <- perturb_feats
    attr(out, "multipliers") <- mult_mat
  }
  out
}
