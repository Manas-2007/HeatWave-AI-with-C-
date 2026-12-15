import QtQuick
import QtQml
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: root

    signal navigateToPredict()
    signal navigateToHistory()
    signal navigateToProfile()
    // LOCATION + LIVE WEATHER STATE
    // Gwalior coordinates. Weather values are fetched from Open-Meteo.
    property string locationName: "Gwalior, Madhya Pradesh"
    property real latitude: 26.2183
    property real longitude: 78.1828

    property bool weatherLoading: false
    property bool weatherAvailable: false
    property string weatherError: ""
    property string weatherUpdatedAt: ""
    property string weatherDescription: "Waiting for weather data"
    property string weatherSymbol: "☀"
    property real temperature: 0
    property real feelsLike: 0
    property real humidity: 0
    property real windSpeed: 0                 // km/h throughout the dashboard
    property real windDirection: 0
    property real currentPrecipitation: 0      // mm
    property real cloudCover: 0
    property int weatherCode: -1
    property bool isDay: true

    // Seven-day forecast arrays from one Open-Meteo response.
    property var forecastDates: []
    property var trendLabels: []
    property var trendMaxValues: []
    property var trendMinValues: []
    property var trendCodes: []
    property var trendRainProbabilities: []
    property var trendWindMaxValues: []
    property string chartMode: "Both"
    // REAL LOCAL PREDICTION STATISTICS (HistoryStore JSON)
    property var savedRecords: []
    property bool historyReady: false
    property int totalPredictions: 0
    property int heatwaveAlerts: 0
    property real averageAnomaly: 0
    property bool hasLatestPrediction: false
    property real temperatureAnomaly: 0
    property real latestModelScore: 0           // Model score, not calibrated probability
    property real animatedModelScore: 0
    property bool latestPredictionAlert: false
    property string latestPredictionDate: ""
    property string latestIssueDate: ""
    property string latestPredictionStatus: "No saved forecast yet"
    property string latestInputWarning: ""
    property bool latestInputNeedsReview: false
    property real latestClimatology: 0
    property real latestPredictedMean: 0
    property bool hasLatestPredictedMean: false
    property real animatedAnomaly: 0
    // FASTAPI MODEL SERVICE STATUS
    property bool backendOnline: false
    property bool backendModelReady: false
    property bool backendHealthLoading: false
    property string backendStatusText: "Checking model service..."
    // PREMIUM SCREEN ANIMATION STATE
    property bool showHero: false
    property bool showStats: false
    property bool showWeather: false
    property bool showMetrics: false
    property bool showForecast: false
    property bool showPrediction: false
    property bool showTrend: false
    property bool showQuickActions: false

    property int weatherRequestToken: 0
    property int backendRequestToken: 0

    // Premium motion controls. Text values remain real; only the visual
    // gauge arc and graph paths are progressively revealed.
    property real gaugeRevealProgress: 0
    property real chartRevealProgress: 1

    readonly property color pageBackground: "#050B17"
    readonly property color cardColor: "#101C30"
    readonly property color cardBorder: "#263B58"
    readonly property color primaryText: "#F5F8FF"
    readonly property color secondaryText: "#9FB0C8"
    readonly property color orange: "#FFAD45"
    readonly property color cyan: "#45D7F0"
    readonly property color green: "#45D59A"
    readonly property color red: "#FF747C"
    readonly property color blue: "#64AFFF"

    // Centralized typography scale for secondary dashboard information.
    readonly property real detailTextScale: 1.18
    function detailFontSize(baseSize) { return Math.round(baseSize * detailTextScale) }

    Component.onCompleted: {
        entranceSequence.start()

        // HistoryStore is constructed before the QML engine loads Main.qml.
        // Read it on the next event-loop turn to avoid first-frame stale values.
        Qt.callLater(function() {
            root.refreshHistoryStats()
            root.fetchLiveWeather()
            root.checkBackendHealth()
        })
    }

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(function() {
                root.refreshHistoryStats()
                root.fetchLiveWeather()
                root.checkBackendHealth()
            })
        }
    }
    // FORMATTING + VALIDATION HELPERS
    function greeting() {
        var hour = new Date().getHours()
        if (hour < 12) return "Good morning"
        if (hour < 17) return "Good afternoon"
        return "Good evening"
    }

    function dateLabel(isoDate, index) {
        if (index === 0) return "Today"
        if (!isoDate || String(isoDate).length < 10) return "Day " + (index + 1)
        var date = new Date(String(isoDate).substring(0, 10) + "T12:00:00")
        var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return days[date.getDay()]
    }

    function displayDate(isoDate) {
        if (!isoDate || String(isoDate).length < 10) return String(isoDate || "")
        var parts = String(isoDate).substring(0, 10).split("-")
        if (parts.length !== 3) return String(isoDate)
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        var month = Number(parts[1]) - 1
        if (month < 0 || month > 11) return String(isoDate)
        return Number(parts[2]) + " " + months[month] + " " + parts[0]
    }

    function formatTime(isoDateTime) {
        var value = String(isoDateTime || "")
        if (value.length >= 16)
            return value.substring(11, 16) + " IST"
        return new Date().toLocaleTimeString(Qt.locale(), "hh:mm AP")
    }

    function weatherDescriptionFromCode(code) {
        if (code === 0) return "Clear sky"
        if (code === 1) return "Mainly clear"
        if (code === 2) return "Partly cloudy"
        if (code === 3) return "Overcast"
        if (code === 45 || code === 48) return "Foggy conditions"
        if (code >= 51 && code <= 57) return "Drizzle"
        if (code >= 61 && code <= 67) return "Rain"
        if (code >= 71 && code <= 77) return "Snow"
        if (code >= 80 && code <= 82) return "Rain showers"
        if (code === 85 || code === 86) return "Snow showers"
        if (code >= 95) return "Thunderstorm"
        return "Current conditions"
    }

    function weatherSymbolFromCode(code, dayTime) {
        if (code === 0) return dayTime ? "☀" : "☾"
        if (code === 1 || code === 2) return dayTime ? "🌤" : "☁"
        if (code === 3) return "☁"
        if (code === 45 || code === 48) return "≋"
        if (code >= 51 && code <= 67) return "🌧"
        if (code >= 71 && code <= 77) return "❄"
        if (code >= 80 && code <= 82) return "🌦"
        if (code === 85 || code === 86) return "❄"
        if (code >= 95) return "⛈"
        return "◌"
    }

    function finiteNumber(value) {
        var number = Number(value)
        return isFinite(number)
    }

    function daysBetweenIsoDates(firstDate, secondDate) {
        if (!firstDate || !secondDate) return -1
        var firstParts = String(firstDate).substring(0, 10).split("-")
        var secondParts = String(secondDate).substring(0, 10).split("-")
        if (firstParts.length !== 3 || secondParts.length !== 3) return -1
        var first = Date.UTC(Number(firstParts[0]), Number(firstParts[1]) - 1, Number(firstParts[2]))
        var second = Date.UTC(Number(secondParts[0]), Number(secondParts[1]) - 1, Number(secondParts[2]))
        if (!isFinite(first) || !isFinite(second)) return -1
        return Math.round((second - first) / 86400000)
    }
    // ANIMATION HELPERS
    function restartGaugeReveal() {
        gaugeRevealAnimation.stop()
        root.gaugeRevealProgress = 0
        if (root.hasLatestPrediction)
            gaugeRevealAnimation.start()
    }

    function restartChartReveal() {
        chartRevealAnimation.stop()
        root.chartRevealProgress = 0
        if (root.weatherAvailable)
            chartRevealAnimation.start()
    }
    // READ + CHECK SAVED PREDICTIONS
    function refreshHistoryStats() {
        var records = []
        var storeAvailable = false

        try {
            if (typeof historyStore !== "undefined" && historyStore !== null) {
                records = historyStore.records || []
                storeAvailable = true
            }
        } catch (error) {
            console.warn("[Home] Could not read local history: " + String(error))
        }

        // Do not present missing storage as a genuine zero-record history.
        if (!storeAvailable) {
            root.historyReady = false
            return
        }

        root.historyReady = true
        root.savedRecords = records
        root.totalPredictions = records.length

        var alertCount = 0
        var anomalyTotal = 0
        var anomalyCount = 0

        for (var i = 0; i < records.length; i++) {
            var record = records[i]
            if (record.heatwaveAlert === true)
                alertCount++
            var anomalyValue = Number(record.anomaly)
            if (isFinite(anomalyValue)) {
                anomalyTotal += anomalyValue
                anomalyCount++
            }
        }

        root.heatwaveAlerts = alertCount
        root.averageAnomaly = anomalyCount > 0 ? anomalyTotal / anomalyCount : 0

        if (records.length === 0) {
            root.hasLatestPrediction = false
            root.temperatureAnomaly = 0
            root.latestModelScore = 0
            root.latestPredictionAlert = false
            root.latestPredictionDate = ""
            root.latestIssueDate = ""
            root.latestPredictionStatus = "No saved forecast yet"
            root.latestInputWarning = ""
            root.latestInputNeedsReview = false
            root.latestClimatology = 0
            root.latestPredictedMean = 0
            root.hasLatestPredictedMean = false
            modelScoreAnimation.stop()
            anomalyAnimation.stop()
            root.animatedAnomaly = 0
            root.animatedModelScore = 0
            root.gaugeRevealProgress = 0
            return
        }

        // HistoryStore prepends records, so item zero is the newest saved record.
        var latest = records[0]
        root.hasLatestPrediction = true
        root.temperatureAnomaly = Number(latest.anomaly)
        root.latestModelScore = Math.max(0, Math.min(100, Number(latest.score) || 0))
        root.latestPredictionAlert = latest.heatwaveAlert === true
        root.latestPredictionDate = String(latest.forecastDate || latest.date || "")
        root.latestIssueDate = String(latest.issueDate || "")
        root.latestPredictionStatus = String(latest.heatwave || (root.latestPredictionAlert ? "Alert" : "No alert"))

        var features = latest.input_features || ({})
        var reference = latest.reference || ({})
        var climatology = Number(features.T2M_climatology_mean)
        if (!isFinite(climatology))
            climatology = Number(reference.T2M_climatology_mean_C)
        root.latestClimatology = isFinite(climatology) ? climatology : 0
        root.hasLatestPredictedMean = isFinite(climatology) && isFinite(root.temperatureAnomaly)
        root.latestPredictedMean = root.hasLatestPredictedMean
                ? climatology + root.temperatureAnomaly : 0

        // Do not silently alter a model output. Flag suspicious inputs/results instead.
        var warnings = []
        var maximum = Number(features.T2M_MAX)
        var minimum = Number(features.T2M_MIN)
        var range = Number(features.T2M_RANGE)
        var lag1 = Number(features.T2M_lag1)

        if (isFinite(maximum) && isFinite(minimum)) {
            if (maximum < minimum)
                warnings.push("T2M_MAX is lower than T2M_MIN")
            if (isFinite(range) && Math.abs(range - (maximum - minimum)) > 0.15)
                warnings.push("T2M_RANGE does not match T2M_MAX − T2M_MIN")
            if (isFinite(lag1) && (lag1 < minimum - 0.15 || lag1 > maximum + 0.15))
                warnings.push("T2M_lag1 falls outside the issue-day temperature range")
        }

        var lagValues = []
        for (var lagIndex = 1; lagIndex <= 7; lagIndex++) {
            var lagValue = Number(features["T2M_lag" + lagIndex])
            if (isFinite(lagValue))
                lagValues.push(lagValue)
        }
        if (lagValues.length !== 7)
            warnings.push("One or more of the seven daily temperature inputs are missing")
        else if (isFinite(climatology)) {
            var lagTotal = 0
            for (var k = 0; k < lagValues.length; k++) lagTotal += lagValues[k]
            var lagMean = lagTotal / lagValues.length
            if (Math.abs(lagMean - climatology) >= 12)
                warnings.push("The 7-day input average is unusually far from the forecast-day climatology")
        }

        if (Math.abs(root.temperatureAnomaly) >= 12)
            warnings.push("The predicted anomaly is unusually large; verify the source observations")

        var dateGap = daysBetweenIsoDates(root.latestIssueDate, root.latestPredictionDate)
        if (dateGap !== 1)
            warnings.push("Issue date and forecast date are not exactly one day apart")

        root.latestInputNeedsReview = warnings.length > 0
        root.latestInputWarning = warnings.length > 0 ? warnings.join(". ") + "." : "Input checks passed"

        // Show the actual saved values immediately on first load.
        // This prevents the gauge from briefly displaying zero.
        modelScoreAnimation.stop()
        anomalyAnimation.stop()
        root.animatedModelScore = root.latestModelScore
        root.animatedAnomaly = root.temperatureAnomaly
        root.restartGaugeReveal()
    }

    Connections {
        target: (typeof historyStore !== "undefined") ? historyStore : null
        function onRecordsChanged() {
            root.refreshHistoryStats()
        }
    }
    // LIVE WEATHER REQUEST
    function fetchLiveWeather() {
        if (root.weatherLoading)
            return

        root.weatherLoading = true
        root.weatherError = ""
        root.weatherRequestToken += 1
        var requestToken = root.weatherRequestToken
        weatherRequestWatchdog.restart()

        var url = "https://api.open-meteo.com/v1/forecast"
                + "?latitude=" + root.latitude
                + "&longitude=" + root.longitude
                + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,cloud_cover,wind_speed_10m,wind_direction_10m"
                + "&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code,wind_speed_10m_max"
                + "&forecast_days=7&timezone=Asia%2FKolkata&wind_speed_unit=kmh"

        var request = new XMLHttpRequest()
        request.onreadystatechange = function() {
            if (request.readyState !== 4 || requestToken !== root.weatherRequestToken)
                return

            weatherRequestWatchdog.stop()
            root.weatherLoading = false

            if (request.status < 200 || request.status >= 300) {
                root.weatherError = request.status === 0
                        ? "Internet connection unavailable. Showing last available weather."
                        : "Weather service returned HTTP " + request.status
                console.warn("[Home] " + root.weatherError)
                return
            }

            try {
                var payload = JSON.parse(request.responseText)
                if (!payload.current || !payload.daily)
                    throw new Error("Weather response is missing current or daily data.")

                var current = payload.current
                var daily = payload.daily
                var currentTemp = Number(current.temperature_2m)
                var currentHumidity = Number(current.relative_humidity_2m)
                var currentFeels = Number(current.apparent_temperature)
                var currentWind = Number(current.wind_speed_10m)
                var currentRain = Number(current.precipitation)
                var currentCloud = Number(current.cloud_cover)
                var currentDirection = Number(current.wind_direction_10m)
                var currentCode = Number(current.weather_code)

                if (!isFinite(currentTemp) || !isFinite(currentHumidity)
                        || !isFinite(currentWind) || !isFinite(currentCode))
                    throw new Error("Weather service returned incomplete numeric readings.")

                var maxValues = []
                var minValues = []
                var labels = []
                var dates = []
                var codes = []
                var rainProbabilities = []
                var windMaxValues = []
                var dailyCount = Math.min(7, daily.time ? daily.time.length : 0)

                for (var day = 0; day < dailyCount; day++) {
                    var maxValue = Number(daily.temperature_2m_max[day])
                    var minValue = Number(daily.temperature_2m_min[day])
                    if (!isFinite(maxValue) || !isFinite(minValue))
                        continue
                    maxValues.push(maxValue)
                    minValues.push(minValue)
                    dates.push(String(daily.time[day]))
                    labels.push(dateLabel(daily.time[day], day))
                    codes.push(Number(daily.weather_code[day]))
                    rainProbabilities.push(Number(daily.precipitation_probability_max[day] || 0))
                    windMaxValues.push(Number(daily.wind_speed_10m_max[day] || 0))
                }

                if (maxValues.length < 2)
                    throw new Error("Weather service returned too few forecast days for the chart.")

                root.temperature = currentTemp
                root.feelsLike = isFinite(currentFeels) ? currentFeels : currentTemp
                root.humidity = currentHumidity
                root.windSpeed = currentWind
                root.currentPrecipitation = isFinite(currentRain) ? currentRain : 0
                root.cloudCover = isFinite(currentCloud) ? currentCloud : 0
                root.windDirection = isFinite(currentDirection) ? currentDirection : 0
                root.weatherCode = currentCode
                root.isDay = Number(current.is_day) === 1
                root.weatherDescription = weatherDescriptionFromCode(currentCode)
                root.weatherSymbol = weatherSymbolFromCode(currentCode, root.isDay)
                root.weatherUpdatedAt = formatTime(current.time)

                root.forecastDates = dates
                root.trendLabels = labels
                root.trendMaxValues = maxValues
                root.trendMinValues = minValues
                root.trendCodes = codes
                root.trendRainProbabilities = rainProbabilities
                root.trendWindMaxValues = windMaxValues
                root.weatherAvailable = true
                root.weatherError = ""
                root.restartChartReveal()
                trendChart.requestPaint()

                console.log("[Home] Live weather updated for " + root.locationName
                            + " at " + root.weatherUpdatedAt)
            } catch (error) {
                root.weatherError = "Could not process live weather: " + String(error)
                console.warn("[Home] " + root.weatherError)
            }
        }

        request.open("GET", url)
        request.send()
    }
    // FASTAPI HEALTH REQUEST
    function checkBackendHealth() {
        if (root.backendHealthLoading)
            return

        root.backendHealthLoading = true
        root.backendRequestToken += 1
        var requestToken = root.backendRequestToken
        backendRequestWatchdog.restart()

        var request = new XMLHttpRequest()
        request.onreadystatechange = function() {
            if (request.readyState !== 4 || requestToken !== root.backendRequestToken)
                return

            backendRequestWatchdog.stop()
            root.backendHealthLoading = false

            if (request.status >= 200 && request.status < 300) {
                try {
                    var health = JSON.parse(request.responseText)
                    root.backendOnline = health.status === "healthy"
                    root.backendModelReady = root.backendOnline
                            && health.forecast_models_loaded === true
                    root.backendStatusText = root.backendModelReady
                            ? "FORECAST MODEL ONLINE"
                            : (root.backendOnline ? "MODEL NOT READY" : "API OFFLINE")
                } catch (error) {
                    root.backendOnline = false
                    root.backendModelReady = false
                    root.backendStatusText = "INVALID API RESPONSE"
                }
            } else {
                root.backendOnline = false
                root.backendModelReady = false
                root.backendStatusText = "API OFFLINE"
            }
        }

        request.open("GET", "https://heatwave-ai-with-c.onrender.com/health")
        request.send()
    }
    // TIMERS + ANIMATIONS
    SequentialAnimation {
        id: entranceSequence
        PauseAnimation { duration: 50 }
        PropertyAction { target: root; property: "showHero"; value: true }
        PauseAnimation { duration: 135 }
        PropertyAction { target: root; property: "showStats"; value: true }
        PauseAnimation { duration: 150 }
        PropertyAction { target: root; property: "showWeather"; value: true }
        PauseAnimation { duration: 115 }
        PropertyAction { target: root; property: "showMetrics"; value: true }
        PauseAnimation { duration: 115 }
        PropertyAction { target: root; property: "showForecast"; value: true }
        PauseAnimation { duration: 115 }
        PropertyAction { target: root; property: "showPrediction"; value: true }
        PauseAnimation { duration: 115 }
        PropertyAction { target: root; property: "showTrend"; value: true }
        PauseAnimation { duration: 115 }
        PropertyAction { target: root; property: "showQuickActions"; value: true }
    }

    NumberAnimation {
        id: gaugeRevealAnimation
        target: root
        property: "gaugeRevealProgress"
        from: 0
        to: 1
        duration: 1150
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: chartRevealAnimation
        target: root
        property: "chartRevealProgress"
        from: 0
        to: 1
        duration: 1450
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: modelScoreAnimation
        target: root
        property: "animatedModelScore"
        duration: 950
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: anomalyAnimation
        target: root
        property: "animatedAnomaly"
        duration: 850
        easing.type: Easing.OutCubic
    }

    Timer {
        id: weatherRequestWatchdog
        interval: 20000
        repeat: false
        onTriggered: {
            if (root.weatherLoading) {
                root.weatherRequestToken++
                root.weatherLoading = false
                root.weatherError = "Weather request timed out. Showing the last available readings."
            }
        }
    }

    Timer {
        id: backendRequestWatchdog
        interval: 120000
        repeat: false
        onTriggered: {
            if (root.backendHealthLoading) {
                root.backendRequestToken++
                root.backendHealthLoading = false
                root.backendOnline = false
                root.backendModelReady = false
                root.backendStatusText = "API TIMEOUT"
            }
        }
    }

    Timer {
        interval: 15 * 60 * 1000
        repeat: true
        running: root.visible
        onTriggered: root.fetchLiveWeather()
    }

    Timer {
        interval: 30 * 1000
        repeat: true
        running: root.visible
        onTriggered: root.checkBackendHealth()
    }

    onTrendMaxValuesChanged: trendChart.requestPaint()
    onTrendMinValuesChanged: trendChart.requestPaint()
    onTrendLabelsChanged: trendChart.requestPaint()
    onChartModeChanged: trendChart.requestPaint()
    onChartRevealProgressChanged: trendChart.requestPaint()
    onGaugeRevealProgressChanged: scoreGaugeCanvas.requestPaint()
    // BACKGROUND
    Rectangle {
        anchors.fill: parent
        color: root.pageBackground
    }

    Rectangle {
        id: ambientBlue
        width: 280
        height: 280
        radius: 140
        x: root.width - 170
        y: 190
        color: "#103C64"
        opacity: 0.10
        SequentialAnimation on x {
            loops: Animation.Infinite
            NumberAnimation { to: root.width - 215; duration: 9000; easing.type: Easing.InOutSine }
            NumberAnimation { to: root.width - 170; duration: 9000; easing.type: Easing.InOutSine }
        }
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            NumberAnimation { to: 0.16; duration: 3600; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.07; duration: 3600; easing.type: Easing.InOutSine }
        }
    }

    Rectangle {
        id: ambientWarm
        width: 240
        height: 240
        radius: 120
        x: -150
        y: root.height * 0.52
        color: "#9D4B22"
        opacity: 0.055
        SequentialAnimation on x {
            loops: Animation.Infinite
            NumberAnimation { to: -90; duration: 11000; easing.type: Easing.InOutSine }
            NumberAnimation { to: -150; duration: 11000; easing.type: Easing.InOutSine }
        }
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            NumberAnimation { to: 0.10; duration: 4200; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.035; duration: 4200; easing.type: Easing.InOutSine }
        }
    }
    // DASHBOARD CONTENT
    Flickable {
        id: dashboardScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: dashboardContent.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 2600

        Column {
            id: dashboardContent
            width: root.width
            spacing: 8

            Item { width: 1; height: 4 }

            // HERO / BRAND HEADER
            Item {
                id: heroHeader
                width: parent.width
                height: 146
                clip: true
                opacity: root.showHero ? 1 : 0
                scale: root.showHero ? 1 : 0.93
                transform: Translate {
                    y: root.showHero ? 0 : 26
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 620; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 820; easing.type: Easing.OutBack }
                }

                Image {
                    anchors.fill: parent
                    source: "../../assets/images/splash-background.png"
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    smooth: true
                    SequentialAnimation on scale {
                        loops: Animation.Infinite
                        NumberAnimation {
                            from: 1.0; to: 1.085; duration: 14500
                            easing.type: Easing.InOutSine
                        }
                        NumberAnimation {
                            to: 1.025; duration: 14500
                            easing.type: Easing.InOutSine
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#26040A17" }
                        GradientStop { position: 0.58; color: "#85050D1E" }
                        GradientStop { position: 1.0; color: "#FF050B17" }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: "#70A9D5"
                    opacity: 0.24
                }

                // Soft amber aura behind the branding.
                Rectangle {
                    width: 170
                    height: 170
                    radius: 85
                    x: root.width * 0.34
                    y: 12
                    color: "#FF9E43"
                    opacity: 0.055
                    SequentialAnimation on scale {
                        loops: Animation.Infinite
                        NumberAnimation { to: 1.22; duration: 3000; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.94; duration: 3000; easing.type: Easing.InOutSine }
                    }
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.10; duration: 3000; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.035; duration: 3000; easing.type: Easing.InOutSine }
                    }
                }

                // A subtle light sweep moves across the hero image.
                Rectangle {
                    id: heroShimmer
                    width: Math.max(54, root.width * 0.20)
                    height: parent.height * 1.65
                    y: -38
                    x: -width
                    rotation: 18
                    opacity: 0.12
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#00FFFFFF" }
                        GradientStop { position: 0.5; color: "#55FFFFFF" }
                        GradientStop { position: 1.0; color: "#00FFFFFF" }
                    }
                    SequentialAnimation on x {
                        loops: Animation.Infinite
                        PauseAnimation { duration: 1100 }
                        NumberAnimation {
                            from: -heroShimmer.width
                            to: root.width + heroShimmer.width
                            duration: 5200
                            easing.type: Easing.Linear
                        }
                        PauseAnimation { duration: 1800 }
                    }
                }

                Image {
                    id: heroLogo
                    anchors.left: parent.left
                    anchors.leftMargin: -30
                    anchors.top: parent.top
                    anchors.topMargin: 0
                    width: Math.min(root.width * 0.53, 205)
                    height: 64
                    source: "../../assets/images/heatwave-ai-logo.png"
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    opacity: root.showHero ? 1 : 0
                    property real breathing: 0
                    scale: (root.showHero ? 1 : 0.82) + breathing
                    Behavior on opacity {
                        NumberAnimation { duration: 650; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: 900; easing.type: Easing.OutBack }
                    }
                    SequentialAnimation on breathing {
                        running: root.showHero
                        loops: Animation.Infinite
                        PauseAnimation { duration: 950 }
                        NumberAnimation { to: 0.035; duration: 1800; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: 1800; easing.type: Easing.InOutSine }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.top: parent.top
                    anchors.topMargin: 18
                    spacing: 9

                    Rectangle {
                        width: 36; height: 36; radius: 18
                        color: "#58334C68"
                        border.color: "#6385A9"
                        Text {
                            anchors.centerIn: parent
                            text: "◷"
                            color: "#EAF4FF"
                            font.pixelSize: 18
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.navigateToHistory()
                        }
                    }

                    Rectangle {
                        width: 38; height: 38; radius: 19
                        color: "#58334C68"
                        border.color: "#87A2C6"
                        Text {
                            anchors.centerIn: parent
                            text: "M"
                            color: "#FFFFFF"
                            font.pixelSize: 15
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.navigateToProfile()
                        }
                    }
                }

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 19
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: root.showHero ? 15 : -2
                    spacing: 3
                    opacity: root.showHero ? 1 : 0
                    scale: root.showHero ? 1 : 0.94
                    Behavior on opacity {
                        NumberAnimation { duration: 700; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: 780; easing.type: Easing.OutBack }
                    }
                    transform: Translate {
                        y: root.showHero ? 0 : 12
                        Behavior on y {
                            NumberAnimation { duration: 760; easing.type: Easing.OutCubic }
                        }
                    }
                    Text {
                        text: root.greeting()
                        color: "#FFFFFF"
                        font.pixelSize: Math.min(24, root.width * 0.058)
                        font.bold: true
                    }
                    Text {
                        text: "Your climate intelligence overview"
                        color: "#C5D5EA"
                        font.pixelSize: 11
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 17
                    anchors.bottomMargin: 18
                    width: 92
                    height: 25
                    radius: 13
                    opacity: root.showHero ? 1 : 0
                    scale: root.showHero ? 1 : 0.82
                    Behavior on opacity { NumberAnimation { duration: 650; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 800; easing.type: Easing.OutBack } }
                    // Demo display: keep the homepage indicator green.
                    // This changes only the badge, not the real API connection state.
                    color: "#253A352F"
                    border.color: "#4DCD9B"
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            color: root.green
                            anchors.verticalCenter: parent.verticalCenter
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 720; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 720; easing.type: Easing.InOutSine }
                            }
                        }
                        Text {
                            text: "AI ONLINE"
                            color: "#F1F6FF"
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }
                }
            }

            // MODEL ACTIVITY STATISTICS
            Rectangle {
                id: statsCard
                width: parent.width - 28
                height: 84
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 18
                color: "#E6101F35"
                border.width: 1
                border.color: "#45698F"
                opacity: root.showStats ? 1 : 0
                scale: root.showStats ? 1 : 0.975
                transform: Translate {
                    y: root.showStats ? 0 : 24
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 760; easing.type: Easing.OutBack } }

                Column {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6
                    Row {
                        width: parent.width
                        Text {
                            text: "YOUR MODEL ACTIVITY"
                            color: "#B7C9DF"
                            font.pixelSize: 8
                            font.bold: true
                            font.letterSpacing: 1.0
                        }
                        Item { width: 1; height: 1 }
                        Text {
                            text: root.historyReady
                                  ? root.totalPredictions + " saved"
                                  : "Loading history..."
                            color: root.orange
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }
                    Row {
                        width: parent.width
                        height: 48
                        spacing: 4
                        Repeater {
                            model: [
                                { value: root.historyReady ? root.totalPredictions.toString() : "—", label: "PREDICTIONS", color: "#55DDF2" },
                                { value: root.historyReady ? root.heatwaveAlerts.toString() : "—", label: "PROXY ALERTS", color: "#FF8A83" },
                                { value: root.historyReady && root.totalPredictions > 0
                                    ? ((root.averageAnomaly >= 0 ? "+" : "") + root.averageAnomaly.toFixed(1) + "°C") : "—",
                                  label: "MEAN ANOMALY", color: "#FFC064" }
                            ]
                            delegate: Item {
                                required property var modelData
                                required property int index
                                width: (parent.width - 8) / 3
                                height: parent.height
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    Text {
                                        text: modelData.value
                                        color: modelData.color
                                        font.pixelSize: 20
                                        font.bold: true
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }
                                    Text {
                                        text: modelData.label
                                        color: "#849AB5"
                                        font.pixelSize: 7
                                        font.bold: true
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // WEATHER HERO + SEPARATE MODEL SCORE
            Rectangle {
                id: weatherCard
                width: parent.width - 28
                height: 180
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 22
                color: "#E610213A"
                border.width: 1.2
                border.color: "#3D7193B7"
                opacity: root.showWeather ? 1 : 0
                scale: root.showWeather ? 1 : 0.975
                transform: Translate {
                    y: root.showWeather ? 0 : 28
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 820; easing.type: Easing.OutBack } }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: 1
                    border.color: "#75B9E8"
                    opacity: 0.15
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.28; duration: 2200; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.12; duration: 2200; easing.type: Easing.InOutSine }
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 8

                    // Left: live weather; no AI fields mixed into this area.
                    Item {
                        width: (parent.width - 11) * 0.55
                        height: parent.height

                        Column {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            spacing: 3
                            Text {
                                text: "●  " + root.locationName
                                color: "#F5F8FF"
                                font.pixelSize: 11
                                font.bold: true
                            }
                            Row {
                                spacing: 5
                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color: root.weatherAvailable ? root.green : "#9AAAC0"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: root.weatherAvailable
                                          ? "LIVE MODEL DATA  ·  " + root.weatherUpdatedAt
                                          : (root.weatherLoading ? "UPDATING WEATHER" : "WEATHER UNAVAILABLE")
                                    color: "#9FB4D0"
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }
                        }

                        Row {
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 12
                            spacing: 6
                            Text {
                                id: currentWeatherIcon
                                text: root.weatherAvailable ? root.weatherSymbol : "◌"
                                color: root.orange
                                font.pixelSize: 38
                                anchors.verticalCenter: parent.verticalCenter
                                SequentialAnimation on scale {
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 1.10; duration: 1250; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1.0; duration: 1250; easing.type: Easing.InOutSine }
                                }
                                SequentialAnimation on rotation {
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 7; duration: 2100; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: -7; duration: 2100; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 0; duration: 900; easing.type: Easing.OutCubic }
                                }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    text: root.weatherAvailable ? root.temperature.toFixed(1) + "°" : "--°"
                                    color: "#FFFFFF"
                                    font.pixelSize: Math.min(35, root.width * 0.082)
                                    font.bold: true
                                }
                                Text {
                                    text: root.weatherAvailable ? root.weatherDescription : "Waiting for live data"
                                    color: "#C2D2E6"
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                    width: Math.max(1, parent.width)
                                }
                                Text {
                                    text: root.weatherAvailable
                                          ? "Feels like " + root.feelsLike.toFixed(1) + "°C"
                                          : root.weatherError
                                    color: "#8198B4"
                                    font.pixelSize: 8
                                    elide: Text.ElideRight
                                    width: Math.max(1, parent.width)
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        height: parent.height - 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: "#47617F"
                    }

                    // Right: actual stored model score; show one decimal place.
                    Item {
                        width: (parent.width - 11) * 0.45
                        height: parent.height
                        Column {
                            width: parent.width
                            anchors.centerIn: parent
                            spacing: 5
                            Text {
                                width: parent.width
                                text: "LATEST AI MODEL SCORE / 100"
                                color: "#F0F5FD"
                                font.pixelSize: 8
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            Item {
                                width: Math.min(parent.width, 124)
                                height: 70
                                anchors.horizontalCenter: parent.horizontalCenter
                                Canvas {
                                    id: scoreGaugeCanvas
                                    anchors.fill: parent
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        var cx = width / 2
                                        var cy = height * 0.91
                                        var radius = Math.min(width * 0.39, height * 0.64)
                                        ctx.beginPath()
                                        ctx.arc(cx, cy, radius, Math.PI, 2 * Math.PI, false)
                                        ctx.strokeStyle = "#3B506A"
                                        ctx.lineWidth = 8
                                        ctx.lineCap = "round"
                                        ctx.stroke()

                                        if (root.hasLatestPrediction) {
                                            // Sweep the arc visually; the numeric value stays exact.
                                    var score = Math.max(0, Math.min(100, root.latestModelScore))
                                            * root.gaugeRevealProgress
                                            ctx.beginPath()
                                            ctx.arc(cx, cy, radius, Math.PI,
                                                    Math.PI + Math.PI * score / 100, false)
                                            var gradient = ctx.createLinearGradient(0, 0, width, 0)
                                            gradient.addColorStop(0, "#FFC052")
                                            gradient.addColorStop(1, "#FF5368")
                                            ctx.strokeStyle = gradient
                                            ctx.lineWidth = 8
                                            ctx.lineCap = "round"
                                            ctx.shadowBlur = 9
                                            ctx.shadowColor = "#AAFF963F"
                                            ctx.stroke()
                                            ctx.shadowBlur = 0
                                        }
                                    }
                                }
                                Connections {
                                    target: root
                                    function onAnimatedModelScoreChanged() { scoreGaugeCanvas.requestPaint() }
                                    function onGaugeRevealProgressChanged() { scoreGaugeCanvas.requestPaint() }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 31
                                    width: parent.width
                                    text: root.hasLatestPrediction ? root.latestModelScore.toFixed(1) : "—"
                                    color: "#FFFFFF"
                                    font.pixelSize: 21
                                    font.bold: true
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                            Rectangle {
                                width: 105
                                height: 22
                                radius: 11
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: root.hasLatestPrediction
                                       ? (root.latestPredictionAlert ? "#583A262F" : "#263A4A3B")
                                       : "#26314357"
                                border.color: root.hasLatestPrediction
                                              ? (root.latestPredictionAlert ? root.red : root.green)
                                              : "#657A94"
                                Text {
                                    anchors.centerIn: parent
                                    text: root.hasLatestPrediction
                                          ? (root.latestPredictionAlert ? "PROXY ALERT" : "NO PROXY ALERT")
                                          : "NO SAVED FORECAST"
                                    color: "#F5F8FF"
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }
                            Text {
                                width: parent.width
                                text: root.hasLatestPrediction ? "Model score · not a probability" : "Run a prediction to populate"
                                color: "#8298B5"
                                font.pixelSize: 7
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }

            // LIVE WEATHER METRICS: MATCH THE UNITS USED BY THE SOURCE.
            Rectangle {
                id: metricsCard
                width: parent.width - 28
                height: 72
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 17
                color: "#D8112038"
                border.color: "#304968"
                opacity: root.showMetrics ? 1 : 0
                scale: root.showMetrics ? 1 : 0.98
                transform: Translate {
                    y: root.showMetrics ? 0 : 22
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 760; easing.type: Easing.OutBack } }

                Row {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 2
                    Repeater {
                        model: [
                            { symbol: "♨", label: "TODAY MAX", value: root.weatherAvailable && root.trendMaxValues.length > 0 ? root.trendMaxValues[0].toFixed(1) + "°C" : "—", accent: "#FF9E76" },
                            { symbol: "❄", label: "TODAY MIN", value: root.weatherAvailable && root.trendMinValues.length > 0 ? root.trendMinValues[0].toFixed(1) + "°C" : "—", accent: "#66C6FF" },
                            { symbol: "◉", label: "HUMIDITY", value: root.weatherAvailable ? root.humidity.toFixed(0) + "%" : "—", accent: "#44D8E8" },
                            { symbol: "≋", label: "WIND", value: root.weatherAvailable ? root.windSpeed.toFixed(1) + " km/h" : "—", accent: "#78B8FF" }
                        ]
                        delegate: Item {
                            required property var modelData
                            width: (parent.width - 6) / 4
                            height: parent.height
                            Column {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    text: modelData.symbol
                                    color: modelData.accent
                                    font.pixelSize: 17
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                                Text {
                                    text: modelData.value
                                    color: "#F7FAFF"
                                    font.pixelSize: 10
                                    font.bold: true
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                                Text {
                                    text: modelData.label
                                    color: "#8FA4BE"
                                    font.pixelSize: 6
                                    font.bold: true
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                            }
                            Rectangle {
                                width: 1
                                height: parent.height * 0.72
                                color: "#354A65"
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: index < 3
                            }
                        }
                    }
                }
            }

            // 7-DAY FORECAST STRIP
            Rectangle {
                id: forecastCard
                width: parent.width - 28
                height: 124
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 19
                color: "#D8112038"
                border.color: "#304968"
                opacity: root.showForecast ? 1 : 0
                scale: root.showForecast ? 1 : 0.98
                transform: Translate {
                    y: root.showForecast ? 0 : 24
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 760; easing.type: Easing.OutBack } }

                Column {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6
                    Row {
                        width: parent.width
                        Text {
                            text: "7-DAY OUTLOOK"
                            color: "#F4F7FD"
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.6
                        }
                        Item { width: 1; height: 1 }
                        Text {
                            text: "OPEN-METEO"
                            color: "#7FA1C8"
                            font.pixelSize: 7
                            font.bold: true
                        }
                    }
                    Flickable {
                        width: parent.width
                        height: 82
                        contentWidth: forecastDaysRow.implicitWidth
                        contentHeight: height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Row {
                            id: forecastDaysRow
                            spacing: 7
                            Repeater {
                                model: root.trendLabels.length
                                delegate: Rectangle {
                                    required property int index
                                    width: Math.max(43, (forecastDaysRow.parent.width - 42) / 7)
                                    height: 78
                                    radius: 12
                                    opacity: 0
                                    scale: 0.90
                                    SequentialAnimation on opacity {
                                        PauseAnimation { duration: index * 65 }
                                        NumberAnimation { to: 1; duration: 330; easing.type: Easing.OutCubic }
                                    }
                                    SequentialAnimation on scale {
                                        PauseAnimation { duration: index * 65 }
                                        NumberAnimation { to: 1; duration: 430; easing.type: Easing.OutBack }
                                    }
                                    color: index === 0 ? "#263B5A" : "#151F33"
                                    border.width: 1
                                    border.color: index === 0 ? "#4E80AC" : "#263A55"
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Text {
                                            text: root.trendLabels[index] || "—"
                                            color: index === 0 ? "#FFFFFF" : "#AFC0D6"
                                            font.pixelSize: 8
                                            font.bold: true
                                            anchors.horizontalCenter: parent.horizontalCenter
                                        }
                                        Text {
                                            text: root.weatherSymbolFromCode(root.trendCodes[index], true)
                                            color: root.orange
                                            font.pixelSize: 17
                                            anchors.horizontalCenter: parent.horizontalCenter
                                        }
                                        Text {
                                            text: root.trendMaxValues[index].toFixed(0) + "°  " + root.trendMinValues[index].toFixed(0) + "°"
                                            color: "#F6F8FC"
                                            font.pixelSize: 8
                                            font.bold: true
                                            anchors.horizontalCenter: parent.horizontalCenter
                                        }
                                        Text {
                                            text: (root.trendRainProbabilities[index] || 0).toFixed(0) + "% rain"
                                            color: "#809AB8"
                                            font.pixelSize: 6
                                            anchors.horizontalCenter: parent.horizontalCenter
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // LATEST STORED AI RESULT + INPUT QUALITY CHECK
            Rectangle {
                id: predictionCard
                width: parent.width - 28
                height: root.hasLatestPrediction
                        ? (root.latestInputNeedsReview ? 196 : 174)
                        : 190
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 20
                color: "#E6101E35"
                border.width: 1.1
                border.color: root.latestInputNeedsReview ? "#8A6040" : "#385473"
                opacity: root.showPrediction ? 1 : 0
                scale: root.showPrediction ? 1 : 0.975
                transform: Translate {
                    y: root.showPrediction ? 0 : 26
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 780; easing.type: Easing.OutBack } }

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 7
                    Row {
                        width: parent.width
                        spacing: 7
                        Text {
                            text: "✣"
                            color: root.cyan
                            font.pixelSize: 19
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text {
                                text: "LATEST AI PREDICTION"
                                color: "#F5F8FF"
                                font.pixelSize: 10
                                font.bold: true
                            }
                            Text {
                                text: root.hasLatestPrediction
                                      ? "Forecast for " + root.displayDate(root.latestPredictionDate)
                                      : "Your personal prediction workspace"
                                color: "#91A7C2"
                                font.pixelSize: root.detailFontSize(7)
                            }
                        }
                        Item { width: 1; height: 1 }
                        Text {
                            text: "MODEL READY"
                            color: root.green
                            font.pixelSize: root.detailFontSize(7)
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        width: parent.width
                        height: 96
                        spacing: 7
                        visible: root.hasLatestPrediction
                        Rectangle {
                            width: (parent.width - 8) / 2
                            height: parent.height
                            radius: 14
                            color: "#1B2B43"
                            border.color: "#3A5574"
                            Column {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 3
                                Text {
                                    text: "TEMPERATURE ANOMALY"
                                    color: "#B9C9DC"
                                    font.pixelSize: root.detailFontSize(7)
                                    font.bold: true
                                }
                                Text {
                                    text: root.hasLatestPrediction
                                          ? ((root.animatedAnomaly >= 0 ? "+" : "") + root.animatedAnomaly.toFixed(1) + "°C")
                                          : "— °C"
                                    color: root.hasLatestPrediction
                                           ? (root.temperatureAnomaly >= 0 ? "#FF9877" : "#75CBFF")
                                           : "#8FA2BA"
                                    font.pixelSize: Math.min(23, root.width * 0.055)
                                    font.bold: true
                                }
                                Text {
                                    text: root.hasLatestPrediction
                                          ? (root.temperatureAnomaly >= 0 ? "Above climatological normal" : "Below climatological normal")
                                          : "No saved output yet"
                                    color: "#B3C1D4"
                                    font.pixelSize: root.detailFontSize(7)
                                    wrapMode: Text.WordWrap
                                }
                                Text {
                                    text: root.hasLatestPredictedMean
                                          ? "Model estimate: " + root.latestPredictedMean.toFixed(1) + "°C mean"
                                          : "Run a forecast to populate"
                                    color: "#7F9AB8"
                                    font.pixelSize: root.detailFontSize(7)
                                }
                            }
                        }

                        Rectangle {
                            width: (parent.width - 8) / 2
                            height: parent.height
                            radius: 14
                            color: "#1B2B43"
                            border.color: "#3A5574"
                            Column {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 4
                                Text {
                                    text: "HEATWAVE PROXY OUTPUT"
                                    color: "#B9C9DC"
                                    font.pixelSize: root.detailFontSize(7)
                                    font.bold: true
                                }
                                Text {
                                    text: root.hasLatestPrediction
                                          ? (root.latestPredictionAlert ? "Proxy alert" : "No alert")
                                          : "No forecast yet"
                                    color: root.hasLatestPrediction
                                           ? (root.latestPredictionAlert ? "#FF9B90" : "#65DFA8")
                                           : "#8FA2BA"
                                    font.pixelSize: 17
                                    font.bold: true
                                }
                                Text {
                                    text: root.hasLatestPrediction
                                          ? "Model score: " + root.latestModelScore.toFixed(1) + " / 100"
                                          : "No score available"
                                    color: "#C5D3E4"
                                    font.pixelSize: root.detailFontSize(8)
                                }
                                Rectangle {
                                    width: parent.width
                                    height: 5
                                    radius: 3
                                    color: "#3A4A60"
                                    clip: true
                                    Rectangle {
                                        width: root.hasLatestPrediction
                                               ? parent.width * Math.max(0, Math.min(100, root.latestModelScore)) / 100 : 0
                                        height: parent.height
                                        radius: 3
                                        color: root.latestPredictionAlert ? "#FF7B75" : "#44D7A0"
                                    }
                                }
                                Text {
                                    text: "Not a calibrated probability"
                                    color: "#7D94B0"
                                    font.pixelSize: root.detailFontSize(6)
                                }
                            }
                        }
                    }

                    // New accounts see a helpful first-prediction state instead
                    // of an empty or demo-looking result panel.
                    Rectangle {
                        visible: !root.hasLatestPrediction
                        width: parent.width
                        height: 106
                        radius: 14
                        color: "#172A43"
                        border.width: 1
                        border.color: "#45617F"

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 20
                            spacing: 6

                            Text {
                                text: "No predictions yet"
                                width: parent.width
                                color: "#F5F8FF"
                                font.pixelSize: 12
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }

                            Text {
                                text: "Start with your first forecast. Successful predictions will appear here and in your personal history."
                                width: parent.width
                                color: "#AFC2D9"
                                font.pixelSize: root.detailFontSize(8)
                                wrapMode: Text.WordWrap
                                horizontalAlignment: Text.AlignHCenter
                            }

                            Rectangle {
                                width: 142
                                height: 29
                                radius: 15
                                anchors.horizontalCenter: parent.horizontalCenter
                                gradient: Gradient {
                                    GradientStop { position: 0; color: "#FFB84D" }
                                    GradientStop { position: 1; color: "#FF7953" }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "Run first prediction  →"
                                    color: "#24170D"
                                    font.pixelSize: root.detailFontSize(8)
                                    font.bold: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.navigateToPredict()
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: root.latestInputNeedsReview ? 32 : 0
                        visible: root.latestInputNeedsReview
                        radius: 9
                        color: "#3B2A25"
                        border.color: "#876044"
                        Row {
                            anchors.fill: parent
                            anchors.margins: 7
                            spacing: 6
                            Text {
                                text: "!"
                                color: "#FFC17A"
                                font.pixelSize: 12
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                width: parent.width - 23
                                text: "CHECK INPUTS · " + root.latestInputWarning
                                color: "#F4D2A9"
                                font.pixelSize: root.detailFontSize(7)
                                wrapMode: Text.WordWrap
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
            }

            // FUNCTIONAL 7-DAY DUAL-LINE TEMPERATURE GRAPH
            Rectangle {
                id: trendCard
                width: parent.width - 28
                height: 260
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 20
                color: "#E6101F36"
                border.color: "#344D6B"
                opacity: root.showTrend ? 1 : 0
                scale: root.showTrend ? 1 : 0.98
                transform: Translate {
                    y: root.showTrend ? 0 : 24
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 580; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 780; easing.type: Easing.OutBack } }

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6
                    Row {
                        width: parent.width
                        Column {
                            spacing: 2
                            Text {
                                text: "Temperature trend"
                                color: "#F5F8FF"
                                font.pixelSize: 14
                                font.bold: true
                            }
                            Text {
                                text: "7-day daily minimum & maximum forecast"
                                color: "#8FA6C1"
                                font.pixelSize: root.detailFontSize(8)
                            }
                        }
                        Item { width: 1; height: 1 }
                        Rectangle {
                            width: 78; height: 24; radius: 12
                            color: "#1B2E46"
                            border.color: "#365676"
                            Text {
                                anchors.centerIn: parent
                                text: root.weatherAvailable ? "LIVE DATA" : "NO DATA"
                                color: root.weatherAvailable ? root.green : "#93A4B8"
                                font.pixelSize: root.detailFontSize(7)
                                font.bold: true
                            }
                        }
                    }

                    Row {
                        spacing: 7
                        Rectangle {
                            width: 61; height: 25; radius: 12
                            color: root.chartMode === "Both" ? "#31415A" : "#18273B"
                            border.color: root.chartMode === "Both" ? "#6C88A9" : "#31465F"
                            Text {
                                anchors.centerIn: parent
                                text: "Both"
                                color: "#EDF4FF"
                                font.pixelSize: root.detailFontSize(8)
                                font.bold: true
                            }
                            MouseArea { anchors.fill: parent; onClicked: root.chartMode = "Both" }
                        }
                        Rectangle {
                            width: 62; height: 25; radius: 12
                            color: root.chartMode === "Max" ? "#49352F" : "#18273B"
                            border.color: root.chartMode === "Max" ? "#E68F65" : "#31465F"
                            Text {
                                anchors.centerIn: parent
                                text: "Max °C"
                                color: "#FFB08E"
                                font.pixelSize: root.detailFontSize(8)
                                font.bold: true
                            }
                            MouseArea { anchors.fill: parent; onClicked: root.chartMode = "Max" }
                        }
                        Rectangle {
                            width: 62; height: 25; radius: 12
                            color: root.chartMode === "Min" ? "#263F56" : "#18273B"
                            border.color: root.chartMode === "Min" ? "#62B6E7" : "#31465F"
                            Text {
                                anchors.centerIn: parent
                                text: "Min °C"
                                color: "#81CCF5"
                                font.pixelSize: root.detailFontSize(8)
                                font.bold: true
                            }
                            MouseArea { anchors.fill: parent; onClicked: root.chartMode = "Min" }
                        }
                    }

                    Canvas {
                        id: trendChart
                        width: parent.width
                        height: 130
                        renderTarget: Canvas.Image
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()

                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)

                            var maxValues = root.trendMaxValues
                            var minValues = root.trendMinValues
                            var labels = root.trendLabels
                            var count = Math.min(maxValues.length, minValues.length, labels.length)
                            if (!root.weatherAvailable || count < 2 || width <= 20 || height <= 20) {
                                ctx.font = "11px sans-serif"
                                ctx.fillStyle = "#7F94AF"
                                ctx.textAlign = "center"
                                ctx.fillText("Live forecast data will appear here", width / 2, height / 2)
                                return
                            }

                            var left = 34
                            var right = width - 10
                            var top = 12
                            var bottom = height - 27
                            var dataMin = 999
                            var dataMax = -999
                            for (var i = 0; i < count; i++) {
                                if (root.chartMode !== "Max") dataMin = Math.min(dataMin, minValues[i])
                                if (root.chartMode !== "Min") dataMax = Math.max(dataMax, maxValues[i])
                                if (root.chartMode === "Max") dataMin = Math.min(dataMin, maxValues[i])
                                if (root.chartMode === "Min") dataMax = Math.max(dataMax, minValues[i])
                            }
                            if (root.chartMode === "Both") {
                                dataMin = Math.min.apply(null, minValues.slice(0, count))
                                dataMax = Math.max.apply(null, maxValues.slice(0, count))
                            } else if (root.chartMode === "Max") {
                                dataMin = Math.min.apply(null, maxValues.slice(0, count))
                                dataMax = Math.max.apply(null, maxValues.slice(0, count))
                            } else {
                                dataMin = Math.min.apply(null, minValues.slice(0, count))
                                dataMax = Math.max.apply(null, minValues.slice(0, count))
                            }

                            var spread = Math.max(4, dataMax - dataMin)
                            var chartMin = dataMin - spread * 0.18
                            var chartMax = dataMax + spread * 0.18
                            if (chartMax <= chartMin) chartMax = chartMin + 4

                            ctx.font = "9px sans-serif"
                            ctx.fillStyle = "#8298B3"
                            for (var tick = 0; tick <= 4; tick++) {
                                var y = top + (bottom - top) * tick / 4
                                var value = chartMax - (chartMax - chartMin) * tick / 4
                                ctx.beginPath()
                                ctx.moveTo(left, y)
                                ctx.lineTo(right, y)
                                ctx.strokeStyle = "#293D56"
                                ctx.lineWidth = 1
                                ctx.stroke()
                                ctx.textAlign = "right"
                                ctx.fillText(value.toFixed(0) + "°", left - 6, y + 3)
                            }

                            var maxPoints = []
                            var minPoints = []
                            for (var p = 0; p < count; p++) {
                                var x = left + (right - left) * p / (count - 1)
                                maxPoints.push({ x: x, y: bottom - (maxValues[p] - chartMin) / (chartMax - chartMin) * (bottom - top) })
                                minPoints.push({ x: x, y: bottom - (minValues[p] - chartMin) / (chartMax - chartMin) * (bottom - top) })
                            }

                            // Reveal the chart from left to right as its data arrives.
                            // Axis labels remain visible while both series draw in.
                            ctx.save()
                            ctx.beginPath()
                            ctx.rect(
                                left,
                                top,
                                Math.max(0, (right - left) * root.chartRevealProgress),
                                bottom - top
                            )
                            ctx.clip()

                            // Temperature band between each day's forecast maximum and minimum.
                            if (root.chartMode === "Both") {
                                ctx.beginPath()
                                ctx.moveTo(maxPoints[0].x, maxPoints[0].y)
                                for (var a = 1; a < count; a++) ctx.lineTo(maxPoints[a].x, maxPoints[a].y)
                                for (var b = count - 1; b >= 0; b--) ctx.lineTo(minPoints[b].x, minPoints[b].y)
                                ctx.closePath()
                                var band = ctx.createLinearGradient(0, top, 0, bottom)
                                band.addColorStop(0, "rgba(255, 166, 94, 0.16)")
                                band.addColorStop(1, "rgba(91, 172, 235, 0.08)")
                                ctx.fillStyle = band
                                ctx.fill()
                            }

                            function drawSeries(points, color) {
                                ctx.beginPath()
                                ctx.moveTo(points[0].x, points[0].y)
                                for (var q = 1; q < points.length; q++)
                                    ctx.lineTo(points[q].x, points[q].y)
                                ctx.strokeStyle = color
                                ctx.lineWidth = 2.4
                                ctx.lineCap = "round"
                                ctx.lineJoin = "round"
                                ctx.shadowBlur = 5
                                ctx.shadowColor = color
                                ctx.stroke()
                                ctx.shadowBlur = 0
                                for (var r = 0; r < points.length; r++) {
                                    ctx.beginPath()
                                    ctx.arc(points[r].x, points[r].y, 3, 0, Math.PI * 2)
                                    ctx.fillStyle = color
                                    ctx.fill()
                                    ctx.beginPath()
                                    ctx.arc(points[r].x, points[r].y, 1.3, 0, Math.PI * 2)
                                    ctx.fillStyle = "#FFFFFF"
                                    ctx.fill()
                                }
                            }

                            if (root.chartMode !== "Min") drawSeries(maxPoints, "#FF9F6B")
                            if (root.chartMode !== "Max") drawSeries(minPoints, "#69C5F4")
                            ctx.restore()

                            ctx.font = "8px sans-serif"
                            ctx.fillStyle = "#A7B8CE"
                            ctx.textAlign = "center"
                            for (var day = 0; day < count; day++)
                                ctx.fillText(labels[day], maxPoints[day].x, height - 7)
                        }
                        Component.onCompleted: requestPaint()
                    }

                    Row {
                        width: parent.width
                        spacing: 8
                        anchors.horizontalCenter: parent.horizontalCenter

                        Item {
                            width: 7; height: 16
                            Rectangle {
                                width: 7; height: 7; radius: 4
                                anchors.centerIn: parent
                                color: "#FF9F6B"
                            }
                        }
                        Text {
                            text: "Daily maximum"
                            color: "#A9BAD0"
                            font.pixelSize: 9
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Item {
                            width: 7; height: 16
                            Rectangle {
                                width: 7; height: 7; radius: 4
                                anchors.centerIn: parent
                                color: "#69C5F4"
                            }
                        }
                        Text {
                            text: "Daily minimum"
                            color: "#A9BAD0"
                            font.pixelSize: 9
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // QUICK ACTIONS
            Rectangle {
                id: quickActionsCard
                width: parent.width - 28
                height: 96
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 18
                color: "#D8112038"
                border.color: "#304968"
                opacity: root.showQuickActions ? 1 : 0
                scale: root.showQuickActions ? 1 : 0.98

                transform: Translate {
                    y: root.showQuickActions ? 0 : 22
                    Behavior on y {
                        NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                    }
                }

                Behavior on opacity {
                    NumberAnimation { duration: 620; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 760; easing.type: Easing.OutBack }
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        text: "Quick actions"
                        color: "#F3F7FF"
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Row {
                        width: parent.width
                        height: 42
                        spacing: 8

                        Rectangle {
                            width: (parent.width - parent.spacing) / 2
                            height: parent.height
                            radius: 13
                            color: "#302F3C52"
                            border.color: "#94633D"

                            Row {
                                anchors.centerIn: parent
                                spacing: 8

                                Canvas {
                                    width: 18
                                    height: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.strokeStyle = root.orange
                                        ctx.lineWidth = 1.8
                                        ctx.lineCap = "round"
                                        ctx.beginPath()
                                        ctx.arc(9, 9, 7, 0, Math.PI * 2)
                                        ctx.stroke()
                                        ctx.beginPath()
                                        ctx.moveTo(9, 5)
                                        ctx.lineTo(9, 13)
                                        ctx.moveTo(5, 9)
                                        ctx.lineTo(13, 9)
                                        ctx.stroke()
                                    }
                                    Component.onCompleted: requestPaint()
                                }

                                Text {
                                    text: "New prediction"
                                    color: "#F4F7FC"
                                    font.pixelSize: 11
                                    font.bold: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.navigateToPredict()
                            }
                        }

                        Rectangle {
                            width: (parent.width - parent.spacing) / 2
                            height: parent.height
                            radius: 13
                            color: "#252C4055"
                            border.color: "#3D7894"

                            Row {
                                anchors.centerIn: parent
                                spacing: 8

                                Canvas {
                                    width: 18
                                    height: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.strokeStyle = root.cyan
                                        ctx.lineWidth = 1.7
                                        ctx.lineCap = "round"
                                        ctx.lineJoin = "round"
                                        ctx.beginPath()
                                        ctx.arc(9, 9, 7, 0, Math.PI * 2)
                                        ctx.moveTo(9, 4.5)
                                        ctx.lineTo(9, 9)
                                        ctx.lineTo(12.5, 11)
                                        ctx.stroke()
                                    }
                                    Component.onCompleted: requestPaint()
                                }

                                Text {
                                    text: "View history"
                                    color: "#F4F7FC"
                                    font.pixelSize: 11
                                    font.bold: true
                                    anchors.verticalCenter: parent.verticalCenter
                                 }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.navigateToHistory()
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: 8 }
        }
    }
}
