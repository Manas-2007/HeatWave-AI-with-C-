from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd

# -----------------------------------------------------------------------------
# Paths and project settings
# -----------------------------------------------------------------------------
PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = PROJECT_ROOT / "dataset" / "assignment.csv"
PROCESSED_DIR = PROJECT_ROOT / "dataset" / "processed"
EVALUATION_DIR = PROJECT_ROOT / "evaluation"

# The dataset covers 1995-2025. Use the first 30 complete calendar years as
# the fixed climatological reference period; 2025 remains outside that period.
CLIMATOLOGY_START_YEAR = 1995
CLIMATOLOGY_END_YEAR = 2024
CLIMATOLOGY_WINDOW_DAYS = 7  # circular +/- 7-day smoothing around each date
HEATWAVE_MAX_PERCENTILE = 0.90
MIN_ANOMALY_C = 1.0

RAW_COLUMNS = [
    "YEAR",
    "DOY",
    "T2M",
    "T2M_MAX",
    "T2M_MIN",
    "T2M_RANGE",
    "RH2M",
    "PRECTOTCORR",
    "WS2M",
]

# These are exactly the project input feature names, plus lagged temperatures.
FEATURE_COLUMNS = [
    "T2M_MAX",
    "T2M_MIN",
    "T2M_RANGE",
    "RH2M",
    "PRECTOTCORR",
    "WS2M",
    *[f"T2M_lag{i}" for i in range(1, 8)],
    "T2M_climatology_mean",
    "day_of_year",
]

TARGET_COLUMNS = ["temp_anomaly", "heatwave_alert"]


def build_dates(df: pd.DataFrame) -> pd.DataFrame:
    """Create and validate continuous daily dates from YEAR and DOY."""
    out = df.copy()

    for col in RAW_COLUMNS:
        out[col] = pd.to_numeric(out[col], errors="coerce")

    if out[RAW_COLUMNS].isna().any().any():
        bad_counts = out[RAW_COLUMNS].isna().sum()
        raise ValueError(
            "Missing or non-numeric values found:\n"
            + bad_counts[bad_counts > 0].to_string()
        )

    if not np.all(out["YEAR"] == out["YEAR"].astype(int)):
        raise ValueError("YEAR contains non-integer values.")
    if not np.all(out["DOY"] == out["DOY"].astype(int)):
        raise ValueError("DOY contains non-integer values.")

    out["YEAR"] = out["YEAR"].astype(int)
    out["DOY"] = out["DOY"].astype(int)

    date_text = (
        out["YEAR"].astype(str)
        + out["DOY"].astype(str).str.zfill(3)
    )
    out["DATE"] = pd.to_datetime(date_text, format="%Y%j", errors="coerce")

    invalid = out["DATE"].isna() | (out["DATE"].dt.year != out["YEAR"])
    if invalid.any():
        raise ValueError(
            "Invalid YEAR/DOY combinations found:\n"
            + out.loc[invalid, ["YEAR", "DOY"]].head(10).to_string(index=False)
        )

    out = out.sort_values("DATE").reset_index(drop=True)

    if out["DATE"].duplicated().any():
        duplicates = out.loc[out["DATE"].duplicated(), "DATE"].head().tolist()
        raise ValueError(f"Duplicate dates found: {duplicates}")

    expected_dates = pd.date_range(out["DATE"].min(), out["DATE"].max(), freq="D")
    actual_dates = pd.DatetimeIndex(out["DATE"])
    if not actual_dates.equals(expected_dates):
        missing_dates = expected_dates.difference(actual_dates)
        raise ValueError(
            "The dataset is not continuous daily data. Missing dates include: "
            + ", ".join(str(d.date()) for d in missing_dates[:10])
        )

    # Recompute the exact range from the extrema so the derived feature is
    # internally consistent, while retaining a check against the source value.
    calculated_range = out["T2M_MAX"] - out["T2M_MIN"]
    range_error = (out["T2M_RANGE"] - calculated_range).abs()
    if (range_error > 0.02).any():
        print(
            "WARNING: Source T2M_RANGE differs from T2M_MAX - T2M_MIN "
            f"in {(range_error > 0.02).sum()} rows. Recomputing it."
        )
    out["T2M_RANGE"] = calculated_range

    # Calendar-day index aligned to leap year 2000. This keeps March 1 on the
    # same climatology index in leap years and non-leap years.
    month_day = out["DATE"].dt.strftime("%m-%d")
    out["CAL_DAY"] = pd.to_datetime("2000-" + month_day).dt.day_of_year
    return out


