import QtQuick
import QtQml
import QtQuick.Controls
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: root

    // API + SCREEN STATE
    property string locationName: "Gwalior, MP"
    property string apiBaseUrl: "http://127.0.0.1:8000"

    property bool hasSubmitted: false
    property bool requestInProgress: false
    property bool hasForecastResult: false
    property var submittedFeatures: ({})
    property var forecastResult: ({})
    property string forecastDate: ""
    property string statusMessage: "Enter the weather observations and previous 6 daily mean temperatures."
    property bool statusIsError: false
    property int submissionCount: 0

    // Centralized climate-inspired palette: storm navy, rain teal,
    // sunset amber, cloud lavender and alert coral.
    readonly property color pageBackground: "#081522"
    readonly property color cardBackground: "#142536"
    readonly property color fieldBackground: "#1A2D3D"
    readonly property color mutedText: "#B6C4D0"
    readonly property color orange: "#FFAA55"
    readonly property color orangeLight: "#FFD08A"
    readonly property color successGreen: "#52D6A0"
    readonly property color dangerRed: "#FF6F78"
    readonly property color accentCyan: "#69D4D0"
    readonly property color borderColor: "#385367"
    readonly property color primaryText: "#FFF8EF"
    readonly property color secondaryText: "#B6C4D0"
    readonly property color lavender: "#B9A4FF"
    readonly property color coral: "#FF8F78"

    signal backToHomeRequested()
    signal historyRequested()
    signal predictionRequested(var features)

    function numericValue(field) {
        return Number(field.text.trim())
    }

    // Write QML execution markers into the C++ diagnostic log.
    function traceApi(message) {
        try {
            if (typeof apiClient !== "undefined" && apiClient !== null) {
                apiClient.logFromQml(message)
            } else {
                console.error("[HeatWave AI] apiClient is unavailable: " + message)
            }
        } catch (error) {
            console.error("[HeatWave AI] Diagnostic logging failed: " + String(error))
        }
    }

    function setValidationError(message, field) {
        root.traceApi("VALIDATION FAILED: " + message)
        root.statusMessage = message
        root.statusIsError = true
        if (field)
            field.forceActiveFocus()
    }


