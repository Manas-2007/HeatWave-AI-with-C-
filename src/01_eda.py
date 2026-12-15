from pathlib import Path
import sys
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns


# -----------------------------------------------------------------------------
# 1. Paths and configuration
# -----------------------------------------------------------------------------
PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = PROJECT_ROOT / "dataset" / "assignment.csv"
OUTPUT_DIR = PROJECT_ROOT / "evaluation" / "eda"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

EXPECTED_COLUMNS = [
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

WEATHER_COLUMNS = [
    "T2M",
    "T2M_MAX",
    "T2M_MIN",
    "T2M_RANGE",
    "RH2M",
    "PRECTOTCORR",
    "WS2M",
]

sns.set_theme(style="whitegrid", context="notebook", palette="viridis")


def section(title: str) -> None:
    print("\n" + "=" * 72)
    print(title)
    print("=" * 72)


def main() -> None:
    # -------------------------------------------------------------------------
    # 2. Load and validate the dataset structure
    # -------------------------------------------------------------------------
    section("1. LOADING DATASET")

    if not DATA_PATH.exists():
        print(f"ERROR: Dataset not found at:\n{DATA_PATH}")
        print("Place assignment.csv inside the ML_Development/dataset folder.")
        sys.exit(1)

    df = pd.read_csv(DATA_PATH)
    print(f"File: {DATA_PATH}")
    print(f"Shape: {df.shape[0]:,} rows x {df.shape[1]} columns")

    missing_columns = [column for column in EXPECTED_COLUMNS if column not in df.columns]
    extra_columns = [column for column in df.columns if column not in EXPECTED_COLUMNS]

    if missing_columns:
        print(f"ERROR: Required columns are missing: {missing_columns}")
        sys.exit(1)

    if extra_columns:
        print(f"Additional columns found: {extra_columns}")

    # Keep the expected nine dataset features in a consistent order.
    df = df[EXPECTED_COLUMNS].copy()

    # -------------------------------------------------------------------------
    # 3. First look at rows, types, missing data and duplicates
    # -------------------------------------------------------------------------
    section("2. FIRST LOOK")
    print("\nFirst five rows:")
    print(df.head().to_string(index=False))

    print("\nLast five rows:")
    print(df.tail().to_string(index=False))

    print("\nData types:")
    print(df.dtypes.to_string())

    print("\nMissing values per column:")
    print(df.isna().sum().to_string())
    print(f"\nTotal missing cells: {int(df.isna().sum().sum()):,}")

    duplicate_rows = int(df.duplicated().sum())
    duplicate_year_doy = int(df.duplicated(subset=["YEAR", "DOY"]).sum())
    print(f"Duplicate full rows: {duplicate_rows:,}")
    print(f"Duplicate YEAR + DOY combinations: {duplicate_year_doy:,}")

    # -------------------------------------------------------------------------
    # 4. Build a calendar date for analysis (not an extra model feature)
    # -------------------------------------------------------------------------
    section("3. DATE COVERAGE AND CONTINUITY")

    # DAY-OF-YEAR is converted to a date using each row's year.
    df["DATE"] = (
        pd.to_datetime(df["YEAR"].astype(str), format="%Y")
        + pd.to_timedelta(df["DOY"] - 1, unit="D")
    )

    first_date = df["DATE"].min()
    last_date = df["DATE"].max()
    expected_days = len(pd.date_range(first_date, last_date, freq="D"))
    observed_days = df["DATE"].nunique()
    missing_calendar_days = expected_days - observed_days

    print(f"First date: {first_date.date()}")
    print(f"Last date:  {last_date.date()}")
    print(f"Unique dates: {observed_days:,}")
    print(f"Expected daily dates in this span: {expected_days:,}")
    print(f"Missing calendar dates in this span: {missing_calendar_days:,}")

    invalid_doy = int((~df["DOY"].between(1, 366)).sum())
    print(f"Rows with DOY outside 1..366: {invalid_doy:,}")

    # -------------------------------------------------------------------------
    # 5. Basic physical and feature-consistency checks
    # -------------------------------------------------------------------------
    section("4. BASIC DATA CONSISTENCY CHECKS")

    calculated_range = df["T2M_MAX"] - df["T2M_MIN"]
    range_difference = (df["T2M_RANGE"] - calculated_range).abs()
    range_mismatch = int((range_difference > 0.02).sum())

    t2m_outside_daily_extremes = int(
        (~df["T2M"].between(df["T2M_MIN"], df["T2M_MAX"])).sum()
    )
    humidity_outside_percent = int((~df["RH2M"].between(0, 100)).sum())
    negative_precipitation = int((df["PRECTOTCORR"] < 0).sum())
    negative_wind = int((df["WS2M"] < 0).sum())

    checks = {
        "T2M_RANGE differs from T2M_MAX - T2M_MIN by more than 0.02": range_mismatch,
        "T2M outside T2M_MIN..T2M_MAX": t2m_outside_daily_extremes,
        "RH2M outside 0..100 percent": humidity_outside_percent,
        "Negative PRECTOTCORR values": negative_precipitation,
        "Negative WS2M values": negative_wind,
    }

    for label, count in checks.items():
        print(f"{label}: {count:,}")

    print("\nNote: These are screening checks, not proof that every value is meteorologically valid.")

    # -------------------------------------------------------------------------
    # 6. Descriptive statistics
    # -------------------------------------------------------------------------
    section("5. DESCRIPTIVE STATISTICS")
    print(df[WEATHER_COLUMNS].describe().round(3).to_string())

    # Show the largest precipitation observations for later review.
    print("\nTop 10 precipitation observations:")
    top_precipitation = df.nlargest(10, "PRECTOTCORR")[
        ["DATE", "PRECTOTCORR", "T2M", "T2M_MAX", "RH2M"]
    ]
    print(top_precipitation.to_string(index=False))

    # -------------------------------------------------------------------------
    # 7. Aggregate patterns by year and calendar month
    # -------------------------------------------------------------------------
    section("6. YEARLY AND MONTHLY TEMPERATURE PATTERNS")

    yearly = (
        df.groupby("YEAR", as_index=False)
        .agg(
            mean_T2M=("T2M", "mean"),
            mean_T2M_MAX=("T2M_MAX", "mean"),
            mean_T2M_MIN=("T2M_MIN", "mean"),
            highest_T2M_MAX=("T2M_MAX", "max"),
        )
    )

    monthly = (
        df.assign(MONTH=df["DATE"].dt.month)
        .groupby("MONTH", as_index=False)
        .agg(
            mean_T2M=("T2M", "mean"),
            mean_T2M_MAX=("T2M_MAX", "mean"),
            mean_T2M_MIN=("T2M_MIN", "mean"),
        )
    )

    print("Yearly mean T2M (first and last five years):")
    print(pd.concat([yearly.head(), yearly.tail()]).to_string(index=False))

    print("\nAverage temperatures by calendar month:")
    print(monthly.round(2).to_string(index=False))

    # -------------------------------------------------------------------------
    # 8. Visual 1: feature distributions
    # -------------------------------------------------------------------------
    section("7. CREATING EDA CHARTS")

    fig1, axes = plt.subplots(3, 3, figsize=(15, 11))
    axes = axes.flatten()

    for index, column in enumerate(WEATHER_COLUMNS):
        sns.histplot(
            data=df,
            x=column,
            bins=35,
            kde=True,
            ax=axes[index],
            color=sns.color_palette("viridis", n_colors=7)[index],
        )
        axes[index].set_title(f"Distribution of {column}", fontsize=11, weight="bold")
        axes[index].set_xlabel(column)
        axes[index].set_ylabel("Number of days")

    for index in range(len(WEATHER_COLUMNS), len(axes)):
        axes[index].axis("off")

    fig1.suptitle("Weather Feature Distributions", fontsize=17, weight="bold")
    fig1.tight_layout()
    fig1.savefig(OUTPUT_DIR / "01_feature_distributions.png", dpi=160, bbox_inches="tight")

    # -------------------------------------------------------------------------
    # 9. Visual 2: yearly average temperatures
    # -------------------------------------------------------------------------
    fig2, ax2 = plt.subplots(figsize=(13, 5.5))
    ax2.plot(yearly["YEAR"], yearly["mean_T2M"], marker="o", markersize=3,
             linewidth=2, label="Annual mean T2M")
    ax2.plot(yearly["YEAR"], yearly["mean_T2M_MAX"], marker="o", markersize=3,
             linewidth=2, label="Annual mean T2M_MAX")
    ax2.set_title("Annual Average Temperature (1995–2025)", fontsize=15, weight="bold")
    ax2.set_xlabel("Year")
    ax2.set_ylabel("Temperature (°C)")
    ax2.legend()
    ax2.grid(alpha=0.25)
    fig2.tight_layout()
    fig2.savefig(OUTPUT_DIR / "02_annual_temperature_trend.png", dpi=160, bbox_inches="tight")

    # -------------------------------------------------------------------------
    # 10. Visual 3: average temperature by calendar month
    # -------------------------------------------------------------------------
    fig3, ax3 = plt.subplots(figsize=(12, 5.5))
    month_names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                   "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    ax3.plot(monthly["MONTH"], monthly["mean_T2M"], marker="o", linewidth=2.5,
             label="Mean T2M")
    ax3.plot(monthly["MONTH"], monthly["mean_T2M_MAX"], marker="o", linewidth=2,
             label="Mean T2M_MAX")
    ax3.plot(monthly["MONTH"], monthly["mean_T2M_MIN"], marker="o", linewidth=2,
             label="Mean T2M_MIN")
    ax3.set_xticks(range(1, 13), month_names)
    ax3.set_title("Average Temperature Pattern by Calendar Month", fontsize=15, weight="bold")
    ax3.set_xlabel("Calendar month")
    ax3.set_ylabel("Temperature (°C)")
    ax3.legend()
    ax3.grid(alpha=0.25)
    fig3.tight_layout()
    fig3.savefig(OUTPUT_DIR / "03_monthly_temperature_pattern.png", dpi=160, bbox_inches="tight")

    # -------------------------------------------------------------------------
    # 11. Visual 4: weather-feature correlation matrix
    # -------------------------------------------------------------------------
    correlation = df[WEATHER_COLUMNS].corr(numeric_only=True)

    fig4, ax4 = plt.subplots(figsize=(10, 8))
    sns.heatmap(
        correlation,
        annot=True,
        fmt=".2f",
        cmap="vlag",
        center=0,
        linewidths=0.5,
        square=True,
        ax=ax4,
    )
    ax4.set_title("Correlation Between Weather Features", fontsize=15, weight="bold")
    fig4.tight_layout()
    fig4.savefig(OUTPUT_DIR / "04_weather_feature_correlation.png", dpi=160, bbox_inches="tight")

    print(f"\nEDA charts saved to:\n{OUTPUT_DIR}")
    print("\nEDA completed. No target labels were created and no model was trained.")

    plt.show()


if __name__ == "__main__":
    main()
