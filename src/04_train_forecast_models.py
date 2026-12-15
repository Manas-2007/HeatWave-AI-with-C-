"""HeatWave AI - compare and train one-day-ahead forecasting models.

Run from the ML_Development project root:
    python .\\src\\04_train_forecast_models.py

Input:
    dataset/processed/heatwave_feature_engineered_1day.csv

Chronological protocol (based on target_date):
    Train:      target year <= 2019
    Validation: target year 2020-2024
    Final test: target year 2025

Regression candidates:
    Linear Regression, Random Forest Regressor, XGBoost Regressor

Classification candidates:
    Logistic Regression, Random Forest Classifier, XGBoost Classifier

For each task, seasonal and non-seasonal feature sets are compared.
The winner is selected using validation data only, refitted on train+validation,
and evaluated once on the untouched 2025 test period.

IMPORTANT:
    heatwave_alert is a provisional dataset-relative high-heat-day proxy,
    not an official, location-specific meteorological heatwave event label.
"""

from __future__ import annotations

import json
import sys
import time
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import pandas as pd
from sklearn.ensemble import RandomForestClassifier, RandomForestRegressor
from sklearn.linear_model import LinearRegression, LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    average_precision_score,
    confusion_matrix,
    f1_score,
    mean_absolute_error,
    mean_squared_error,
    precision_score,
    recall_score,
    r2_score,
    roc_auc_score,
)
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

try:
    from xgboost import XGBClassifier, XGBRegressor
except ImportError:
    print("ERROR: XGBoost is not installed in this Python environment.")
    print("Install it inside your activated .venv with:")
    print("    python -m pip install xgboost")
    raise SystemExit(1)


# -----------------------------------------------------------------------------
# 1. Paths and experiment settings
# -----------------------------------------------------------------------------
PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = PROJECT_ROOT / "dataset" / "processed" / "heatwave_feature_engineered_1day.csv"
MODEL_DIR = PROJECT_ROOT / "models"
EVALUATION_DIR = PROJECT_ROOT / "evaluation"

TRAIN_END_YEAR = 2019
VALIDATION_START_YEAR = 2020
VALIDATION_END_YEAR = 2024
TEST_YEAR = 2025
RANDOM_STATE = 42

BASE_FEATURES = [
    "T2M_MAX",
    "T2M_MIN",
    "T2M_RANGE",
    "RH2M",
    "PRECTOTCORR",
    "WS2M",
    *[f"T2M_lag{i}" for i in range(1, 8)],
]
SEASONAL_FEATURES = BASE_FEATURES + [
    "T2M_climatology_mean",
    "day_of_year",
]
NON_SEASONAL_FEATURES = BASE_FEATURES

REGRESSION_TARGET = "temp_anomaly"
CLASSIFICATION_TARGET = "heatwave_alert"


def check_input_data() -> pd.DataFrame:
    """Load the engineered table and validate columns, dates and values."""
    if not DATA_PATH.is_file():
        raise FileNotFoundError(
            f"Engineered dataset not found: {DATA_PATH}\n"
            "Run src/03_feature_engineering.py first."
        )

    df = pd.read_csv(DATA_PATH, parse_dates=["DATE", "target_date"])

    required = (
        ["DATE", "target_date"]
        + SEASONAL_FEATURES
        + [REGRESSION_TARGET, CLASSIFICATION_TARGET]
    )
    missing = [column for column in required if column not in df.columns]
    if missing:
        raise ValueError(f"Missing required columns in engineered dataset: {missing}")

    if df[required].isna().any().any():
        counts = df[required].isna().sum()
        raise ValueError(
            "Missing values found in model data:\n"
            + counts[counts > 0].to_string()
        )

    df = df.sort_values("target_date").reset_index(drop=True)

    if df["target_date"].duplicated().any():
        raise ValueError("Duplicate target_date values found.")

    day_gap = (df["target_date"] - df["DATE"]).dt.days
    if not (day_gap == 1).all():
        raise ValueError("Every target_date must be exactly one day after DATE.")

    numeric_cols = SEASONAL_FEATURES + [REGRESSION_TARGET, CLASSIFICATION_TARGET]
    numeric_values = df[numeric_cols].to_numpy(dtype=float)
    if not np.isfinite(numeric_values).all():
        raise ValueError("Infinite or non-finite values found in model features/targets.")

    labels = set(df[CLASSIFICATION_TARGET].astype(int).unique())
    if not labels.issubset({0, 1}) or len(labels) != 2:
        raise ValueError(
            "heatwave_alert must contain both binary classes 0 and 1. "
            f"Found labels: {sorted(labels)}"
        )

    if not np.allclose(
        df[CLASSIFICATION_TARGET].to_numpy(dtype=float),
        df[CLASSIFICATION_TARGET].astype(int).to_numpy(dtype=float),
    ):
        raise ValueError("heatwave_alert contains non-integer labels.")

    return df


