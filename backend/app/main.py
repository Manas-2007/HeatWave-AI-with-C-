from __future__ import annotations

import calendar
import json
import math
from datetime import date, timedelta
from pathlib import Path
from typing import Any

import joblib
import pandas as pd
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, Field, model_validator

# Project layout:
# ML_Development/
#   dataset/processed/climatology_30yr_reference.csv
#   models/forecast_anomaly_best.joblib
#   models/forecast_heatwave_best.joblib
#   models/forecast_model_metadata.json
#   backend/app/main.py
ML_ROOT = Path(__file__).resolve().parents[2]
MODEL_DIR = ML_ROOT / "models"

FORECAST_REGRESSION_MODEL_PATH = MODEL_DIR / "forecast_anomaly_best.joblib"
FORECAST_CLASSIFICATION_MODEL_PATH = MODEL_DIR / "forecast_heatwave_best.joblib"
FORECAST_METADATA_PATH = MODEL_DIR / "forecast_model_metadata.json"
FORECAST_CLIMATOLOGY_PATH = (
    ML_ROOT / "dataset" / "processed" / "climatology_30yr_reference.csv"
)

EXPECTED_FORECAST_FEATURES = [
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

FORECAST_NOTE = (
    "The heatwave output is a provisional dataset-relative daily high-heat proxy, "
    "not an official location-specific meteorological heatwave warning. "
    "The model score is not guaranteed to be a calibrated probability."
)


def load_forecast_artifacts() -> tuple[Any, Any, pd.DataFrame, dict[str, Any]]:
    """Load only the two models used by the app's next-day forecast endpoint."""
    required_paths = [
        FORECAST_REGRESSION_MODEL_PATH,
        FORECAST_CLASSIFICATION_MODEL_PATH,
        FORECAST_METADATA_PATH,
        FORECAST_CLIMATOLOGY_PATH,
    ]
    missing = [str(path) for path in required_paths if not path.is_file()]
    if missing:
        raise RuntimeError(
            "Required next-day forecast files are missing:\n- "
            + "\n- ".join(missing)
        )

    regression_model = joblib.load(FORECAST_REGRESSION_MODEL_PATH)
    classification_model = joblib.load(FORECAST_CLASSIFICATION_MODEL_PATH)
    metadata = json.loads(FORECAST_METADATA_PATH.read_text(encoding="utf-8"))
    climatology = pd.read_csv(FORECAST_CLIMATOLOGY_PATH).set_index("CAL_DAY")

    if metadata.get("task") != "one_day_ahead_forecasting":
        raise RuntimeError("Forecast metadata does not describe a one-day-ahead task.")

    if metadata.get("regression_features") != EXPECTED_FORECAST_FEATURES:
        raise RuntimeError("Forecast regression feature order does not match this API.")
    if metadata.get("classification_features") != EXPECTED_FORECAST_FEATURES:
        raise RuntimeError("Forecast classification feature order does not match this API.")

    for model_name, model in [
        ("forecast regression", regression_model),
        ("forecast classification", classification_model),
    ]:
        saved_features = getattr(model, "feature_names_in_", None)
        if saved_features is not None and list(saved_features) != EXPECTED_FORECAST_FEATURES:
            raise RuntimeError(
                f"The {model_name} model's saved feature order does not match forecast metadata."
            )

    required_columns = {"T2M_climatology_mean", "T2M_MAX_q90"}
    if not required_columns.issubset(climatology.columns):
        raise RuntimeError("30-year forecast climatology is missing required columns.")
    if climatology.index.has_duplicates or len(climatology) != 366:
        raise RuntimeError("Forecast climatology must contain exactly 366 unique calendar days.")

    threshold = metadata.get("classification_threshold_selected_on_validation")
    if threshold is None or not 0.0 <= float(threshold) <= 1.0:
        raise RuntimeError("Invalid forecast classification threshold in metadata.")

    return regression_model, classification_model, climatology, metadata


# Load only the two forecast models required by the Android app.
try:
    (
        forecast_regression_model,
        forecast_classification_model,
        forecast_climatology,
        forecast_model_metadata,
    ) = load_forecast_artifacts()
except Exception as exc:
    raise RuntimeError(
        f"HeatWave AI forecast backend could not load its trained artifacts: {exc}"
    ) from exc


class ForecastInput(BaseModel):
    """Weather inputs available on issue date D for predicting date D+1."""

    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    year: int = Field(alias="YEAR", ge=1995, le=2100)
    doy: int = Field(alias="DOY", ge=1, le=366)
    t2m_max: float = Field(alias="T2M_MAX", allow_inf_nan=False)
    t2m_min: float = Field(alias="T2M_MIN", allow_inf_nan=False)
    t2m_range: float | None = Field(default=None, alias="T2M_RANGE", ge=0, allow_inf_nan=False)
    rh2m: float = Field(alias="RH2M", ge=0, le=100, allow_inf_nan=False)
    prectotcorr: float = Field(alias="PRECTOTCORR", ge=0, allow_inf_nan=False)
    ws2m: float = Field(alias="WS2M", ge=0, allow_inf_nan=False)
    t2m_lag1: float = Field(alias="T2M_lag1", allow_inf_nan=False)
    t2m_lag2: float = Field(alias="T2M_lag2", allow_inf_nan=False)
    t2m_lag3: float = Field(alias="T2M_lag3", allow_inf_nan=False)
    t2m_lag4: float = Field(alias="T2M_lag4", allow_inf_nan=False)
    t2m_lag5: float = Field(alias="T2M_lag5", allow_inf_nan=False)
    t2m_lag6: float = Field(alias="T2M_lag6", allow_inf_nan=False)
    t2m_lag7: float = Field(alias="T2M_lag7", allow_inf_nan=False)

    @model_validator(mode="after")
    def validate_forecast_inputs(self) -> "ForecastInput":
        max_doy = 366 if calendar.isleap(self.year) else 365
        if self.doy > max_doy:
            raise ValueError(f"DOY must be between 1 and {max_doy} for year {self.year}.")
        if self.t2m_max < self.t2m_min:
            raise ValueError("T2M_MAX cannot be lower than T2M_MIN.")
        if not self.t2m_min <= self.t2m_lag1 <= self.t2m_max:
            raise ValueError("T2M_lag1 must be between T2M_MIN and T2M_MAX for the issue date.")

        calculated_range = self.t2m_max - self.t2m_min
        if self.t2m_range is not None and not math.isclose(
            self.t2m_range, calculated_range, rel_tol=0.0, abs_tol=0.05
        ):
            raise ValueError(
                "T2M_RANGE must equal T2M_MAX - T2M_MIN "
                f"({calculated_range:.2f} °C)."
            )
        return self


def date_from_year_doy(year: int, doy: int) -> date:
    max_doy = 366 if calendar.isleap(year) else 365
    if not 1 <= doy <= max_doy:
        raise HTTPException(
            status_code=422,
            detail=f"DOY must be between 1 and {max_doy} for year {year}.",
        )
    return date(year, 1, 1) + timedelta(days=doy - 1)


def calendar_day_2000(value: date) -> int:
    """Align month/day to leap year 2000, as done during feature engineering."""
    return date(2000, value.month, value.day).timetuple().tm_yday


def make_forecast_model_row(
    payload: ForecastInput, target_calendar_day: int
) -> pd.DataFrame:
    if target_calendar_day not in forecast_climatology.index:
        raise HTTPException(
            status_code=500,
            detail=f"No 30-year climatology reference for day {target_calendar_day}.",
        )

    reference_row = forecast_climatology.loc[target_calendar_day]
    feature_values: dict[str, float] = {
        "T2M_MAX": payload.t2m_max,
        "T2M_MIN": payload.t2m_min,
        "T2M_RANGE": payload.t2m_max - payload.t2m_min,
        "RH2M": payload.rh2m,
        "PRECTOTCORR": payload.prectotcorr,
        "WS2M": payload.ws2m,
        "T2M_lag1": payload.t2m_lag1,
        "T2M_lag2": payload.t2m_lag2,
        "T2M_lag3": payload.t2m_lag3,
        "T2M_lag4": payload.t2m_lag4,
        "T2M_lag5": payload.t2m_lag5,
        "T2M_lag6": payload.t2m_lag6,
        "T2M_lag7": payload.t2m_lag7,
        "T2M_climatology_mean": float(reference_row["T2M_climatology_mean"]),
        "day_of_year": float(target_calendar_day),
    }
    return pd.DataFrame(
        [[feature_values[name] for name in EXPECTED_FORECAST_FEATURES]],
        columns=EXPECTED_FORECAST_FEATURES,
    )


app = FastAPI(
    title="HeatWave AI API",
    description="Next-day heatwave and temperature-anomaly forecasting API.",
    version="0.3.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["GET", "POST"],
    allow_headers=["*"],
)


@app.get("/")
def root() -> dict[str, str]:
    return {
        "message": "HeatWave AI forecast backend is running.",
        "docs": "/docs",
        "health": "/health",
        "forecast_endpoint": "/forecast/next-day",
    }


@app.get("/health")
def health() -> dict[str, Any]:
    return {
        "status": "healthy",
        "forecast_models_loaded": (
            forecast_regression_model is not None
            and forecast_classification_model is not None
        ),
        "forecast_type": "one_day_ahead_forecasting",
        "forecast_regression_model": forecast_model_metadata.get("regression_model"),
        "forecast_classification_model": forecast_model_metadata.get("classification_model"),
        "forecast_classification_threshold": forecast_model_metadata.get(
            "classification_threshold_selected_on_validation"
        ),
        "forecast_climatology_loaded": not forecast_climatology.empty,
        "target_note": FORECAST_NOTE,
    }


@app.post("/forecast/next-day")
def forecast_next_day(payload: ForecastInput) -> dict[str, Any]:
    issue_date = date_from_year_doy(payload.year, payload.doy)
    target_date = issue_date + timedelta(days=1)
    target_calendar_day = calendar_day_2000(target_date)

    model_input = make_forecast_model_row(payload, target_calendar_day)

    try:
        predicted_anomaly = float(forecast_regression_model.predict(model_input)[0])
        class_probabilities = forecast_classification_model.predict_proba(model_input)[0]
        positive_class_index = list(forecast_classification_model.classes_).index(1)
        heat_score = float(class_probabilities[positive_class_index])
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Forecast prediction failed: {exc}") from exc

    if not math.isfinite(predicted_anomaly) or not math.isfinite(heat_score):
        raise HTTPException(status_code=500, detail="Forecast model returned a non-finite result.")

    threshold = float(
        forecast_model_metadata["classification_threshold_selected_on_validation"]
    )
    reference_row = forecast_climatology.loc[target_calendar_day]
    reference_normal = float(reference_row["T2M_climatology_mean"])
    reference_max_q90 = float(reference_row["T2M_MAX_q90"])
    heat_alert = heat_score >= threshold

    return {
        "status": "success",
        "prediction_type": "one_day_ahead_forecast",
        "issue_date": issue_date.isoformat(),
        "forecast_date": target_date.isoformat(),
        "models": {
            "regression": forecast_model_metadata.get("regression_model"),
            "classification": forecast_model_metadata.get("classification_model"),
            "feature_mode": "seasonal",
        },
        "input_features": {
            "T2M_MAX": payload.t2m_max,
            "T2M_MIN": payload.t2m_min,
            "T2M_RANGE": round(payload.t2m_max - payload.t2m_min, 4),
            "RH2M": payload.rh2m,
            "PRECTOTCORR": payload.prectotcorr,
            "WS2M": payload.ws2m,
            "T2M_lag1": payload.t2m_lag1,
            "T2M_lag2": payload.t2m_lag2,
            "T2M_lag3": payload.t2m_lag3,
            "T2M_lag4": payload.t2m_lag4,
            "T2M_lag5": payload.t2m_lag5,
            "T2M_lag6": payload.t2m_lag6,
            "T2M_lag7": payload.t2m_lag7,
            "T2M_climatology_mean": round(reference_normal, 3),
            "day_of_year": target_calendar_day,
        },
        "reference": {
            "T2M_climatology_mean_C": round(reference_normal, 3),
            "T2M_MAX_q90_C": round(reference_max_q90, 3),
        },
        "results": {
            "predicted_next_day_temperature_anomaly_C": round(predicted_anomaly, 3),
            "heatwave_proxy_score": round(heat_score, 5),
            "heatwave_proxy_score_percent": round(heat_score * 100.0, 2),
            "classification_threshold": round(threshold, 5),
            "heatwave_proxy_alert": bool(heat_alert),
        },
        "model_note": (
            str(forecast_model_metadata.get("label_warning", FORECAST_NOTE))
            + " The score should be treated as a model score, not a calibrated probability."
        ),
    }
