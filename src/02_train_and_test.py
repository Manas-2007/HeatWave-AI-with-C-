from __future__ import annotations

import json
import sys
import warnings
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
from sklearn.dummy import DummyClassifier, DummyRegressor
from sklearn.ensemble import RandomForestClassifier, RandomForestRegressor
from sklearn.metrics import (
    accuracy_score,
    average_precision_score,
    classification_report,
    confusion_matrix,
    f1_score,
    mean_absolute_error,
    mean_squared_error,
    precision_score,
    recall_score,
    r2_score,
    roc_auc_score,
)

warnings.filterwarnings("ignore", category=UserWarning)

# ---------------------------------------------------------------------------
# Project paths and fixed experimental protocol
# ---------------------------------------------------------------------------
ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = ROOT / "dataset" / "assignment.csv"
PROCESSED_DIR = ROOT / "dataset" / "processed"
MODEL_DIR = ROOT / "models"
EVALUATION_DIR = ROOT / "evaluation"

TRAIN_END_YEAR = 2019
VALIDATION_START_YEAR = 2020
VALIDATION_END_YEAR = 2022
TEST_START_YEAR = 2023
CLIMATOLOGY_HALF_WINDOW = 7  # +/- 7 calendar days
HEATWAVE_PERCENTILE = 0.90
MIN_ANOMALY_C = 1.0
RANDOM_STATE = 42

RAW_REQUIRED = [
    "YEAR", "DOY", "T2M", "T2M_MAX", "T2M_MIN", "T2M_RANGE",
    "RH2M", "PRECTOTCORR", "WS2M",
]
FEATURE_COLUMNS = [
    "DOY_SIN", "DOY_COS", "T2M", "T2M_MAX", "T2M_MIN",
    "RH2M", "PRECTOTCORR", "WS2M",
]


def make_date_columns(df: pd.DataFrame) -> pd.DataFrame:
    """Build real dates and a leap-year-safe 1..366 calendar-day index."""
    out = df.copy()
    date_text = out["YEAR"].astype(int).astype(str) + out["DOY"].astype(int).astype(str).str.zfill(3)
    out["DATE"] = pd.to_datetime(date_text, format="%Y%j", errors="coerce")
    if out["DATE"].isna().any():
        bad = out.loc[out["DATE"].isna(), ["YEAR", "DOY"]].head()
        raise ValueError(f"Invalid YEAR/DOY combinations found:\n{bad}")

    # Map month/day to leap year 2000 so (e.g.) March 1 aligns in leap and
    # non-leap years. This avoids shifting the seasonal cycle after Feb 28.
    month_day = out["DATE"].dt.strftime("%m-%d")
    out["CAL_DAY"] = pd.to_datetime("2000-" + month_day).dt.dayofyear.astype(int)
    return out.sort_values("DATE").reset_index(drop=True)


def build_reference(train: pd.DataFrame) -> pd.DataFrame:
    """Smoothed calendar-day climatology from training years only."""
    rows = []
    calendar_length = 366
    for day in range(1, calendar_length + 1):
        distance = ((train["CAL_DAY"] - day + calendar_length / 2) % calendar_length) - calendar_length / 2
        sample = train.loc[distance.abs() <= CLIMATOLOGY_HALF_WINDOW]
        rows.append({
            "CAL_DAY": day,
            "T2M_NORMAL": float(sample["T2M"].mean()),
            "T2M_MAX_Q90": float(sample["T2M_MAX"].quantile(HEATWAVE_PERCENTILE)),
            "REFERENCE_COUNT": int(len(sample)),
        })
    ref = pd.DataFrame(rows)
    if ref[["T2M_NORMAL", "T2M_MAX_Q90"]].isna().any().any():
        raise ValueError("Could not calculate a complete calendar-day reference.")
    return ref