def build_30_year_climatology(df: pd.DataFrame) -> pd.DataFrame:
    """Build smoothed daily T2M normals and T2M_MAX 90th-percentile thresholds."""
    reference_data = df[
        df["YEAR"].between(CLIMATOLOGY_START_YEAR, CLIMATOLOGY_END_YEAR)
    ].copy()

    expected_years = set(range(CLIMATOLOGY_START_YEAR, CLIMATOLOGY_END_YEAR + 1))
    actual_years = set(reference_data["YEAR"].unique())
    missing_years = sorted(expected_years - actual_years)
    if missing_years:
        raise ValueError(
            "The 30-year climatology requires every year from "
            f"{CLIMATOLOGY_START_YEAR} to {CLIMATOLOGY_END_YEAR}. "
            f"Missing years: {missing_years}"
        )

    rows: list[dict[str, float | int]] = []
    calendar_length = 366

    for calendar_day in range(1, calendar_length + 1):
        # Circular day distance handles the December/January boundary.
        distance = (
            (reference_data["CAL_DAY"] - calendar_day + calendar_length / 2)
            % calendar_length
        ) - calendar_length / 2
        sample = reference_data.loc[distance.abs() <= CLIMATOLOGY_WINDOW_DAYS]

        rows.append(
            {
                "CAL_DAY": calendar_day,
                "T2M_climatology_mean": float(sample["T2M"].mean()),
                "T2M_MAX_q90": float(
                    sample["T2M_MAX"].quantile(HEATWAVE_MAX_PERCENTILE)
                ),
                "REFERENCE_OBSERVATIONS": int(len(sample)),
            }
        )

    reference = pd.DataFrame(rows)
    required = ["T2M_climatology_mean", "T2M_MAX_q90"]
    if reference[required].isna().any().any():
        raise ValueError("Could not calculate all 366 daily climatology values.")

    return reference


def create_forecast_dataset(
    df: pd.DataFrame, reference: pd.DataFrame
) -> pd.DataFrame:
    """Create issue-day features and next-day anomaly/heatwave-proxy targets."""
    out = df.copy()

    # For a forecast issued after observing day D:
    # lag1 = T2M on D, lag2 = T2M on D-1, ..., lag7 = T2M on D-6.
    for lag in range(1, 8):
        out[f"T2M_lag{lag}"] = out["T2M"].shift(lag - 1)

    # The forecast target is the following calendar day (D+1).
    out["target_date"] = out["DATE"].shift(-1)
    out["target_T2M"] = out["T2M"].shift(-1)
    out["target_T2M_MAX"] = out["T2M_MAX"].shift(-1)
    out["target_CAL_DAY"] = out["CAL_DAY"].shift(-1)
    out["day_of_year"] = out["target_CAL_DAY"]

    # Attach climatology for the target day, not the forecast issue day.
    reference_map = reference.set_index("CAL_DAY")
    out["T2M_climatology_mean"] = out["target_CAL_DAY"].map(
        reference_map["T2M_climatology_mean"]
    )
    out["target_T2M_MAX_q90"] = out["target_CAL_DAY"].map(
        reference_map["T2M_MAX_q90"]
    )

    # Regression target: next-day temperature deviation from its daily normal.
    out["temp_anomaly"] = out["target_T2M"] - out["T2M_climatology_mean"]

    # Provisional daily high-heat proxy. No location-specific official criteria
    # or event labels are supplied with this dataset.
    out["heatwave_alert"] = (
        (out["target_T2M_MAX"] >= out["target_T2M_MAX_q90"])
        & (out["temp_anomaly"] >= MIN_ANOMALY_C)
    ).astype("int64")

    # Keep only rows with all seven historical temperatures and a next-day target.
    needed = FEATURE_COLUMNS + TARGET_COLUMNS + [
        "target_date",
        "target_T2M",
        "target_T2M_MAX",
        "target_T2M_MAX_q90",
    ]
    engineered = out.dropna(subset=needed).copy()

    # The source date and target date must be exactly one day apart.
    day_gap = (engineered["target_date"] - engineered["DATE"]).dt.days
    if not (day_gap == 1).all():
        raise ValueError("Found rows where target_date is not exactly one day after DATE.")

    # Ensure every model input is available at forecast issue time. The future
    # target measurements are retained only for label auditing, never as features.
    output_columns = (
        ["DATE", "target_date"]
        + FEATURE_COLUMNS
        + TARGET_COLUMNS
        + ["target_T2M", "target_T2M_MAX", "target_T2M_MAX_q90"]
    )
    return engineered[output_columns].reset_index(drop=True)


