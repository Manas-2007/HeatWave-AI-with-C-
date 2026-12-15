# 🌡️ HeatWaveAI

### AI-Powered Heatwave Prediction & Temperature Anomaly Detection

HeatWaveAI is an end-to-end machine learning project that combines climate data analysis, predictive modelling, a cloud-hosted REST API, and a native C++ Qt-based Android application.

## 📲 Download Android App

[⬇️ Download HeatWaveAI APK](https://drive.google.com/file/d/1NCLP8rcMNZVzDacYin2Ynnut67NKgPNn/view?usp=sharing)

Download the APK, enable installation from your browser when prompted, and install it on your Android device.

## 🚀 Features

- Next-day temperature anomaly forecasting.
- Heatwave classification using machine learning.
- Live weather dashboard and 7-day forecast.
- AI prediction results and model scores.
- Local user registration and login.
- Prediction history and CSV export.
- Native Android application with Qt Quick/QML.
- Cloud-hosted prediction API.

## 🧠 Machine Learning Models

| Task | Algorithm |
|---|---|
| Temperature Anomaly Forecasting | Linear Regression |
| Heatwave Classification | XGBoost |

The forecasting system uses 15 meteorological and temporal features, including temperature, humidity, precipitation, wind speed, and historical temperature observations.

**Note:** The heatwave output is a provisional dataset-relative high-heat proxy, not an official meteorological warning or calibrated probability.

## 🛠️ Technology Stack

| Component | Technologies |
|---|---|
| Programming | Python, C++17 |
| ML & Data Analysis | Pandas, NumPy, Scikit-learn, XGBoost |
| Backend | FastAPI, Uvicorn |
| Mobile UI | Qt 6, Qt Quick, QML |
| Build System | CMake |
| Weather Data | Open-Meteo API |
| Deployment | Render |
| Platform | Android ARM64 |

## 📂 Project Structure

```text
HeatWave-AI-with-C-
│
├── backend/             # FastAPI backend
├── dataset/             # Climate datasets
├── evaluation/          # Model evaluation
├── models/              # Trained ML models
├── src/                 # ML source code
│
├── mobile-app/          # C++ Qt Android application
│   ├── android/
│   ├── assets/
│   ├── qml/
│   ├── main.cpp
│   └── CMakeLists.txt
│
├── requirements.txt
└── README.md
```

# ⚙️ Getting Started

## 1. Clone the Repository

```bash
git clone https://github.com/Manas-2007/HeatWave-AI-with-C-.git

cd HeatWave-AI-with-C-
```

## 2. Backend Setup

Requirements: Python 3.11+ recommended.

Create and activate a virtual environment.

**Windows PowerShell:**

```powershell
python -m venv .venv

.\.venv\Scripts\Activate.ps1

python -m pip install -r requirements.txt
```

Start the local API server:

```powershell
python -m uvicorn backend.main:app --reload --host 0.0.0.0 --port 8000
```

API documentation:

```text
http://localhost:8000/docs
```

Health check:

```text
http://localhost:8000/health
```

The backend entry point is `backend.main:app`.

## 3. Mobile Application Setup

### Prerequisites

- Qt 6.12.1 with Qt Quick and Qt Network.
- Qt Creator.
- CMake.
- Android SDK and Android NDK.
- Compatible JDK (21 or later recommended for the Qt