def add_model_features(df: pd.DataFrame) -> pd.DataFrame:
    """Create cyclic day-of-year features and omit redundant raw columns."""
    out = df.copy()
    angle = 2.0 * np.pi * (out["CAL_DAY"].astype(float) - 1.0) / 366.0
    out["DOY_SIN"] = np.sin(angle)
    out["DOY_COS"] = np.cos(angle)
    # YEAR is omitted to avoid learning a simple time trend that may not
    # generalize. T2M_RANGE is omitted because it is exactly MAX - MIN.
    return out[FEATURE_COLUMNS]


def safe_rmse(y_true, y_pred) -> float:
    return float(np.sqrt(mean_squared_error(y_true, y_pred)))


def evaluate_regression(name: str, model, x, y) -> dict:
    prediction = model.predict(x)
    return {
        "model": name,
        "MAE_C": float(mean_absolute_error(y, prediction)),
        "RMSE_C": safe_rmse(y, prediction),
        "R2": float(r2_score(y, prediction)),
    }


def choose_f1_threshold(y_true: pd.Series, scores: np.ndarray) -> float:
    """Select a classification threshold on validation data only."""
    best_threshold = 0.5
    best_f1 = -1.0
    for threshold in np.linspace(0.05, 0.95, 91):
        predicted = (scores >= threshold).astype(int)
        score = f1_score(y_true, predicted, zero_division=0)
        if score > best_f1:
            best_f1 = score
            best_threshold = float(threshold)
    return best_threshold


def print_classification_metrics(title: str, y_true, scores, threshold: float) -> None:
    predicted = (scores >= threshold).astype(int)
    print(f"\n{title}")
    print(f"  Accuracy : {accuracy_score(y_true, predicted):.4f}")
    print(f"  Precision: {precision_score(y_true, predicted, zero_division=0):.4f}")
    print(f"  Recall   : {recall_score(y_true, predicted, zero_division=0):.4f}")
    print(f"  F1-score : {f1_score(y_true, predicted, zero_division=0):.4f}")
    if len(np.unique(y_true)) == 2:
        print(f"  ROC-AUC  : {roc_auc_score(y_true, scores):.4f}")
        print(f"  PR-AUC   : {average_precision_score(y_true, scores):.4f}")
    print("  Confusion matrix [[TN, FP], [FN, TP]]:")
    print(confusion_matrix(y_true, predicted, labels=[0, 1]))


def prompt_float(label: str, minimum=None, maximum=None, integer=False) -> float:
    while True:
        raw = input(f"{label}: ").strip()
        try:
            value = float(raw)
        except ValueError:
            print("Please enter a numeric value.")
            continue
        if not np.isfinite(value):
            print("Please enter a finite number.")
            continue
        if integer and not value.is_integer():
            print("Please enter a whole number.")
            continue
        if minimum is not None and value < minimum:
            print(f"Value must be >= {minimum}.")
            continue
        if maximum is not None and value > maximum:
            print(f"Value must be <= {maximum}.")
            continue
        return value