def main() -> int:
    print("\nHEATWAVE AI - FEATURE ENGINEERING")
    print("=" * 68)
    print(f"Loading dataset: {DATA_PATH}")

    if not DATA_PATH.is_file():
        print("ERROR: assignment.csv was not found.")
        print("Expected location: ML_Development/dataset/assignment.csv")
        return 1

    raw = pd.read_csv(DATA_PATH)
    missing_columns = [column for column in RAW_COLUMNS if column not in raw.columns]
    if missing_columns:
        print(f"ERROR: Missing required columns: {missing_columns}")
        return 1

    data = build_dates(raw)
    reference = build_30_year_climatology(data)
    engineered = create_forecast_dataset(data, reference)

    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    EVALUATION_DIR.mkdir(parents=True, exist_ok=True)

    dataset_path = PROCESSED_DIR / "heatwave_feature_engineered_1day.csv"
    climatology_path = PROCESSED_DIR / "climatology_30yr_reference.csv"
    summary_path = EVALUATION_DIR / "03_feature_engineering_summary.txt"
    metadata_path = EVALUATION_DIR / "03_feature_metadata.json"

    engineered.to_csv(dataset_path, index=False)
    reference.to_csv(climatology_path, index=False)

    positives = int(engineered["heatwave_alert"].sum())
    negative_count = int((engineered["heatwave_alert"] == 0).sum())

    metadata = {
        "task": "one_day_ahead_forecasting",
        "forecast_definition": "Features use observations through DATE; targets describe target_date = DATE + 1 day.",
        "feature_columns": FEATURE_COLUMNS,
        "target_columns": TARGET_COLUMNS,
        "climatology_period": [CLIMATOLOGY_START_YEAR, CLIMATOLOGY_END_YEAR],
        "climatology_window_days_each_side": CLIMATOLOGY_WINDOW_DAYS,
        "heatwave_alert_definition": (
            "Provisional daily high-heat proxy: next-day T2M_MAX >= the "
            "30-year daily T2M_MAX 90th percentile AND next-day temp_anomaly >= +1.0 C. "
            "Not an official location-specific heatwave event label."
        ),
        "heatwave_max_percentile": HEATWAVE_MAX_PERCENTILE,
        "minimum_anomaly_c": MIN_ANOMALY_C,
        "lag_definition": "T2M_lag1 is the most recent observed T2M on DATE; T2M_lag7 is T2M six days before DATE.",
        "rows_before_lag_and_target_drop": int(len(data)),
        "rows_after_engineering": int(len(engineered)),
    }
    metadata_path.write_text(json.dumps(metadata, indent=2), encoding="utf-8")

    lines = [
        "HEATWAVE AI - FEATURE ENGINEERING SUMMARY",
        "=" * 58,
        f"Source rows: {len(data):,}",
        f"Engineered rows: {len(engineered):,}",
        f"Issue dates: {engineered['DATE'].min().date()} to {engineered['DATE'].max().date()}",
        f"Target dates: {engineered['target_date'].min().date()} to {engineered['target_date'].max().date()}",
        "",
        "FORECAST DESIGN",
        "Each row uses observations available through DATE to predict DATE + 1 day.",
        "T2M_lag1 = T2M on DATE; T2M_lag7 = T2M six days before DATE.",
        "",
        "30-YEAR DAILY CLIMATOLOGY",
        f"Reference years: {CLIMATOLOGY_START_YEAR}-{CLIMATOLOGY_END_YEAR} (30 years)",
        f"Smoothing window: +/- {CLIMATOLOGY_WINDOW_DAYS} calendar days",
        "",
        "MODEL INPUT FEATURES",
        *FEATURE_COLUMNS,
        "",
        "TARGETS",
        "temp_anomaly = next-day T2M - next-day T2M_climatology_mean",
        "heatwave_alert = 1 when next-day T2M_MAX >= daily q90 AND anomaly >= +1.0 C",
        "",
        "HEATWAVE LABEL COUNTS (PROVISIONAL PROXY)",
        f"Positive (1): {positives:,} ({positives / len(engineered):.2%})",
        f"Negative (0): {negative_count:,} ({negative_count / len(engineered):.2%})",
        "",
        "IMPORTANT LIMITATION",
        "The CSV does not provide verified location/source metadata or official heatwave labels.",
        "heatwave_alert is a dataset-relative daily high-heat proxy, not an official heatwave event.",
        "Future target measurements are retained for audit only and are NOT in FEATURE_COLUMNS.",
    ]
    summary_path.write_text("\n".join(lines), encoding="utf-8")

    print(f"Rows loaded: {len(data):,}")
    print(f"Rows after 7 lags + next-day target: {len(engineered):,}")
    print(f"Climatology reference: {CLIMATOLOGY_START_YEAR}-{CLIMATOLOGY_END_YEAR}")
    print(f"Input feature count: {len(FEATURE_COLUMNS)}")
    print(f"Heatwave proxy positives: {positives:,} ({positives / len(engineered):.2%})")
    print("\nSAVED FILES")
    print(f"  Feature dataset : {dataset_path}")
    print(f"  Climatology     : {climatology_path}")
    print(f"  Summary         : {summary_path}")
    print(f"  Metadata        : {metadata_path}")
    print("\nFeature engineering completed successfully.")
    print("Note: heatwave_alert is a provisional daily high-heat proxy, not an official event label.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        print("\nStopped by user.")
        raise SystemExit(130)
