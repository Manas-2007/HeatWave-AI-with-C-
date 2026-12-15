import QtQuick
import QtQuick.Controls.Basic

Item {
    id: root

    // Centralized visual system: premium climate dashboard.
    readonly property color pageBg: "#07121D"
    readonly property color panel: "#122435"
    readonly property color panelRaised: "#182D40"
    readonly property color borderSoft: "#29465A"
    readonly property color textMain: "#F5F8FC"
    readonly property color textMuted: "#A9BAC9"
    readonly property color amber: "#FFB45C"
    readonly property color coral: "#FF806E"
    readonly property color aqua: "#63D5D0"
    readonly property color violet: "#B6A4FF"
    readonly property color green: "#65D6A4"

    readonly property int totalRecords: root.records.length
    readonly property int alertRecords: root.records.filter(function(r) { return !!r.heatwaveAlert }).length
    readonly property real averageAnomaly: {
        if (root.records.length === 0) return 0
        var sum = 0
        for (var i = 0; i < root.records.length; ++i)
            sum += Number(root.records[i].anomaly || 0)
        return sum / root.records.length
    }

    signal navigateToProfile()
    signal navigateToPredict()
    signal recordSelected(var record)

    property string selectedFilter: "All Records"
    property bool filterOpen: false
    property string exportStatus: ""

    property var filterOptions: [
        "All Records",
        "Temperature Anomaly",
        "Heatwave Prediction",
        "Both (Combined)"
    ]

    // Loaded from the currently authenticated user's private JSON history.
    property var records: historyStore.records

    Connections {
        target: (typeof historyStore !== "undefined") ? historyStore : null
        function onRecordsChanged() {
            root.records = historyStore.records
        }
    }

    readonly property var filteredRecords: {
        const query = searchField.text.trim().toLowerCase()

        return root.records.filter(function(record) {
            const matchesSearch = query.length === 0
                || String(record.date || "").toLowerCase().indexOf(query) !== -1
                || String(record.location || "").toLowerCase().indexOf(query) !== -1
                || String(record.forecastDate || "").toLowerCase().indexOf(query) !== -1

            let matchesFilter = true

            if (root.selectedFilter === "Temperature Anomaly")
                matchesFilter = record.hasAnomaly
            else if (root.selectedFilter === "Heatwave Prediction")
                matchesFilter = record.hasHeatwave
            else if (root.selectedFilter === "Both (Combined)")
                matchesFilter = record.hasAnomaly && record.hasHeatwave

            return matchesSearch && matchesFilter
        })
    }

    function csvCell(value) {
        const text = String(value === undefined || value === null ? "" : value)
        return '"' + text.replace(/"/g, '""') + '"'
    }

    function buildCsv() {
        const featureNames = [
            "T2M_MAX", "T2M_MIN", "T2M_RANGE", "RH2M",
            "PRECTOTCORR", "WS2M",
            "T2M_lag1", "T2M_lag2", "T2M_lag3", "T2M_lag4",
            "T2M_lag5", "T2M_lag6", "T2M_lag7",
            "T2M_climatology_mean", "day_of_year"
        ]

        const headers = [
            "Saved at UTC", "Issue date", "Forecast date", "Location",
            "Temperature anomaly (C)", "Heatwave model score (%)",
            "Heatwave proxy alert", "Classification threshold",
            "Regression model", "Classification model"
        ].concat(featureNames)

        let rows = [headers.map(csvCell).join(",")]

        for (let i = 0; i < root.filteredRecords.length; i++) {
            const record = root.filteredRecords[i]
            const inputs = record.input_features || ({})
            const reference = record.reference || ({})
            const results = record.results || ({})
            const models = record.models || ({})

            const values = [
                record.savedAtUtc,
                record.issueDate,
                record.forecastDate,
                record.location,
                Number(record.anomaly).toFixed(3),
                Number(record.score).toFixed(2),
                record.heatwaveAlert ? "Yes" : "No",
                results.classification_threshold,
                models.regression,
                models.classification
            ]

            for (let j = 0; j < featureNames.length; j++) {
                const key = featureNames[j]
                // Reference-derived fields are stored separately by HistoryStore.
                values.push(inputs[key] !== undefined ? inputs[key] : reference[key])
            }

            rows.push(values.map(csvCell).join(","))
        }

        return "\uFEFF" + rows.join("\r\n")
    }

    function exportFilteredRecords() {
        if (root.filteredRecords.length === 0) {
            root.exportStatus = "There are no records to export."
            return
        }

        if (typeof csvExporter === "undefined") {
            root.exportStatus = "CSV export helper is not connected yet."
            return
        }

        try {
            const csvText = root.buildCsv()
            if (!csvText || csvText.length < 10) {
                root.exportStatus = "Could not prepare the CSV file."
                return
            }

            const savedPath = csvExporter.saveCsv(csvText)
            if (savedPath && String(savedPath).length > 0) {
                root.exportStatus = "Exported " + root.filteredRecords.length
                        + " filtered records. Saved to: " + savedPath
                console.log("[History] CSV exported:", savedPath)
            } else {
                root.exportStatus = "Export failed. Check the app's Downloads folder permissions."
                console.error("[History] CSV exporter returned an empty path.")
            }
        } catch (error) {
            root.exportStatus = "CSV export failed: " + String(error)
            console.error("[History] CSV export exception:", error)
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.pageBg
    }

    Flickable {
        id: historyScroll

        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: historyContent.implicitHeight + 18
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: historyContent
            width: root.width
            spacing: 11

            // 1. Header and branding
            Item {
                id: historyHeader
                width: parent.width
                height: 158
                clip: true

                Image {
                    anchors.fill: parent
                    source: "../../assets/images/splash-background.png"
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    smooth: true
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#35040B1B" }
                        GradientStop { position: 0.60; color: "#65040B1B" }
                        GradientStop { position: 1.0; color: "#FF050D1E" }
                    }
                }

                Item {
                    width: parent.width - 28
                    height: 76
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter

                    Image {
                        anchors.left: parent.left
                        anchors.leftMargin: -40
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(root.width * 0.50, 190)
                        height: 66
                        source: "../../assets/images/heatwave-ai-logo.png"
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: true
                        smooth: true
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9

                        Rectangle {
                            width: 36
                            height: 36
                            radius: 18
                            color: "#55324765"
                            border.color: "#557DA9CE"

                            Canvas {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                onPaint: {
                                    var c = getContext("2d")
                                    c.clearRect(0, 0, width, height)
                                    c.strokeStyle = "#FFFFFF"
                                    c.lineWidth = 1.7
                                    c.lineCap = "round"
                                    c.lineJoin = "round"
                                    c.beginPath()
                                    c.moveTo(10, 3)
                                    c.bezierCurveTo(6, 3, 5, 6, 5, 10)
                                    c.lineTo(4, 14)
                                    c.lineTo(16, 14)
                                    c.lineTo(15, 10)
                                    c.bezierCurveTo(15, 6, 14, 3, 10, 3)
                                    c.stroke()
                                    c.beginPath()
                                    c.arc(10, 16, 1.7, 0, Math.PI * 2)
                                    c.stroke()
                                }
                            }

                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: "#FF5148"
                                anchors.right: parent.right
                                anchors.top: parent.top
                            }
                        }

                        Rectangle {
                            width: 38
                            height: 38
                            radius: 19
                            color: "#55334C6B"
                            border.color: "#718DB4"

                            Text {
                                anchors.centerIn: parent
                                text: "M"
                                color: "#FFFFFF"
                                font.pixelSize: 16
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.navigateToProfile()
                            }
                        }
                    }
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 20
                    spacing: 10

                    Canvas {
                        width: 29
                        height: 29
                        anchors.verticalCenter: parent.verticalCenter
                        onPaint: {
                            var c = getContext("2d")
                            c.clearRect(0, 0, width, height)
                            c.strokeStyle = "#F4F8FF"
                            c.lineWidth = 2
                            c.lineCap = "round"
                            c.beginPath()
                            c.arc(14.5, 14.5, 11, 0, Math.PI * 2)
                            c.moveTo(14.5, 7)
                            c.lineTo(14.5, 14.5)
                            c.lineTo(20, 17.5)
                            c.stroke()
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

                        Text {
                            text: "Prediction History"
                            color: "#FFFFFF"
                            font.pixelSize: Math.min(25, root.width * 0.060)
                            font.bold: true
                        }

                        Text {
                            text: "View and analyze your past predictions"
                            color: "#C5D5E9"
                            font.pixelSize: Math.min(14, root.width * 0.034)
                        }
                    }
                }
            }

            // 2. At-a-glance account statistics
            Row {
                width: parent.width - 32
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                Repeater {
                    model: [
                        { title: "TOTAL", value: String(root.totalRecords), note: "Saved forecasts", accent: root.aqua },
                        { title: "HEAT ALERTS", value: String(root.alertRecords), note: "High-heat flags", accent: root.coral },
                        { title: "AVG. ANOMALY", value: root.totalRecords ? ((root.averageAnomaly > 0 ? "+" : "") + root.averageAnomaly.toFixed(1) + "°") : "—", note: "Across records", accent: root.amber }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        width: (parent.width - 16) / 3
                        height: 78
                        radius: 15
                        color: "#14283A"
                        border.width: 1
                        border.color: "#2B465A"

                        Rectangle {
                            width: 3
                            height: parent.height - 22
                            radius: 2
                            color: modelData.accent
                            anchors.left: parent.left
                            anchors.leftMargin: 0
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 11
                            anchors.rightMargin: 7
                            anchors.topMargin: 10
                            anchors.bottomMargin: 8
                            spacing: 3

                            Text {
                                text: modelData.title
                                color: "#AFC0CF"
                                font.pixelSize: 8
                                font.bold: true
                                font.letterSpacing: 0.7
                            }

                            Text {
                                text: modelData.value
                                color: modelData.accent
                                font.pixelSize: 20
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: modelData.note
                                color: "#8FA3B5"
                                font.pixelSize: 8
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // 3. Search and filter controls
            Row {
                id: searchFilterRow
                width: parent.width - 32
                height: 48
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 9

                Rectangle {
                    id: searchBox
                    width: parent.width - filterButton.width - 9
                    height: 48
                    radius: 24
                    color: "#14283A"
                    border.width: 1
                    border.color: "#526D8DAF"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 13
                        anchors.rightMargin: 9
                        spacing: 8

                        Canvas {
                            width: 21
                            height: 21
                            anchors.verticalCenter: parent.verticalCenter
                            onPaint: {
                                var c = getContext("2d")
                                c.clearRect(0, 0, width, height)
                                c.strokeStyle = "#DCE8F2"
                                c.lineWidth = 2
                                c.lineCap = "round"
                                c.beginPath()
                                c.arc(8.5, 8.5, 5.5, 0, Math.PI * 2)
                                c.moveTo(12.5, 12.5)
                                c.lineTo(18, 18)
                                c.stroke()
                            }
                        }

                        TextField {
                            id: searchField
                            width: parent.width - 40
                            height: parent.height
                            placeholderText: "Search by date or location..."
                            color: "#FFFFFF"
                            placeholderTextColor: "#9FB1C9"
                            font.pixelSize: 14
                            verticalAlignment: TextInput.AlignVCenter
                            background: Item {}
                            selectByMouse: true
                        }
                    }
                }

                Button {
                    id: filterButton
                    width: 108
                    height: 48
                    hoverEnabled: true

                    background: Rectangle {
                        radius: 23
                        color: filterButton.down ? "#503E3444"
                              : filterButton.hovered ? "#352B3B50"
                              : "#321C2A40"
                        border.width: 1.4
                        border.color: filterButton.hovered ? "#FFD078" : "#FFB13F"
                    }

                    contentItem: Row {
                        spacing: 6
                        anchors.centerIn: parent

                        Canvas {
                            width: 17
                            height: 17
                            anchors.verticalCenter: parent.verticalCenter
                            onPaint: {
                                var c = getContext("2d")
                                c.clearRect(0, 0, width, height)
                                c.strokeStyle = "#FFFFFF"
                                c.lineWidth = 1.7
                                c.lineCap = "round"
                                c.lineJoin = "round"
                                c.beginPath()
                                c.moveTo(2, 3)
                                c.lineTo(15, 3)
                                c.lineTo(10, 9)
                                c.lineTo(10, 14)
                                c.lineTo(7, 12)
                                c.lineTo(7, 9)
                                c.closePath()
                                c.stroke()
                            }
                        }

                        Text {
                            text: "Filter"
                            color: "#FFFFFF"
                            font.pixelSize: 13
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Canvas {
                            width: 12
                            height: 12
                            anchors.verticalCenter: parent.verticalCenter
                            onPaint: {
                                var c = getContext("2d")
                                c.clearRect(0, 0, width, height)
                                c.strokeStyle = "#FFFFFF"
                                c.lineWidth = 1.7
                                c.lineCap = "round"
                                c.lineJoin = "round"
                                c.beginPath()
                                if (root.filterOpen) {
                                    c.moveTo(2, 8)
                                    c.lineTo(6, 4)
                                    c.lineTo(10, 8)
                                } else {
                                    c.moveTo(2, 4)
                                    c.lineTo(6, 8)
                                    c.lineTo(10, 4)
                                }
                                c.stroke()
                            }
                            Connections {
                                target: root
                                function onFilterOpenChanged() { parent.requestPaint() }
                            }
                        }
                    }

                    onClicked: {
                        if (root.filterOpen)
                            filterPopup.close()
                        else
                            filterPopup.open()
                    }
                }
            }

            // 4. Record count and CSV export
            Row {
                width: parent.width - 34
                height: 36
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: root.filteredRecords.length + " records"
                        color: "#E4ECF7"
                        font.pixelSize: 11
                        font.bold: true
                    }

                    Text {
                        text: root.selectedFilter
                        color: root.amber
                        font.pixelSize: 9
                    }
                }

                Item { width: 1; height: 1 }

                Button {
                    id: exportButton
                    width: 112
                    height: 32
                    anchors.verticalCenter: parent.verticalCenter
                    hoverEnabled: true

                    background: Rectangle {
                        radius: 16
                        color: exportButton.down ? "#263B55"
                              : exportButton.hovered ? "#263B55"
                              : "#251C2F46"
                        border.width: 1
                        border.color: exportButton.hovered ? "#FFCE83" : "#6385A9"
                    }

                    contentItem: Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Canvas {
                            width: 16
                            height: 16
                            anchors.verticalCenter: parent.verticalCenter
                            onPaint: {
                                var c = getContext("2d")
                                c.clearRect(0, 0, width, height)
                                c.strokeStyle = root.amber
                                c.lineWidth = 1.8
                                c.lineCap = "round"
                                c.lineJoin = "round"
                                c.beginPath()
                                c.moveTo(8, 2)
                                c.lineTo(8, 11)
                                c.moveTo(4, 7)
                                c.lineTo(8, 11)
                                c.lineTo(12, 7)
                                c.moveTo(3, 14)
                                c.lineTo(13, 14)
                                c.stroke()
                            }
                        }

                        Text {
                            text: "Export CSV"
                            color: "#F2F6FC"
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    onClicked: root.exportFilteredRecords()
                }
            }

            // Export feedback
            Text {
                width: parent.width - 36
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.exportStatus.length > 0
                text: root.exportStatus
                color: root.exportStatus.indexOf("Exported") === 0 ? "#72E2B0" : "#FFAB83"
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            // 5. Responsive history heading
            Rectangle {
                id: tableHeader
                width: parent.width - 32
                height: 32
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 9
                color: "#1A3043"
                border.color: root.borderSoft

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10

                    Text {
                        width: (parent.width - 2) * 0.36
                        text: "DATE / LOCATION"
                        color: "#9FB5D0"
                        font.pixelSize: 9
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        width: (parent.width - 2) * 0.27
                        text: "ANOMALY"
                        color: "#9FB5D0"
                        font.pixelSize: 9
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        width: (parent.width - 2) * 0.37
                        text: "HEATWAVE"
                        color: "#9FB5D0"
                        font.pixelSize: 9
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // 6. Prediction history cards
            Column {
                id: recordsColumn
                width: parent.width - 32
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                Repeater {
                    model: root.filteredRecords

                    delegate: Rectangle {
                        id: recordCard
                        required property var modelData
                        required property int index

                        width: recordsColumn.width
                        height: 86
                        radius: 17
                        color: "#14283A"
                        border.width: 1.2
                        border.color: modelData.accent

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 0

                            // Date and location column
                            Item {
                                width: (parent.width - 2) * 0.36
                                height: parent.height

                                Column {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    Row {
                                        spacing: 5
                                        Canvas {
                                            width: 13
                                            height: 13
                                            anchors.verticalCenter: parent.verticalCenter
                                            onPaint: {
                                                var c = getContext("2d")
                                                c.clearRect(0, 0, width, height)
                                                c.strokeStyle = "#B9C9D8"
                                                c.lineWidth = 1.2
                                                c.strokeRect(1.5, 2.5, 10, 9)
                                                c.beginPath()
                                                c.moveTo(1.5, 5)
                                                c.lineTo(11.5, 5)
                                                c.moveTo(4, 1)
                                                c.lineTo(4, 4)
                                                c.moveTo(9, 1)
                                                c.lineTo(9, 4)
                                                c.stroke()
                                            }
                                        }
                                        Text {
                                            text: modelData.date
                                            color: "#FFFFFF"
                                            font.pixelSize: 11
                                            font.bold: true
                                            anchors.verticalCenter: parent.verticalCenter
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Row {
                                        spacing: 5
                                        Canvas {
                                            width: 13
                                            height: 13
                                            anchors.verticalCenter: parent.verticalCenter
                                            onPaint: {
                                                var c = getContext("2d")
                                                c.clearRect(0, 0, width, height)
                                                c.strokeStyle = "#A9BAC9"
                                                c.lineWidth = 1.2
                                                c.beginPath()
                                                c.arc(6.5, 5.5, 3.5, Math.PI, 0)
                                                c.lineTo(6.5, 12)
                                                c.closePath()
                                                c.stroke()
                                                c.beginPath()
                                                c.arc(6.5, 5.5, 1, 0, Math.PI * 2)
                                                c.stroke()
                                            }
                                        }
                                        Text {
                                            text: modelData.location
                                            color: "#BAC9DC"
                                            font.pixelSize: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: 1
                                height: parent.height - 18
                                color: "#52647F9C"
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Anomaly column
                            Item {
                                width: (parent.width - 2) * 0.27
                                height: parent.height

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: (modelData.anomaly > 0 ? "+" : "")
                                              + Number(modelData.anomaly).toFixed(1) + "°C"
                                        color: modelData.anomaly >= 4 ? "#FF7773"
                                              : modelData.anomaly > 0 ? "#FFB24A"
                                              : "#49C9F0"
                                        font.pixelSize: 17
                                        font.bold: true
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }
                                }
                            }

                            Rectangle {
                                width: 1
                                height: parent.height - 18
                                color: "#52647F9C"
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Heatwave column with status badge
                            Item {
                                width: (parent.width - 2) * 0.37
                                height: parent.height

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: modelData.heatwave
                                        color: "#E7EEF8"
                                        font.pixelSize: 12
                                        font.bold: true
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }

                                    Rectangle {
                                        width: Math.min(parent.parent.width - 10, 106)
                                        height: 22
                                        radius: 11
                                        color: "#3A" + modelData.accent.substring(1)
                                        border.color: modelData.accent
                                        anchors.horizontalCenter: parent.horizontalCenter

                                        Text {
                                            anchors.centerIn: parent
                                            text: Number(modelData.score).toFixed(1) + "% model score"
                                            color: "#FFFFFF"
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.recordSelected(modelData)
                        }
                    }
                }

                Rectangle {
                    width: recordsColumn.width
                    height: root.records.length === 0 ? 154 : 96
                    radius: 18
                    color: "#14283A"
                    border.width: 1
                    border.color: root.records.length === 0 ? "#6484A6" : "#526D8DAF"
                    visible: root.filteredRecords.length === 0

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 24
                        spacing: 7

                        Text {
                            text: root.records.length === 0
                                  ? "Your prediction journey starts here"
                                  : "No matching records"
                            color: "#FFFFFF"
                            font.pixelSize: 13
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            text: root.records.length === 0
                                  ? "Run your first HeatWave AI prediction. Every successful forecast will be saved here automatically."
                                  : "Try a different date, location or filter."
                            color: "#AFC1D8"
                            font.pixelSize: 10
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                            wrapMode: Text.WordWrap
                        }

                        Rectangle {
                            visible: root.records.length === 0
                            width: 150
                            height: 31
                            radius: 16
                            anchors.horizontalCenter: parent.horizontalCenter
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#FFB84D" }
                                GradientStop { position: 1; color: "#FF7953" }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "Make first prediction  →"
                                color: "#25180F"
                                font.pixelSize: 9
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
            }

            Item {
                width: 1
                height: 14
            }
        }
    }

    // Dropdown is parented to this screen, not Overlay.overlay.
    // Its right edge aligns with the Filter button and stays on-screen.
    Popup {
        id: filterPopup

        parent: root
        width: Math.min(224, root.width - 24)
        height: 188
        padding: 8
        z: 100

        x: Math.max(12, root.width - width - 16)
        y: filterButton.mapToItem(root, 0, filterButton.height).y + 7

        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        onOpened: root.filterOpen = true
        onClosed: root.filterOpen = false

        background: Rectangle {
            radius: 16
            color: "#F0112037"
            border.width: 1.2
            border.color: "#829DBDDA"
        }

        contentItem: Column {
            spacing: 3

            Repeater {
                model: root.filterOptions

                delegate: Rectangle {
                    required property string modelData
                    width: filterPopup.width - 16
                    height: 39
                    radius: 10
                    color: root.selectedFilter === modelData ? "#35445F7D" : "transparent"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        spacing: 10

                        Rectangle {
                            width: 19
                            height: 19
                            radius: 10
                            border.width: 2
                            border.color: root.selectedFilter === modelData ? "#FFB63E" : "#93A6BD"
                            color: "transparent"
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                width: 9
                                height: 9
                                radius: 5
                                anchors.centerIn: parent
                                color: root.amber
                                visible: root.selectedFilter === modelData
                            }
                        }

                        Text {
                            text: modelData
                            color: "#F1F5FB"
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.selectedFilter = modelData
                            filterPopup.close()
                        }
                    }
                }
            }
        }
    }
}