def terminal_prediction(reg_model, clf_model, reference: pd.DataFrame, threshold: float) -> None:
    print("\n" + "=" * 62)
    print("HEATWAVE AI - TERMINAL TEST")
    print("Enter one day's weather observations. T2M_RANGE is calculated.")
    print("=" * 62)

    while True:
        year = int(prompt_float("YEAR (1995-2100)", 1995, 2100, integer=True))
        doy = int(prompt_float("DOY (1-365/366)", 1, 366, integer=True))
        date = pd.Timestamp(year=year, month=1, day=1) + pd.Timedelta(days=doy - 1)
        if date.year != year:
            print("That year does not contain this DOY. Please enter a valid DOY.")
            continue
        cal_day = int(pd.Timestamp(year=2000, month=date.month, day=date.day).dayofyear)

        t2m = prompt_float("T2M (°C)")
        tmax = prompt_float("T2M_MAX (°C)")
        tmin = prompt_float("T2M_MIN (°C)")
        humidity = prompt_float("RH2M (%)", 0, 100)
        precipitation = prompt_float("PRECTOTCORR (mm)", 0)
        wind = prompt_float("WS2M (m/s)", 0)

        if tmax < tmin:
            print("T2M_MAX cannot be lower than T2M_MIN. Try again.\n")
            continue
        if not (tmin <= t2m <= tmax):
            print("T2M must be between T2M_MIN and T2M_MAX. Try again.\n")
            continue

        one = pd.DataFrame([{
            "YEAR": year,
            "DOY": doy,
            "CAL_DAY": cal_day,
            "T2M": t2m,
            "T2M_MAX": tmax,
            "T2M_MIN": tmin,
            "T2M_RANGE": tmax - tmin,
            "RH2M": humidity,
            "PRECTOTCORR": precipitation,
            "WS2M": wind,
        }])
        x = add_model_features(one)
        predicted_anomaly = float(reg_model.predict(x)[0])
        score = float(clf_model.predict_proba(x)[0, 1])
        predicted_alert = score >= threshold

        normal = float(reference.loc[reference["CAL_DAY"] == cal_day, "T2M_NORMAL"].iloc[0])
        q90 = float(reference.loc[reference["CAL_DAY"] == cal_day, "T2M_MAX_Q90"].iloc[0])

        print("\n--- MODEL OUTPUT ---")
        print(f"Date                    : {date.date()}")
        print(f"Reference T2M normal    : {normal:.2f} °C")
        print(f"Reference T2M_MAX q90   : {q90:.2f} °C")
        print(f"Predicted temp anomaly : {predicted_anomaly:+.2f} °C")
        print(f"High-heat model score   : {score * 100:.1f}% (uncalibrated score)")
        print(f"Alert at tuned threshold: {'YES' if predicted_alert else 'NO'}")
        print("Note: high-heat alert is a provisional dataset-relative proxy, not an official heatwave warning.")

        again = input("\nTest another input? (y/n): ").strip().lower()
        if again not in {"y", "yes"}:
            break