def make_splits(df: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    """Split strictly by the year of the future target date."""
    target_year = df["target_date"].dt.year
    train = df.loc[target_year <= TRAIN_END_YEAR].copy()
    validation = df.loc[
        target_year.between(VALIDATION_START_YEAR, VALIDATION_END_YEAR)
    ].copy()
    test = df.loc[target_year == TEST_YEAR].copy()

    if train.empty or validation.empty or test.empty:
        found_years = sorted(target_year.unique().tolist())
        raise ValueError(
            "The expected chronological split is not available. "
            f"Found target years from {min(found_years)} to {max(found_years)}. "
            f"Need train <= {TRAIN_END_YEAR}, validation {VALIDATION_START_YEAR}-"
            f"{VALIDATION_END_YEAR}, and final test {TEST_YEAR}."
        )

    return train, validation, test


def create_regressors() -> dict[str, Any]:
    return {
        "Linear Regression": Pipeline(
            [
                ("scaler", StandardScaler()),
                ("model", LinearRegression()),
            ]
        ),
        "Random Forest": RandomForestRegressor(
            n_estimators=350,
            min_samples_leaf=3,
            max_features=0.9,
            random_state=RANDOM_STATE,
            n_jobs=-1,
        ),
        "XGBoost": XGBRegressor(
            n_estimators=450,
            max_depth=4,
            learning_rate=0.04,
            subsample=0.85,
            colsample_bytree=0.85,
            reg_lambda=3.0,
            objective="reg:squarederror",
            random_state=RANDOM_STATE,
            n_jobs=-1,
            verbosity=0,
        ),
    }


def create_classifiers(y_train: pd.Series) -> dict[str, Any]:
    positives = int((y_train == 1).sum())
    negatives = int((y_train == 0).sum())
    if positives == 0:
        raise ValueError("Training data contains no positive heatwave proxy labels.")
    scale_pos_weight = negatives / positives

    return {
        "Logistic Regression": Pipeline(
            [
                ("scaler", StandardScaler()),
                (
                    "model",
                    LogisticRegression(
                        max_iter=3000,
                        class_weight="balanced",
                        solver="lbfgs",
                        random_state=RANDOM_STATE,
                    ),
                ),
            ]
        ),
        "Random Forest": RandomForestClassifier(
            n_estimators=400,
            min_samples_leaf=3,
            max_features="sqrt",
            class_weight="balanced_subsample",
            random_state=RANDOM_STATE,
            n_jobs=-1,
        ),
        "XGBoost": XGBClassifier(
            n_estimators=450,
            max_depth=4,
            learning_rate=0.04,
            subsample=0.85,
            colsample_bytree=0.85,
            reg_lambda=3.0,
            scale_pos_weight=scale_pos_weight,
            objective="binary:logistic",
            eval_metric="logloss",
            random_state=RANDOM_STATE,
            n_jobs=-1,
            verbosity=0,
        ),
    }


def regression_metrics(y_true: pd.Series, prediction: np.ndarray) -> dict[str, float]:
    return {
        "MAE_C": float(mean_absolute_error(y_true, prediction)),
        "RMSE_C": float(np.sqrt(mean_squared_error(y_true, prediction))),
        "R2": float(r2_score(y_true, prediction)),
    }


def choose_f1_threshold(y_true: pd.Series, scores: np.ndarray) -> float:
    """Choose the alert threshold on validation data, never on the test set."""
    best_threshold = 0.50
    best_f1 = -1.0
    for threshold in np.arange(0.10, 0.901, 0.01):
        predicted = (scores >= threshold).astype(int)
        score = f1_score(y_true, predicted, zero_division=0)
        if score > best_f1:
            best_f1 = float(score)
            best_threshold = float(threshold)
    return best_threshold


def classification_metrics(
    y_true: pd.Series, scores: np.ndarray, threshold: float
) -> dict[str, Any]:
    predicted = (scores >= threshold).astype(int)
    result: dict[str, Any] = {
        "threshold": float(threshold),
        "accuracy": float(accuracy_score(y_true, predicted)),
        "precision": float(precision_score(y_true, predicted, zero_division=0)),
        "recall": float(recall_score(y_true, predicted, zero_division=0)),
        "f1": float(f1_score(y_true, predicted, zero_division=0)),
        "confusion_matrix_tn_fp_fn_tp": confusion_matrix(
            y_true, predicted, labels=[0, 1]
        ).tolist(),
    }
    if y_true.nunique() == 2:
        result["roc_auc"] = float(roc_auc_score(y_true, scores))
        result["pr_auc_average_precision"] = float(
            average_precision_score(y_true, scores)
        )
    else:
        result["roc_auc"] = None
        result["pr_auc_average_precision"] = None
    return result


def get_feature_importance(model: Any, feature_names: list[str]) -> pd.DataFrame:
    """Return tree importance or absolute linear coefficients for inspection."""
    if hasattr(model, "feature_importances_"):
        values = np.asarray(model.feature_importances_, dtype=float)
        method = "feature_importances_"
    elif isinstance(model, Pipeline):
        final_model = model.named_steps["model"]
        coefficients = np.asarray(final_model.coef_, dtype=float)
        values = np.abs(coefficients).reshape(-1)
        method = "absolute_standardized_coefficient"
    else:
        return pd.DataFrame(columns=["feature", "importance", "method"])

    return (
        pd.DataFrame(
            {"feature": feature_names, "importance": values, "method": method}
        )
        .sort_values("importance", ascending=False)
        .reset_index(drop=True)
    )


def fit_and_compare_regression(
    train: pd.DataFrame,
    validation: pd.DataFrame,
    feature_sets: dict[str, list[str]],
) -> tuple[pd.DataFrame, dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    fitted: dict[str, Any] = {}

    for feature_mode, columns in feature_sets.items():
        x_train = train[columns]
        y_train = train[REGRESSION_TARGET]
        x_val = validation[columns]
        y_val = validation[REGRESSION_TARGET]

        for model_name, model in create_regressors().items():
            start = time.perf_counter()
            model.fit(x_train, y_train)
            fit_seconds = time.perf_counter() - start
            prediction = model.predict(x_val)
            metrics = regression_metrics(y_val, prediction)

            key = f"{feature_mode} | {model_name}"
            fitted[key] = (model, columns)
            rows.append(
                {
                    "feature_mode": feature_mode,
                    "model": model_name,
                    **metrics,
                    "fit_seconds": round(fit_seconds, 3),
                }
            )

    comparison = pd.DataFrame(rows).sort_values("MAE_C").reset_index(drop=True)
    winner_row = comparison.iloc[0]
    winner_key = f"{winner_row['feature_mode']} | {winner_row['model']}"
    return comparison, {"key": winner_key, "row": winner_row.to_dict(), "fitted": fitted}


def fit_and_compare_classification(
    train: pd.DataFrame,
    validation: pd.DataFrame,
    feature_sets: dict[str, list[str]],
) -> tuple[pd.DataFrame, dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    fitted: dict[str, Any] = {}

    y_train = train[CLASSIFICATION_TARGET].astype(int)
    y_val = validation[CLASSIFICATION_TARGET].astype(int)

    for feature_mode, columns in feature_sets.items():
        x_train = train[columns]
        x_val = validation[columns]

        for model_name, model in create_classifiers(y_train).items():
            start = time.perf_counter()
            model.fit(x_train, y_train)
            fit_seconds = time.perf_counter() - start
            scores = model.predict_proba(x_val)[:, 1]
            threshold = choose_f1_threshold(y_val, scores)
            metrics = classification_metrics(y_val, scores, threshold)

            key = f"{feature_mode} | {model_name}"
            fitted[key] = (model, columns, threshold)
            rows.append(
                {
                    "feature_mode": feature_mode,
                    "model": model_name,
                    **metrics,
                    "fit_seconds": round(fit_seconds, 3),
                }
            )

    comparison = pd.DataFrame(rows).sort_values(
        ["f1", "pr_auc_average_precision"], ascending=False
    ).reset_index(drop=True)
    winner_row = comparison.iloc[0]
    winner_key = f"{winner_row['feature_mode']} | {winner_row['model']}"
    return comparison, {"key": winner_key, "row": winner_row.to_dict(), "fitted": fitted}


def retrain_winners_and_test(
    train: pd.DataFrame,
    validation: pd.DataFrame,
    test: pd.DataFrame,
    reg_winner: dict[str, Any],
    clf_winner: dict[str, Any],
    feature_sets: dict[str, list[str]],
) -> dict[str, Any]:
    """Refit validation-selected models on train+validation, then test 2025."""
    combined = pd.concat([train, validation], ignore_index=True)

    # Regression winner
    reg_key = reg_winner["key"]
    reg_model_name = reg_key.split(" | ", 1)[1]
    reg_mode = reg_key.split(" | ", 1)[0]
    reg_columns = feature_sets[reg_mode]
    reg_model = create_regressors()[reg_model_name]
    reg_model.fit(combined[reg_columns], combined[REGRESSION_TARGET])

    reg_test_prediction = reg_model.predict(test[reg_columns])
    reg_test_metrics = regression_metrics(
        test[REGRESSION_TARGET], reg_test_prediction
    )

    # Classification winner; keep the threshold selected on validation data.
    clf_key = clf_winner["key"]
    clf_model_name = clf_key.split(" | ", 1)[1]
    clf_mode = clf_key.split(" | ", 1)[0]
    clf_columns = feature_sets[clf_mode]
    clf_threshold = float(clf_winner["row"]["threshold"])
    combined_y = combined[CLASSIFICATION_TARGET].astype(int)
    clf_model = create_classifiers(combined_y)[clf_model_name]
    clf_model.fit(combined[clf_columns], combined_y)

    clf_test_scores = clf_model.predict_proba(test[clf_columns])[:, 1]
    clf_test_metrics = classification_metrics(
        test[CLASSIFICATION_TARGET].astype(int),
        clf_test_scores,
        clf_threshold,
    )

    # Save models and feature/threshold metadata for the API integration phase.
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    EVALUATION_DIR.mkdir(parents=True, exist_ok=True)

    reg_path = MODEL_DIR / "forecast_anomaly_best.joblib"
    clf_path = MODEL_DIR / "forecast_heatwave_best.joblib"
    joblib.dump(reg_model, reg_path)
    joblib.dump(clf_model, clf_path)

    reg_importance = get_feature_importance(reg_model, reg_columns)
    reg_importance.insert(0, "task", "temperature_anomaly")
    reg_importance.insert(1, "model", reg_model_name)
    reg_importance.insert(2, "feature_mode", reg_mode)

    clf_importance = get_feature_importance(clf_model, clf_columns)
    clf_importance.insert(0, "task", "heatwave_alert")
    clf_importance.insert(1, "model", clf_model_name)
    clf_importance.insert(2, "feature_mode", clf_mode)

    importance = pd.concat(
        [reg_importance, clf_importance], ignore_index=True
    )
    importance_path = EVALUATION_DIR / "04_selected_model_feature_importance.csv"
    importance.to_csv(importance_path, index=False)

    metadata = {
        "task": "one_day_ahead_forecasting",
        "forecast_definition": "Features available through DATE predict targets on target_date = DATE + 1 day.",
        "train_target_years": [int(train["target_date"].dt.year.min()), TRAIN_END_YEAR],
        "validation_target_years": [VALIDATION_START_YEAR, VALIDATION_END_YEAR],
        "final_test_target_year": TEST_YEAR,
        "regression_model": reg_model_name,
        "regression_feature_mode": reg_mode,
        "regression_features": reg_columns,
        "classification_model": clf_model_name,
        "classification_feature_mode": clf_mode,
        "classification_features": clf_columns,
        "classification_threshold_selected_on_validation": clf_threshold,
        "targets": {
            "regression": REGRESSION_TARGET,
            "classification": CLASSIFICATION_TARGET,
        },
        "label_warning": "heatwave_alert is a provisional dataset-relative daily high-heat proxy, not an official location-specific meteorological heatwave event label.",
        "test_metrics": {
            "regression": reg_test_metrics,
            "classification": clf_test_metrics,
        },
    }
    metadata_path = MODEL_DIR / "forecast_model_metadata.json"
    metadata_path.write_text(json.dumps(metadata, indent=2), encoding="utf-8")

    return {
        "regression_model": reg_model_name,
        "regression_feature_mode": reg_mode,
        "regression_test_metrics": reg_test_metrics,
        "classification_model": clf_model_name,
        "classification_feature_mode": clf_mode,
        "classification_test_metrics": clf_test_metrics,
        "classification_threshold": clf_threshold,
        "model_paths": [str(reg_path), str(clf_path), str(metadata_path)],
        "importance_path": str(importance_path),
    }


def write_report(
    df: pd.DataFrame,
    train: pd.DataFrame,
    validation: pd.DataFrame,
    test: pd.DataFrame,
    regression_comparison: pd.DataFrame,
    classification_comparison: pd.DataFrame,
    final_results: dict[str, Any],
) -> None:
    EVALUATION_DIR.mkdir(parents=True, exist_ok=True)

    regression_comparison.to_csv(
        EVALUATION_DIR / "04_regression_validation_comparison.csv", index=False
    )
    classification_comparison.to_csv(
        EVALUATION_DIR / "04_classification_validation_comparison.csv", index=False
    )

    lines = [
        "HEATWAVE AI - ONE-DAY-AHEAD MODEL TRAINING REPORT",
        "=" * 72,
        f"Engineered rows: {len(df):,}",
        f"Training rows: {len(train):,} (target years <= {TRAIN_END_YEAR})",
        f"Validation rows: {len(validation):,} (target years {VALIDATION_START_YEAR}-{VALIDATION_END_YEAR})",
        f"Final test rows: {len(test):,} (target year {TEST_YEAR})",
        f"Training heatwave proxy positives: {int(train[CLASSIFICATION_TARGET].sum()):,}",
        f"Validation heatwave proxy positives: {int(validation[CLASSIFICATION_TARGET].sum()):,}",
        f"Test heatwave proxy positives: {int(test[CLASSIFICATION_TARGET].sum()):,}",
        "",
        "REGRESSION VALIDATION COMPARISON (sorted by MAE)",
        regression_comparison.to_string(index=False),
        "",
        "CLASSIFICATION VALIDATION COMPARISON (sorted by F1, then PR-AUC)",
        classification_comparison.to_string(index=False),
        "",
        "FINAL SELECTED MODELS - UNTOUCHED 2025 TEST",
        json.dumps(final_results, indent=2),
        "",
        "IMPORTANT INTERPRETATION",
        "Model choice was made using validation years only. The selected models were",
        "refitted on training + validation data and evaluated on 2025 exactly once.",
        "The heatwave target is a provisional dataset-relative daily high-heat proxy,",
        "not an official meteorological heatwave event label.",
    ]
    (EVALUATION_DIR / "04_training_report.txt").write_text(
        "\n".join(lines), encoding="utf-8"
    )


def main() -> int:
    print("\nHEATWAVE AI - FORECAST MODEL TRAINING")
    print("=" * 72)
    print(f"Loading engineered dataset: {DATA_PATH}")

    df = check_input_data()
    train, validation, test = make_splits(df)

    print(f"Rows loaded             : {len(df):,}")
    print(f"Training                : {len(train):,} (target year <= {TRAIN_END_YEAR})")
    print(f"Validation              : {len(validation):,} (target years {VALIDATION_START_YEAR}-{VALIDATION_END_YEAR})")
    print(f"Final test              : {len(test):,} (target year {TEST_YEAR})")
    print(f"Training positive labels: {int(train[CLASSIFICATION_TARGET].sum()):,}")
    print(f"Validation positives   : {int(validation[CLASSIFICATION_TARGET].sum()):,}")
    print(f"Test positives          : {int(test[CLASSIFICATION_TARGET].sum()):,}")

    feature_sets = {
        "seasonal": SEASONAL_FEATURES,
        "non_seasonal": NON_SEASONAL_FEATURES,
    }

    print("\nCOMPARING REGRESSION MODELS...")
    reg_comparison, reg_winner = fit_and_compare_regression(
        train, validation, feature_sets
    )
    print("\nRegression validation results (lower MAE/RMSE is better):")
    print(reg_comparison.to_string(index=False, float_format=lambda value: f"{value:.4f}"))
    print(f"\nSelected regression model: {reg_winner['key']}")

    print("\nCOMPARING CLASSIFICATION MODELS...")
    clf_comparison, clf_winner = fit_and_compare_classification(
        train, validation, feature_sets
    )
    print("\nClassification validation results (higher F1/PR-AUC is better):")
    print(clf_comparison.to_string(index=False, float_format=lambda value: f"{value:.4f}"))
    print(f"\nSelected classifier: {clf_winner['key']}")

    print("\nREFITTING SELECTED MODELS AND EVALUATING ON 2025 TEST DATA...")
    final_results = retrain_winners_and_test(
        train,
        validation,
        test,
        reg_winner,
        clf_winner,
        feature_sets,
    )

    write_report(
        df,
        train,
        validation,
        test,
        reg_comparison,
        clf_comparison,
        final_results,
    )

    print("\nFINAL 2025 TEST RESULTS")
    print("Regression model:", final_results["regression_model"],
          f"({final_results['regression_feature_mode']})")
    for key, value in final_results["regression_test_metrics"].items():
        print(f"  {key}: {value:.4f}")

    print("\nClassification model:", final_results["classification_model"],
          f"({final_results['classification_feature_mode']})")
    print(f"  Validation-selected threshold: {final_results['classification_threshold']:.2f}")
    for key, value in final_results["classification_test_metrics"].items():
        if key == "confusion_matrix_tn_fp_fn_tp":
            print(f"  {key}: {value}")
        elif value is not None:
            print(f"  {key}: {value:.4f}")

    print("\nSAVED MODELS AND REPORTS")
    for path in final_results["model_paths"]:
        print(" ", path)
    print(" ", final_results["importance_path"])
    print(" ", EVALUATION_DIR / "04_regression_validation_comparison.csv")
    print(" ", EVALUATION_DIR / "04_classification_validation_comparison.csv")
    print(" ", EVALUATION_DIR / "04_training_report.txt")

    print("\nTraining and evaluation completed.")
    print("Reminder: heatwave_alert is a provisional high-heat proxy, not an official event label.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        print("\nStopped by user.")
        raise SystemExit(130)
    except Exception as exc:
        print(f"\nERROR: {exc}", file=sys.stderr)
        raise SystemExit(1)