function requestNextDayForecast(requestPayload) {
    root.traceApi("requestNextDayForecast ENTERED")
    try {
        // Explicitly verify that the C++ bridge exists.
        if (typeof apiClient === "undefined" || apiClient === null) {
            root.requestInProgress = false;
            root.hasForecastResult = false;
            root.statusIsError = true;
            root.statusMessage =
                    "API bridge unavailable. Check main.cpp registration.";
            return;
        }

        var requestUrl = apiClient.baseUrl + "/forecast/next-day";

        console.log("[HeatWave AI] Backend URL: " + requestUrl);
        console.log("[HeatWave AI] Payload: "
                    + JSON.stringify(requestPayload));

        root.statusMessage = "Connecting to forecasting backend...";
        root.statusIsError = false;

        root.traceApi("CALLING postForecastJson; payload feature count="
                      + Object.keys(requestPayload).length)
        var accepted = apiClient.postForecastJson(JSON.stringify(requestPayload))

        if (accepted) {
            root.statusMessage =
                    "Request accepted. Waiting for the forecasting model...";
            root.statusIsError = false;
        } else {
            root.requestInProgress = false;
            root.hasForecastResult = false;
            root.statusIsError = true;

            if (root.statusMessage.indexOf("Forecast request failed:") !== 0) {
                root.statusMessage =
                        "API client rejected the forecast request.";
            }
        }

    } catch (error) {
        root.requestInProgress = false;
        root.hasForecastResult = false;
        root.statusIsError = true;
        root.statusMessage = "API bridge error: " + String(error);

        console.error("[HeatWave AI] API bridge exception: "
                      + String(error));
    }
}


    function submitFeatures() {
        root.traceApi("submitFeatures ENTERED; requestInProgress=" + root.requestInProgress)
        if (root.requestInProgress) {
            root.traceApi("submitFeatures BLOCKED: request already in progress")
            return
        }

        root.statusIsError = false

        var fields = [
            { name: "YEAR", field: yearInput },
            { name: "DOY", field: doyInput },
            { name: "T2M (issue-day mean / lag 1)", field: t2mInput },
            { name: "T2M_MAX", field: maxTempInput },
            { name: "T2M_MIN", field: minTempInput },
            { name: "RH2M", field: humidityInput },
            { name: "PRECTOTCORR", field: precipitationInput },
            { name: "WS2M", field: windInput },
            { name: "T2M_lag2", field: lag2Input },
            { name: "T2M_lag3", field: lag3Input },
            { name: "T2M_lag4", field: lag4Input },
            { name: "T2M_lag5", field: lag5Input },
            { name: "T2M_lag6", field: lag6Input },
            { name: "T2M_lag7", field: lag7Input }
        ]

        for (var i = 0; i < fields.length; i++) {
            var raw = fields[i].field.text.trim()
            if (raw.length === 0 || !isFinite(Number(raw))) {
                setValidationError("Enter a valid numeric value for " + fields[i].name + ".", fields[i].field)
                return
            }
        }

        var year = numericValue(yearInput)
        var doy = numericValue(doyInput)
        var t2m = numericValue(t2mInput)
        var tmax = numericValue(maxTempInput)
        var tmin = numericValue(minTempInput)
        var humidity = numericValue(humidityInput)
        var precipitation = numericValue(precipitationInput)
        var wind = numericValue(windInput)
        var lag2 = numericValue(lag2Input)
        var lag3 = numericValue(lag3Input)
        var lag4 = numericValue(lag4Input)
        var lag5 = numericValue(lag5Input)
        var lag6 = numericValue(lag6Input)
        var lag7 = numericValue(lag7Input)

        if (year < 1995 || year > 2100 || Math.floor(year) !== year) {
            setValidationError("YEAR must be a whole number between 1995 and 2100.", yearInput)
            return
        }

        var leapYear = (year % 4 === 0 && year % 100 !== 0) || (year % 400 === 0)
        var maxDoy = leapYear ? 366 : 365
        if (doy < 1 || doy > maxDoy || Math.floor(doy) !== doy) {
            setValidationError("DOY must be a whole number between 1 and " + maxDoy + " for this year.", doyInput)
            return
        }

        if (tmax < tmin) {
            setValidationError("Maximum temperature cannot be lower than minimum temperature.", maxTempInput)
            return
        }

        if (t2m < tmin || t2m > tmax) {
            setValidationError("Issue-day mean temperature must be between T2M_MIN and T2M_MAX.", t2mInput)
            return
        }

        if (humidity < 0 || humidity > 100) {
            setValidationError("Relative humidity must be between 0 and 100%.", humidityInput)
            return
        }

        if (precipitation < 0 || wind < 0) {
            setValidationError("Precipitation and wind speed cannot be negative.", precipitationInput)
            return
        }

        var lagValues = [lag2, lag3, lag4, lag5, lag6, lag7]
        for (var j = 0; j < lagValues.length; j++) {
            if (lagValues[j] < -80 || lagValues[j] > 80) {
                setValidationError("Previous daily mean temperatures must be between -80 and 80 °C.", fields[8 + j].field)
                return
            }
        }

        // Exact request schema for POST /forecast/next-day.
        // The API derives T2M_RANGE, target-day climatology and day_of_year.
        var requestPayload = {
            "YEAR": year,
            "DOY": doy,
            "T2M_MAX": tmax,
            "T2M_MIN": tmin,
            "T2M_RANGE": tmax - tmin,
            "RH2M": humidity,
            "PRECTOTCORR": precipitation,
            "WS2M": wind,
            "T2M_lag1": t2m,
            "T2M_lag2": lag2,
            "T2M_lag3": lag3,
            "T2M_lag4": lag4,
            "T2M_lag5": lag5,
            "T2M_lag6": lag6,
            "T2M_lag7": lag7
        }

        // Keep the existing history signal payload compatible.
        var historyEntry = {
            "YEAR": year,
            "DOY": doy,
            "T2M": t2m,
            "T2M_MAX": tmax,
            "T2M_MIN": tmin,
            "T2M_RANGE": tmax - tmin,
            "RH2M": humidity,
            "PRECTOTCORR": precipitation,
            "WS2M": wind,
            "T2M_lag1": t2m,
            "T2M_lag2": lag2,
            "T2M_lag3": lag3,
            "T2M_lag4": lag4,
            "T2M_lag5": lag5,
            "T2M_lag6": lag6,
            "T2M_lag7": lag7
        }

        root.traceApi("15-feature payload prepared; feature count="
                      + Object.keys(requestPayload).length)
        root.submittedFeatures = historyEntry
        root.hasSubmitted = true
        root.hasForecastResult = false
        root.forecastResult = ({})
        root.forecastDate = ""
        root.requestInProgress = true
        root.submissionCount += 1
        root.statusMessage = "Inputs validated. Sending the 15-feature request to the forecasting models..."
        root.statusIsError = false

        resultReveal.restart()
        root.predictionRequested(historyEntry)
        root.requestNextDayForecast(requestPayload)
    }

    // ATMOSPHERIC WEATHER BACKGROUND
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#101B31" }
            GradientStop { position: 0.38; color: "#102A36" }
            GradientStop { position: 0.72; color: "#172637" }
            GradientStop { position: 1.0; color: "#101827" }
        }
    }

    // Soft sunrise / cloud-light accents add colour without reducing readability.
    Rectangle {
        width: 300; height: 300; radius: 150
        x: root.width - 205; y: 38
        color: "#E98B55"; opacity: 0.11
        layer.enabled: true
    }
    Rectangle {
        width: 260; height: 260; radius: 130
        x: -145; y: root.height * 0.38
        color: "#4CBFC0"; opacity: 0.10
    }
    Rectangle {
        width: 210; height: 210; radius: 105
        x: root.width * 0.45; y: root.height * 0.72
        color: "#9276D8"; opacity: 0.07
    }

    // Fine rainfall streaks: decorative only, kept behind all content.
    Canvas {
        id: rainfallTexture
        anchors.fill: parent
        opacity: 0.34
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = "rgba(166, 218, 225, 0.22)"
            ctx.lineWidth = 1
            for (var i = 0; i < 52; ++i) {
                var x = (i * 47 + 19) % Math.max(1, width)
                var y = (i * 83 + 31) % Math.max(1, height)
                ctx.beginPath()
                ctx.moveTo(x, y)
                ctx.lineTo(x - 4, y + 13 + (i % 4) * 3)
                ctx.stroke()
            }
        }
        Component.onCompleted: requestPaint()
    }

    ScrollView {
        id: pageScroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        ScrollBar.vertical.policy: ScrollBar.AsNeeded

        Column {
            id: pageContent
            width: pageScroll.availableWidth - 30
            x: 15
            spacing: 14

            Item { width: 1; height: 10 }

            // HEADER
            Row {
                width: parent.width
                spacing: 10

                Rectangle {
                    width: 58
                    height: 58
                    radius: 18
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#FFB45F" }
                        GradientStop { position: 0.48; color: "#F47E72" }
                        GradientStop { position: 1.0; color: "#8A79D6" }
                    }
                    border.width: 1
                    border.color: "#FFD4A0"
                    anchors.verticalCenter: parent.verticalCenter

                    Canvas {
                        anchors.centerIn: parent
                        width: 42; height: 42
                        onPaint: {
                            var c = getContext("2d")
                            c.clearRect(0, 0, width, height)
                            c.lineWidth = 2
                            c.lineCap = "round"
                            c.lineJoin = "round"
                            c.strokeStyle = "#FFF9F1"
                            c.fillStyle = "rgba(255,255,255,0.16)"
                            // Cloud outline
                            c.beginPath()
                            c.moveTo(8, 24)
                            c.bezierCurveTo(3, 24, 3, 16, 10, 15)
                            c.bezierCurveTo(11, 8, 21, 7, 24, 14)
                            c.bezierCurveTo(32, 12, 36, 20, 31, 24)
                            c.closePath()
                            c.fill(); c.stroke()
                            // AI circuit nodes and connecting lines
                            c.beginPath()
                            c.moveTo(20, 20); c.lineTo(20, 29)
                            c.moveTo(20, 25); c.lineTo(13, 30)
                            c.moveTo(20, 25); c.lineTo(27, 30)
                            c.stroke()
                            ;[[20,30],[12,31],[28,31]].forEach(function(pt) {
                                c.beginPath(); c.arc(pt[0], pt[1], 2, 0, Math.PI * 2); c.fillStyle = "#FFF9F1"; c.fill()
                            })
                        }
                    }
                }

                Column {
                    width: parent.width - 69
                    spacing: 2
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        text: "HEATWAVE AI"
                        color: "#75D9D0"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.4
                    }

                    Text {
                        text: "Prediction Studio"
                        color: root.primaryText
                        font.pixelSize: 25
                        font.bold: true
                        font.letterSpacing: -0.4
                    }

                    Text {
                        text: "Rainfall • temperature • climate intelligence"
                        color: root.mutedText
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        width: parent.width
                    }
                }
            }

            Row {
                width: parent.width
                spacing: 7

                Rectangle {
                    radius: 10
                    color: "#263044"
                    border.width: 1
                    border.color: "#A17A50"
                    height: 25
                    width: 102
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Text { text: "1D"; color: root.accentCyan; font.pixelSize: 8; font.bold: true }
                        Text { text: "1 DAY AHEAD"; color: "#C9E9ED"; font.pixelSize: 8; font.bold: true }
                    }
                }

                Rectangle {
                    radius: 10
                    color: "#183A35"
                    border.width: 1
                    border.color: "#4D9A79"
                    height: 25
                    width: 91
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Text { text: "●"; color: root.successGreen; font.pixelSize: 10 }
                        Text { text: "API CONNECT"; color: "#A8E9CB"; font.pixelSize: 8; font.bold: true }
                    }
                }
            }

            // TOP FORECAST RESULT PANEL - WARM ORANGE BASE
            Rectangle {
                id: outputPanel
                width: parent.width
                radius: 22
                height: 232
                clip: true
                scale: 1.0
                border.width: 1.2
                border.color: root.hasForecastResult
                              ? (root.forecastResult.heatwave_proxy_alert ? root.dangerRed : root.successGreen)
                              : "#326174"

                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#15364A" }
                    GradientStop { position: 0.55; color: "#10283A" }
                    GradientStop { position: 1.0; color: "#0D2031" }
                }

                Rectangle {
                    width: 155
                    height: 155
                    radius: 78
                    x: outputPanel.width - 92
                    y: -80
                    color: root.hasForecastResult
                           ? (root.forecastResult.heatwave_proxy_alert ? "#9D3029" : "#187A50")
                           : "#B96A1D"
                    opacity: 0.16
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    Row {
                        width: parent.width
                        spacing: 7

                        Text {
                            text: "AI"
                            color: root.accentCyan
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "FORECAST OVERVIEW"
                            color: "#BFE8EC"
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.1
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Item { width: 1; height: 1 }

                        Rectangle {
                            height: 23
                            width: root.requestInProgress ? 93 : (root.hasForecastResult ? 76 : 86)
                            radius: 11
                            color: root.requestInProgress ? "#4A351B"
                                   : (root.hasForecastResult
                                      ? (root.forecastResult.heatwave_proxy_alert ? "#4A2022" : "#143B2B")
                                      : "#44301B")
                            border.width: 1
                            border.color: root.requestInProgress ? root.orange
                                          : (root.hasForecastResult
                                             ? (root.forecastResult.heatwave_proxy_alert ? root.dangerRed : root.successGreen)
                                             : "#C47A2B")
                            Text {
                                anchors.centerIn: parent
                                text: root.requestInProgress ? "ANALYSING"
                                      : (root.hasForecastResult
                                         ? (root.forecastResult.heatwave_proxy_alert ? "ALERT" : "SAFE")
                                         : "AWAITING")
                                color: root.requestInProgress ? "#FFD08A"
                                       : (root.hasForecastResult
                                          ? (root.forecastResult.heatwave_proxy_alert ? "#FF9B95" : "#8DE2B8")
                                          : "#FFD08A")
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: root.hasForecastResult
                              ? "Forecast for " + root.forecastDate
                              : (root.requestInProgress ? "Analysing weather patterns..." : "Your forecast starts here")
                        color: "#FFFFFF"
                        font.pixelSize: 19
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Row {
                        width: parent.width
                        spacing: 9

                        Rectangle {
                            width: (parent.width - 9) / 2
                            height: 78
                            radius: 14
                            color: "#28364A"
                            border.width: 1
                            border.color: "#C1845E"

                            Column {
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 5

                                Text {
                                    text: "TEMPERATURE ANOMALY"
                                    color: "#B5D2DF"
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Text {
                                    text: root.hasForecastResult
                                          ? ((Number(root.forecastResult.predicted_next_day_temperature_anomaly_C) >= 0 ? "+" : "")
                                             + Number(root.forecastResult.predicted_next_day_temperature_anomaly_C).toFixed(2) + " °C")
                                          : "— °C"
                                    color: "#FFB36F"
                                    font.pixelSize: 25
                                    font.bold: true
                                }
                            }
                        }

                        Rectangle {
                            width: (parent.width - 9) / 2
                            height: 78
                            radius: 14
                            color: "#26384A"
                            border.width: 1
                            border.color: root.hasForecastResult && root.forecastResult.heatwave_proxy_alert
                                          ? root.dangerRed : root.lavender

                            Column {
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 5

                                Text {
                                    text: "HEATWAVE MODEL SCORE"
                                    color: "#B5D2DF"
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Text {
                                    text: root.hasForecastResult
                                          ? Number(root.forecastResult.heatwave_proxy_score_percent).toFixed(1) + "%"
                                          : "— %"
                                    color: root.hasForecastResult && root.forecastResult.heatwave_proxy_alert
                                           ? "#FF8E87" : root.lavender
                                    font.pixelSize: 25
                                    font.bold: true
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 42
                        radius: 12
                        color: root.hasForecastResult
                               ? (root.forecastResult.heatwave_proxy_alert ? "#48252C" : "#143B37")
                               : "#163448"
                        border.width: 1
                        border.color: root.hasForecastResult
                                      ? (root.forecastResult.heatwave_proxy_alert ? root.dangerRed : root.successGreen)
                                      : "#326174"

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: root.hasForecastResult
                                      ? (root.forecastResult.heatwave_proxy_alert ? "!" : "✓")
                                      : "•"
                                color: root.hasForecastResult
                                       ? (root.forecastResult.heatwave_proxy_alert ? "#FF827A" : "#6CE0A6")
                                       : "#FFC36E"
                                font.pixelSize: 15
                                font.bold: true
                                font.family: "Roboto"
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                width: parent.width - 34
                                text: root.hasForecastResult
                                      ? (root.forecastResult.heatwave_proxy_alert
                                         ? "High-heat proxy alert detected"
                                         : "No high-heat proxy alert detected")
                                      : (root.requestInProgress ? "Waiting for the model response" : "Run a forecast to see the result")
                                color: root.hasForecastResult
                                       ? (root.forecastResult.heatwave_proxy_alert ? "#FFB0AA" : "#A6F0C8")
                                       : "#F8D6AC"
                                font.pixelSize: 10
                                font.bold: true
                                elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
            }

            Text {
                width: parent.width
                text: "The heatwave score is a model score, not a calibrated probability. The alert is based on a provisional dataset-relative high-heat proxy."
                color: "#8999AC"
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }

            // LOCATION + DATE
            Rectangle {
                width: parent.width
                radius: 18
                color: "#172A3A"
                border.width: 1
                border.color: root.borderColor
                height: 160

                Column {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 9

                    Row {
                        spacing: 7
                        Text { text: "LOC"; color: root.orangeLight; font.pixelSize: 9; font.bold: true }
                        Text { text: "LOCATION & TIME"; color: "#F4F6FA"; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.8 }
                    }

                    Rectangle {
                        width: parent.width
                        height: 31
                        radius: 9
                        color: "#142236"
                        border.width: 1
                        border.color: "#34465D"
                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            spacing: 7
                            Text { text: "●"; color: root.orange; font.pixelSize: 10; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: root.locationName; color: "#E7EDF5"; font.pixelSize: 10; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                            Item { width: 1; height: 1 }
                            Text { text: "LOCAL FORECAST"; color: "#E9B77F"; font.pixelSize: 8; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }

                    GridLayout {
                        width: parent.width
                        columns: 2
                        columnSpacing: 9
                        rowSpacing: 0

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "ISSUE YEAR"; color: "#AEBBCB"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: yearInput
                                width: parent.width
                                height: 39
                                text: "2026"
                                color: "#FFFFFF"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: IntValidator { bottom: 1995; top: 2100 }
                                background: Rectangle {
                                    radius: 9
                                    color: "#1D3040"
                                    border.width: yearInput.activeFocus ? 1.5 : 1
                                    border.color: yearInput.activeFocus ? root.orange : "#536477"
                                }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "DAY OF YEAR (DOY)"; color: "#AEBBCB"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: doyInput
                                width: parent.width
                                height: 39
                                text: "348"
                                color: "#FFFFFF"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: IntValidator { bottom: 1; top: 366 }
                                background: Rectangle {
                                    radius: 9
                                    color: "#1D3040"
                                    border.width: doyInput.activeFocus ? 1.5 : 1
                                    border.color: doyInput.activeFocus ? root.orange : "#536477"
                                }
                            }
                        }
                    }
                }
            }

            // WEATHER OBSERVATIONS
            Rectangle {
                width: parent.width
                radius: 18
                color: "#172A3A"
                border.width: 1
                border.color: root.borderColor
                height: 381

                Column {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 9

                    Row {
                        spacing: 7
                        Text { text: "WX"; color: root.accentCyan; font.pixelSize: 10; font.bold: true }
                        Column {
                            spacing: 1
                            Text { text: "WEATHER OBSERVATIONS"; color: "#F4F6FA"; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.8 }
                            Text { text: "Enter readings for the issue day"; color: "#8797AA"; font.pixelSize: 10 }
                        }
                    }

                    GridLayout {
                        width: parent.width
                        columns: 2
                        columnSpacing: 9
                        rowSpacing: 9

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "MEAN TEMP / T2M (°C)"; color: "#FFD19A"; font.pixelSize: 10; font.bold: true; font.family: "Roboto" }
                            TextField {
                                id: t2mInput
                                width: parent.width
                                height: 39
                                text: ""
                                placeholderText: "Issue-day mean"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 9; color: "#1D3040"; border.width: t2mInput.activeFocus ? 1.5 : 1; border.color: t2mInput.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "MAX TEMP (°C)"; color: "#FFD19A"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: maxTempInput
                                width: parent.width
                                height: 39
                                text: ""
                                placeholderText: "T2M_MAX"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 9; color: "#1D3040"; border.width: maxTempInput.activeFocus ? 1.5 : 1; border.color: maxTempInput.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "MIN TEMP (°C)"; color: "#C7D9F4"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: minTempInput
                                width: parent.width
                                height: 39
                                text: ""
                                placeholderText: "T2M_MIN"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 9; color: "#1D3040"; border.width: minTempInput.activeFocus ? 1.5 : 1; border.color: minTempInput.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "TEMP RANGE (°C)"; color: "#A7E8CC"; font.pixelSize: 10; font.bold: true; font.family: "Roboto" }
                            Rectangle {
                                width: parent.width
                                height: 39
                                radius: 9
                                color: "#142B27"
                                border.width: 1
                                border.color: "#2E7358"
                                Text {
                                    anchors.centerIn: parent
                                    text: {
                                        var hi = Number(maxTempInput.text)
                                        var lo = Number(minTempInput.text)
                                        if (maxTempInput.text.trim() === "" || minTempInput.text.trim() === "" || !isFinite(hi) || !isFinite(lo))
                                            return "Calculated automatically"
                                        return (hi - lo).toFixed(2) + " °C"
                                    }
                                    color: "#8FE0B7"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "HUMIDITY / RH2M (%)"; color: "#A9DAF3"; font.pixelSize: 10; font.bold: true; font.family: "Roboto" }
                            TextField {
                                id: humidityInput
                                width: parent.width
                                height: 39
                                text: ""
                                placeholderText: "0 - 100"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: DoubleValidator { bottom: 0; top: 100; decimals: 2 }
                                background: Rectangle { radius: 9; color: "#1D3040"; border.width: humidityInput.activeFocus ? 1.5 : 1; border.color: humidityInput.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "PRECIPITATION (mm)"; color: "#B9C9F5"; font.pixelSize: 10; font.bold: true; font.family: "Roboto" }
                            TextField {
                                id: precipitationInput
                                width: parent.width
                                height: 39
                                text: ""
                                placeholderText: "PRECTOTCORR"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: DoubleValidator { bottom: 0; top: 10000; decimals: 2 }
                                background: Rectangle { radius: 9; color: "#1D3040"; border.width: precipitationInput.activeFocus ? 1.5 : 1; border.color: precipitationInput.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            Layout.columnSpan: 2
                            spacing: 4
                            Text { text: "WIND SPEED / WS2M (m/s)"; color: "#A9E4DB"; font.pixelSize: 10; font.bold: true; font.family: "Roboto" }
                            TextField {
                                id: windInput
                                width: parent.width
                                height: 39
                                text: ""
                                placeholderText: "Wind speed at 2 metres"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 13
                                selectByMouse: true
                                validator: DoubleValidator { bottom: 0; top: 200; decimals: 2 }
                                background: Rectangle { radius: 9; color: "#1D3040"; border.width: windInput.activeFocus ? 1.5 : 1; border.color: windInput.activeFocus ? root.orange : "#536477" }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: "T2M is used as T2M_lag1. T2M_RANGE is calculated from maximum minus minimum temperature."
                        color: "#8797AA"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // PREVIOUS SIX DAYS
            Rectangle {
                width: parent.width
                radius: 18
                color: "#172A3A"
                border.width: 1
                border.color: root.borderColor
                height: 261

                Column {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 8

                    Row {
                        spacing: 7
                        Text { text: "6D"; color: root.accentCyan; font.pixelSize: 10; font.bold: true }
                        Column {
                            spacing: 1
                            Text { text: "PREVIOUS 6 DAYS"; color: "#F4F6FA"; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.8 }
                            Text { text: "Daily mean temperatures (°C)"; color: "#8797AA"; font.pixelSize: 10 }
                        }
                    }

                    GridLayout {
                        width: parent.width
                        columns: 2
                        columnSpacing: 9
                        rowSpacing: 8

                        Column {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: "T2M_lag2 · PREVIOUS DAY"; color: "#CBD5E1"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: lag2Input
                                width: parent.width
                                height: 34
                                text: ""
                                placeholderText: "Mean °C"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 12
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 8; color: "#1D3040"; border.width: lag2Input.activeFocus ? 1.5 : 1; border.color: lag2Input.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: "T2M_lag3 · 2 DAYS AGO"; color: "#CBD5E1"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: lag3Input
                                width: parent.width
                                height: 34
                                text: ""
                                placeholderText: "Mean °C"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 12
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 8; color: "#1D3040"; border.width: lag3Input.activeFocus ? 1.5 : 1; border.color: lag3Input.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: "T2M_lag4 · 3 DAYS AGO"; color: "#CBD5E1"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: lag4Input
                                width: parent.width
                                height: 34
                                text: ""
                                placeholderText: "Mean °C"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 12
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 8; color: "#1D3040"; border.width: lag4Input.activeFocus ? 1.5 : 1; border.color: lag4Input.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: "T2M_lag5 · 4 DAYS AGO"; color: "#CBD5E1"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: lag5Input
                                width: parent.width
                                height: 34
                                text: ""
                                placeholderText: "Mean °C"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 12
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 8; color: "#1D3040"; border.width: lag5Input.activeFocus ? 1.5 : 1; border.color: lag5Input.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: "T2M_lag6 · 5 DAYS AGO"; color: "#CBD5E1"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: lag6Input
                                width: parent.width
                                height: 34
                                text: ""
                                placeholderText: "Mean °C"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 12
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 8; color: "#1D3040"; border.width: lag6Input.activeFocus ? 1.5 : 1; border.color: lag6Input.activeFocus ? root.orange : "#536477" }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: "T2M_lag7 · 6 DAYS AGO"; color: "#CBD5E1"; font.pixelSize: 8; font.bold: true }
                            TextField {
                                id: lag7Input
                                width: parent.width
                                height: 34
                                text: ""
                                placeholderText: "Mean °C"
                                color: "#FFFFFF"
                                placeholderTextColor: "#718198"
                                font.pixelSize: 12
                                validator: DoubleValidator { bottom: -80; top: 80; decimals: 2 }
                                background: Rectangle { radius: 8; color: "#1D3040"; border.width: lag7Input.activeFocus ? 1.5 : 1; border.color: lag7Input.activeFocus ? root.orange : "#536477" }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: "Enter actual daily mean values in chronological order. Do not use estimated values for model evaluation."
                        color: "#8797AA"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // RUN FORECAST BUTTON
            Button {
                id: runPredictionButton
                width: parent.width
                height: 54
                enabled: !root.requestInProgress
                onClicked: {
                    root.traceApi("RUN BUTTON CLICKED")
                    root.submitFeatures()
                }

                contentItem: Row {
                    spacing: 9
                    anchors.centerIn: parent
                    Text {
                        text: root.requestInProgress ? "…" : "AI"
                        color: "#06232D"
                        font.pixelSize: 19
                        font.bold: true
                        font.family: "Roboto"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.requestInProgress ? "Analysing weather data..."
                              : (root.hasForecastResult ? "Run Forecast Again" : "Run Next-Day Forecast")
                        color: "#06232D"
                        font.pixelSize: 13
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "→"
                        color: "#06232D"
                        font.pixelSize: 19
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                background: Rectangle {
                    radius: 15
                    border.width: 1
                    border.color: "#8CE0DF"
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: runPredictionButton.down ? "#238B91" : "#55C7C8" }
                        GradientStop { position: 0.52; color: "#38AEBB" }
                        GradientStop { position: 1.0; color: runPredictionButton.down ? "#176C7B" : "#277F99" }
                    }
                    scale: runPredictionButton.down ? 0.98 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120 } }
                }
            }

            // STATUS MESSAGE
            Rectangle {
                width: parent.width
                height: Math.max(48, statusText.implicitHeight + 22)
                radius: 13
                color: root.statusIsError ? "#321B20" : (root.hasForecastResult ? "#142A22" : "#1F241F")
                border.width: 1
                border.color: root.statusIsError ? "#A94449" : (root.hasForecastResult ? "#287A54" : "#765025")

                Row {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8
                    Text {
                        text: root.statusIsError ? "!" : (root.hasForecastResult ? "✓" : "i")
                        color: root.statusIsError ? "#FF7777" : (root.hasForecastResult ? "#6DDB9F" : "#FFB84D")
                        font.pixelSize: 15
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        id: statusText
                        width: parent.width - 27
                        text: root.statusMessage
                        color: root.statusIsError ? "#FFB8B8" : (root.hasForecastResult ? "#B7EBCB" : "#E7D0AE")
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            // NAVIGATION
            Row {
                width: parent.width
                spacing: 9

                Button {
                    width: (parent.width - 9) / 2
                    height: 43
                    onClicked: root.backToHomeRequested()
                    contentItem: Text {
                        text: "Back to Home"
                        color: "#D7E0EA"
                        font.pixelSize: 10
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.family: "Roboto"
                    }
                    background: Rectangle {
                        radius: 12
                        color: "#142236"
                        border.width: 1
                        border.color: "#3A4B60"
                    }
                }

                Button {
                    width: (parent.width - 9) / 2
                    height: 43
                    onClicked: root.historyRequested()
                    contentItem: Text {
                        text: "View History"
                        color: "#FFD6A1"
                        font.pixelSize: 10
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.family: "Roboto"
                    }
                    background: Rectangle {
                        radius: 12
                        color: "#302319"
                        border.width: 1
                        border.color: "#8A592A"
                    }
                }
            }

            Item { width: 1; height: 18 }
        }
    }

    // RESULT REVEAL ANIMATION
    SequentialAnimation {
        id: resultReveal
        NumberAnimation {
            target: outputPanel
            property: "scale"
            from: 0.985
            to: 1.012
            duration: 150
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: outputPanel
            property: "scale"
            from: 1.012
            to: 1.0
            duration: 190
            easing.type: Easing.OutBack
        }
    }

    Component.onCompleted: {
        root.traceApi("PREDICT SCREEN COMPONENT LOADED")
        pageContent.opacity = 0
        pageIntro.start()
    }

    // C++ QNetworkAccessManager response handlers.
   Connections {
    target: (typeof apiClient !== "undefined") ? apiClient : null

        function onForecastReceived(response) {
            root.traceApi("FORECAST RECEIVED HANDLER ENTERED")
            root.requestInProgress = false

            var results = response && response.results ? response.results : null
            if (!results) {
                root.hasForecastResult = false
                root.statusMessage = "The backend responded, but the forecast results were missing."
                root.statusIsError = true
                console.error("[HeatWave AI] Response did not contain a results object: "
                              + JSON.stringify(response))
                return
            }

            var anomaly = Number(results.predicted_next_day_temperature_anomaly_C)
            var score = Number(results.heatwave_proxy_score_percent)
            var alertValue = results.heatwave_proxy_alert

            if (!isFinite(anomaly) || !isFinite(score) || alertValue === undefined) {
                root.hasForecastResult = false
                root.statusMessage = "The backend response is missing valid anomaly or heatwave fields."
                root.statusIsError = true
                console.error("[HeatWave AI] Invalid forecast result fields: "
                              + JSON.stringify(results))
                return
            }

            // Persist only a validated, successful backend response.
            var historySaved = false
            try {
                if (typeof historyStore !== "undefined" && historyStore !== null) {
                    historySaved = historyStore.addSuccessfulForecastJson(
                        JSON.stringify(response),
                        root.locationName
                    )
                }
            } catch (historyError) {
                root.traceApi("HISTORY SAVE EXCEPTION: " + String(historyError))
            }

            if (historySaved)
                root.traceApi("SUCCESSFUL FORECAST SAVED TO PERSISTENT HISTORY")
            else
                root.traceApi("WARNING: Forecast succeeded but history could not be saved")

            root.forecastResult = results
            root.forecastDate = response.forecast_date ? response.forecast_date : ""
            root.hasForecastResult = true
            root.statusMessage = "Forecast received for " + root.forecastDate
                    + (historySaved ? ". Saved to Prediction History." : ". Warning: history could not be saved.")
                    + " Heatwave score is a model score, not a calibrated probability."
            root.statusIsError = false
            resultReveal.restart()

            console.log("[HeatWave AI] Forecast received successfully: "
                        + JSON.stringify(results))
        }

        function onRequestFailed(message) {
            root.traceApi("REQUEST FAILED HANDLER ENTERED: " + message)
            root.requestInProgress = false
            root.hasForecastResult = false
            root.statusMessage = "Forecast request failed: " + message
            root.statusIsError = true
            console.error("[HeatWave AI] Backend request failed: " + message)
        }
    }

    NumberAnimation {
        id: pageIntro
        target: pageContent
        property: "opacity"
        from: 0
        to: 1
        duration: 400
        easing.type: Easing.OutCubic
    }
}