def main() -> int:
    print("\nHEATWAVE AI - MODEL TRAINING PIPELINE")
    print("Loading dataset...")
    if not DATA_PATH.exists():
        print(f"ERROR: Dataset not found: {DATA_PATH}")
        print("Place assignment.csv inside ML_Development/dataset/")
        return 1

    df = pd.read_csv(DATA_PATH)
    missing_cols = [c for c in RAW_REQUIRED if c not in df.columns]
    if missing_cols:
        print(f"ERROR: Missing required columns: {missing_cols}")
        return 1
    if df[RAW_REQUIRED].isna().any().any():
        print("ERROR: Missing values found. Resolve them before training.")
        return 1

    df = make_date_columns(df)
    train_mask = df["YEAR"] <= TRAIN_END_YEAR
    val_mask = df["YEAR"].between(VALIDATION_START_YEAR, VALIDATION_END_YEAR)
    test_mask = df["YEAR"] >= TEST_START_YEAR
    train = df.loc[train_mask].copy()
    validation = df.loc[val_mask].copy()
    test = df.loc[test_mask].copy()

    if train.empty or validation.empty or test.empty:
        print("ERROR: Expected data in train (<=2019), validation (2020-2022), and test (>=2023) periods.")
        return 1

    print(f"Rows loaded: {len(df):,}")
    print(f"Train      : {len(train):,} rows ({train.YEAR.min()}-{train.YEAR.max()})")
    print(f"Validation : {len(validation):,} rows ({validation.YEAR.min()}-{validation.YEAR.max()})")
    print(f"Test       : {len(test):,} rows ({test.YEAR.min()}-{test.YEAR.max()})")

    # Only the training period is used to establish target reference thresholds.
    reference = build_reference(train)
    ref_map = reference.set_index("CAL_DAY")
    df["T2M_NORMAL"] = df["CAL_DAY"].map(ref_map["T2M_NORMAL"])
    df["T2M_MAX_Q90"] = df["CAL_DAY"].map(ref_map["T2M_MAX_Q90"])
    df["temperature_anomaly"] = df["T2M"] - df["T2M_NORMAL"]
    df["heatwave_proxy"] = (
        (df["T2M_MAX"] >= df["T2M_MAX_Q90"])
        & (df["temperature_anomaly"] >= MIN_ANOMALY_C)
    ).astype(int)

    # Re-slice after targets are attached.
    train = df.loc[train_mask].copy()
    validation = df.loc[val_mask].copy()
    test = df.loc[test_mask].copy()

    print("\nTARGET DEFINITIONS (provisional)")
    print(f"Anomaly = T2M - smoothed day-of-year normal (reference years <= {TRAIN_END_YEAR})")
    print(f"High-heat proxy = T2M_MAX >= day-of-year {HEATWAVE_PERCENTILE:.0%} threshold AND anomaly >= +{MIN_ANOMALY_C:.1f} C")
    print("This is a dataset-relative daily high-heat proxy, not an official heatwave label.")
    for label, part in [("Train", train), ("Validation", validation), ("Test", test)]:
        positives = int(part["heatwave_proxy"].sum())
        print(f"{label:10s}: heatwave-proxy positives {positives:4d}/{len(part)} ({100*part['heatwave_proxy'].mean():.2f}%)")

    x_train = add_model_features(train)
    x_val = add_model_features(validation)
    x_test = add_model_features(test)

    # ----------------------------- Regression -----------------------------
    y_train_reg = train["temperature_anomaly"]
    y_val_reg = validation["temperature_anomaly"]
    y_test_reg = test["temperature_anomaly"]

    print("\nTRAINING REGRESSION MODEL...")
    dummy_reg = DummyRegressor(strategy="mean")
    dummy_reg.fit(x_train, y_train_reg)
    reg_model = RandomForestRegressor(
        n_estimators=350,
        min_samples_leaf=3,
        max_features=0.9,
        random_state=RANDOM_STATE,
        n_jobs=-1,
    )
    reg_model.fit(x_train, y_train_reg)

    print("\nREGRESSION VALIDATION")
    for result in [
        evaluate_regression("Mean baseline", dummy_reg, x_val, y_val_reg),
        evaluate_regression("Random Forest", reg_model, x_val, y_val_reg),
    ]:
        print(f"  {result['model']:<16} MAE={result['MAE_C']:.3f} C | RMSE={result['RMSE_C']:.3f} C | R2={result['R2']:.3f}")

    print("\nREGRESSION FINAL TEST")
    reg_test = evaluate_regression("Random Forest", reg_model, x_test, y_test_reg)
    print(f"  MAE : {reg_test['MAE_C']:.3f} C")
    print(f"  RMSE: {reg_test['RMSE_C']:.3f} C")
    print(f"  R2  : {reg_test['R2']:.3f}")

    # --------------------------- Classification ---------------------------
    y_train_clf = train["heatwave_proxy"].astype(int)
    y_val_clf = validation["heatwave_proxy"].astype(int)
    y_test_clf = test["heatwave_proxy"].astype(int)

    if y_train_clf.nunique() < 2:
        print("ERROR: Training split contains only one class. Cannot train classifier.")
        return 1

    print("\nTRAINING CLASSIFICATION MODEL...")
    dummy_clf = DummyClassifier(strategy="most_frequent")
    dummy_clf.fit(x_train, y_train_clf)
    clf_model = RandomForestClassifier(
        n_estimators=400,
        min_samples_leaf=3,
        max_features="sqrt",
        class_weight="balanced_subsample",
        random_state=RANDOM_STATE,
        n_jobs=-1,
    )
    clf_model.fit(x_train, y_train_clf)

    val_scores = clf_model.predict_proba(x_val)[:, 1]
    threshold = choose_f1_threshold(y_val_clf, val_scores)
    print(f"Validation-selected classification threshold: {threshold:.2f}")
    print_classification_metrics("CLASSIFICATION VALIDATION", y_val_clf, val_scores, threshold)

    test_scores = clf_model.predict_proba(x_test)[:, 1]
    print_classification_metrics("CLASSIFICATION FINAL TEST", y_test_clf, test_scores, threshold)
    dummy_pred = dummy_clf.predict(x_test)
    print(f"Majority-class baseline test accuracy: {accuracy_score(y_test_clf, dummy_pred):.4f}")

    # ------------------------------ Save ----------------------------------
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    EVALUATION_DIR.mkdir(parents=True, exist_ok=True)

    processed_path = PROCESSED_DIR / "heatwave_training_data.csv"
    df.to_csv(processed_path, index=False)
    joblib.dump(reg_model, MODEL_DIR / "temperature_anomaly_rf.joblib")
    joblib.dump(clf_model, MODEL_DIR / "heatwave_proxy_rf.joblib")
    reference.to_csv(MODEL_DIR / "climatology_reference.csv", index=False)

    metadata = {
        "target_note": "Provisional dataset-relative daily high-heat proxy; not an official meteorological heatwave label.",
        "train_end_year": TRAIN_END_YEAR,
        "validation_years": [VALIDATION_START_YEAR, VALIDATION_END_YEAR],
        "test_start_year": TEST_START_YEAR,
        "climatology_half_window_days": CLIMATOLOGY_HALF_WINDOW,
        "heatwave_percentile": HEATWAVE_PERCENTILE,
        "minimum_anomaly_c": MIN_ANOMALY_C,
        "features": FEATURE_COLUMNS,
        "classification_threshold": threshold,
        "regression_test_metrics": reg_test,
    }
    (MODEL_DIR / "model_metadata.json").write_text(json.dumps(metadata, indent=2), encoding="utf-8")

    metrics_lines = [
        "HEATWAVE AI - FINAL TEST METRICS",
        json.dumps(reg_test, indent=2),
        f"classification_threshold={threshold:.4f}",
        f"classification_accuracy={accuracy_score(y_test_clf, (test_scores >= threshold).astype(int)):.4f}",
        f"classification_precision={precision_score(y_test_clf, (test_scores >= threshold).astype(int), zero_division=0):.4f}",
        f"classification_recall={recall_score(y_test_clf, (test_scores >= threshold).astype(int), zero_division=0):.4f}",
        f"classification_f1={f1_score(y_test_clf, (test_scores >= threshold).astype(int), zero_division=0):.4f}",
        f"classification_average_precision={average_precision_score(y_test_clf, test_scores):.4f}",
        "\nNOTE: accuracy alone is not sufficient for imbalanced heatwave labels.",
    ]
    (EVALUATION_DIR / "baseline_metrics.txt").write_text("\n".join(metrics_lines), encoding="utf-8")

    print("\nSAVED FILES")
    print(f"  Processed dataset : {processed_path}")
    print(f"  Regression model  : {MODEL_DIR / 'temperature_anomaly_rf.joblib'}")
    print(f"  Classifier model  : {MODEL_DIR / 'heatwave_proxy_rf.joblib'}")
    print(f"  Climatology       : {MODEL_DIR / 'climatology_reference.csv'}")
    print(f"  Metrics           : {EVALUATION_DIR / 'baseline_metrics.txt'}")

    print("\nIMPORTANT: This is our first baseline experiment, not the final validated model.")
    print("The heatwave label is a provisional high-heat proxy because location-specific official criteria are not in the CSV.")

    choice = input("\nEnter manual weather input for a terminal prediction now? (y/n): ").strip().lower()
    if choice in {"y", "yes"}:
        terminal_prediction(reg_model, clf_model, reference, threshold)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        print("\nStopped by user.")
        raise SystemExit(130)
