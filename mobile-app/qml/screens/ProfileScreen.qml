import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Qt.labs.settings 1.1

Item {
    id: root

    signal settingSelected(string settingName)
    signal logoutRequested()
    signal avatarEditRequested()
    signal navigateToHistory()
    signal navigateToPredict()

    // ------------------------------------------------------------
    // LOCAL PROFILE SETTINGS
    // The display name is stored locally on this device using QSettings.
    // It does not modify login credentials or a remote account.
    // ------------------------------------------------------------
    Settings {
        id: profileSettings
        category: "profile"
        property string displayName: "MANAS"
        property string accountEmail: ""
    }

    readonly property string profileName: profileSettings.displayName
    readonly property string profileEmail: profileSettings.accountEmail

    property var savedRecords: []
    property int totalPredictions: 0
    property int totalAlerts: 0

    property bool renameDialogVisible: false
    property string nameDraft: ""
    property string renameError: ""

    property bool infoDialogVisible: false
    property string infoTitle: ""
    property string infoDescription: ""
    property string infoBadge: "IN DEVELOPMENT"
    property color infoAccent: "#FFB84D"

    property bool logoutDialogVisible: false
    property bool deleteAccountDialogVisible: false
    property string deleteConfirmationText: ""
    property string deleteAccountError: ""
    property bool showToast: false
    property string toastMessage: ""

    property bool showHeader: false
    property bool showProfileCard: false
    property bool showActivityCard: false
    property bool showTools: false

    readonly property color pageBackground: "#050B17"
    readonly property color cardColor: "#101D31"
    readonly property color cardBorder: "#304966"
    readonly property color primaryText: "#F4F7FD"
    readonly property color secondaryText: "#A7B9D0"
    readonly property color orange: "#FFAE45"
    readonly property color cyan: "#55D9EF"
    readonly property color green: "#4BD59D"
    readonly property color red: "#FF817C"

    Component.onCompleted: {
        syncAuthenticatedProfile()
        refreshActivity()
        entranceAnimation.start()
    }

    function syncAuthenticatedProfile() {
        try {
            if (typeof authStore !== "undefined" && authStore !== null
                    && authStore.authenticated) {
                if (String(authStore.currentDisplayName || "").length > 0)
                    profileSettings.displayName = authStore.currentDisplayName
                profileSettings.accountEmail = authStore.currentEmail
            }
        } catch (error) {
            console.warn("[Profile] Could not sync local account details: " + String(error))
        }
    }

    Connections {
        target: (typeof authStore !== "undefined") ? authStore : null
        function onAuthenticationChanged() {
            root.syncAuthenticatedProfile()
        }
    }

    // ------------------------------------------------------------
    // PROFILE + ACTIVITY FUNCTIONS
    // ------------------------------------------------------------
    function initialsFor(value) {
        var cleaned = String(value || "").trim()
        if (cleaned.length === 0)
            return "U"

        var parts = cleaned.split(/\s+/)
        if (parts.length > 1)
            return (parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase()

        return cleaned.substring(0, 2).toUpperCase()
    }

    function refreshActivity() {
        var records = []
        try {
            if (typeof historyStore !== "undefined" && historyStore !== null)
                records = historyStore.records || []
        } catch (error) {
            console.warn("[Profile] Could not read prediction history: " + String(error))
        }

        root.savedRecords = records
        root.totalPredictions = records.length

        var alerts = 0
        for (var i = 0; i < records.length; i++) {
            if (records[i].heatwaveAlert === true)
                alerts++
        }
        root.totalAlerts = alerts
    }

    function openRenameDialog() {
        root.nameDraft = root.profileName
        root.renameError = ""
        root.renameDialogVisible = true
        Qt.callLater(function() {
            nameInput.forceActiveFocus()
            nameInput.selectAll()
        })
    }

    function saveDisplayName() {
        var cleaned = root.nameDraft.trim().replace(/\s+/g, " ")

        if (cleaned.length < 2) {
            root.renameError = "Please enter at least 2 characters."
            return
        }

        if (cleaned.length > 32) {
            root.renameError = "Name must be 32 characters or fewer."
            return
        }

        if (typeof authStore !== "undefined" && authStore !== null
                && authStore.authenticated) {
            if (!authStore.updateDisplayName(cleaned)) {
                root.renameError = "Could not save the name to your local account. Please try again."
                return
            }
        }

        profileSettings.displayName = cleaned
        root.renameDialogVisible = false
        root.showToastMessage("Display name updated successfully.")
    }

    function showToastMessage(message) {
        root.toastMessage = message
        root.showToast = true
        toastTimer.restart()
    }

    function openDevelopment(title, description) {
        root.infoTitle = title
        root.infoDescription = description
        root.infoBadge = "IN DEVELOPMENT"
        root.infoAccent = root.orange
        root.infoDialogVisible = true
    }

    function openAbout() {
        root.infoTitle = "About HeatWave AI"
        root.infoDescription = "HeatWave AI is a climate-intelligence application for live weather monitoring, next-day temperature anomaly forecasting and heatwave proxy analysis. Weather readings are provided by Open-Meteo. Predictions are produced by the locally connected FastAPI machine-learning service."
        root.infoBadge = "APP INFORMATION"
        root.infoAccent = root.cyan
        root.infoDialogVisible = true
    }

    Connections {
        target: (typeof historyStore !== "undefined") ? historyStore : null
        function onRecordsChanged() {
            root.refreshActivity()
        }
    }

    // ------------------------------------------------------------
    // ANIMATIONS + TOAST TIMER
    // ------------------------------------------------------------
    SequentialAnimation {
        id: entranceAnimation
        PauseAnimation { duration: 70 }
        PropertyAction { target: root; property: "showHeader"; value: true }
        PauseAnimation { duration: 80 }
        PropertyAction { target: root; property: "showProfileCard"; value: true }
        PauseAnimation { duration: 90 }
        PropertyAction { target: root; property: "showActivityCard"; value: true }
        PauseAnimation { duration: 90 }
        PropertyAction { target: root; property: "showTools"; value: true }
    }

    Timer {
        id: toastTimer
        interval: 2300
        repeat: false
        onTriggered: root.showToast = false
    }

    // ------------------------------------------------------------
    // BACKGROUND
    // ------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: root.pageBackground
    }

    Rectangle {
        width: 260
        height: 260
        radius: 130
        x: root.width - 150
        y: 210
        color: "#164F79"
        opacity: 0.10
    }

    Rectangle {
        width: 220
        height: 220
        radius: 110
        x: -140
        y: root.height * 0.55
        color: "#A94D2E"
        opacity: 0.055
    }

    // ------------------------------------------------------------
    // SCROLLABLE PROFILE PAGE
    // ------------------------------------------------------------
    Flickable {
        id: profileScroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: profileContent.implicitHeight + 22
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 2500

        Column {
            id: profileContent
            width: root.width
            spacing: 12

            // ----------------------------------------------------
            // HEADER
            // ----------------------------------------------------
            Item {
                id: profileHeader
                width: parent.width
                height: 112
                clip: true
                opacity: root.showHeader ? 1 : 0
                transform: Translate {
                    y: root.showHeader ? 0 : 10
                    Behavior on y { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
                }

                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

                Image {
                    anchors.fill: parent
                    source: "../../assets/images/splash-background.png"
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    smooth: true

                    NumberAnimation on scale {
                        from: 1.0
                        to: 1.045
                        duration: 20000
                        loops: Animation.Infinite
                        easing.type: Easing.InOutSine
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#25040B1B" }
                        GradientStop { position: 0.58; color: "#79040B1B" }
                        GradientStop { position: 1.0; color: "#FF050B17" }
                    }
                }

                Image {
                    anchors.left: parent.left
                    anchors.leftMargin: -25
                    anchors.top: parent.top
                    anchors.topMargin: 1
                    width: Math.min(root.width * 0.58, 218)
                    height: 74
                    source: "../../assets/images/heatwave-ai-logo.png"
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 18
                    anchors.topMargin: 17
                    width: 42
                    height: 42
                    radius: 21
                    color: "#55334C6B"
                    border.color: "#718DB4"

                    Text {
                        anchors.centerIn: parent
                        text: root.initialsFor(root.profileName)
                        color: "#FFFFFF"
                        font.pixelSize: 15
                        font.bold: true
                    }
                }

            }

            // ----------------------------------------------------
            // ACCOUNT IDENTITY CARD
            // ----------------------------------------------------
            Rectangle {
                id: identityCard
                width: parent.width - 28
                height: 160
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 21
                color: "#E6102038"
                border.width: 1.2
                border.color: "#466A8DAF"
                opacity: root.showProfileCard ? 1 : 0
                scale: root.showProfileCard ? 1 : 0.975

                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 520; easing.type: Easing.OutBack } }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 20
                    color: "transparent"
                    border.width: 1
                    border.color: "#172E4B"
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 12

                    Rectangle {
                        width: 70
                        height: 70
                        radius: 35
                        anchors.verticalCenter: parent.verticalCenter

                        gradient: Gradient {
                            GradientStop { position: 0; color: "#63DDF0" }
                            GradientStop { position: 0.55; color: "#5A8DDE" }
                            GradientStop { position: 1; color: "#C36CCF" }
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: 32
                            color: "#172A43"
                            border.color: "#91C5EA"

                            Text {
                                anchors.centerIn: parent
                                text: root.initialsFor(root.profileName)
                                color: "#FFFFFF"
                                font.pixelSize: 23
                                font.bold: true
                            }
                        }
                    }

                    Column {
                        width: parent.width - 82
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Text {
                            text: "DISPLAY NAME"
                            color: "#89A4C2"
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 1.0
                        }

                        Text {
                            width: parent.width
                            text: root.profileName
                            color: "#FFFFFF"
                            font.pixelSize: 21
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: root.profileEmail.length > 0
                                  ? root.profileEmail
                                  : "Login email is not connected to this profile yet"
                            color: "#B8C9DC"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            width: 112
                            height: 29
                            radius: 15
                            color: renameMouse.containsMouse ? "#3B4B6179" : "#24364D65"
                            border.width: 1
                            border.color: "#6B8BA9"

                            Behavior on color { ColorAnimation { duration: 150 } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: "✎"
                                    color: "#FFBE67"
                                    font.pixelSize: 12
                                }
                                Text {
                                    text: "Edit name"
                                    color: "#F5F8FF"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: renameMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openRenameDialog()
                            }
                        }
                    }
                }

                Rectangle {
                    width: 54
                    height: 3
                    radius: 2
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 1
                    anchors.rightMargin: 22
                    color: "#FFB14D"
                    opacity: 0.8
                }
            }

            // ----------------------------------------------------
            // REAL ACTIVITY SUMMARY
            // ----------------------------------------------------
            Rectangle {
                id: activityCard
                width: parent.width - 28
                height: 120
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 18
                color: "#D8112038"
                border.width: 1
                border.color: "#304968"
                opacity: root.showActivityCard ? 1 : 0
                transform: Translate {
                    y: root.showActivityCard ? 0 : 9
                    Behavior on y { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }
                }

                Behavior on opacity { NumberAnimation { duration: 440; easing.type: Easing.OutCubic } }

                Column {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 8

                    Row {
                        width: parent.width
                        Text {
                            text: "YOUR ACTIVITY"
                            color: "#C0D0E3"
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.8
                        }
                        Item { width: 1; height: 1 }
                        Text {
                            text: root.totalPredictions + " saved"
                            color: root.orange
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }

                    Row {
                        width: parent.width
                        height: 43
                        spacing: 4

                        Repeater {
                            model: [
                                { value: String(root.totalPredictions), label: "PREDICTIONS", color: "#55DDF2" },
                                { value: String(root.totalAlerts), label: "PROXY ALERTS", color: "#FF8A83" }
                            ]

                            delegate: Item {
                                required property var modelData
                                width: (parent.width - 4) / 2
                                height: parent.height

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 2
                                    Text {
                                        text: modelData.value
                                        color: modelData.color
                                        font.pixelSize: 20
                                        font.bold: true
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }
                                    Text {
                                        text: modelData.label
                                        color: "#8FA4BE"
                                        font.pixelSize: 9
                                        font.bold: true
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 25
                        radius: 12
                        color: "#23364F65"
                        border.color: "#3F607E"

                       Row {
    anchors.centerIn: parent
    spacing: 8

    // Clock icon
    Canvas {
        width: 15
        height: 15
        anchors.verticalCenter: parent.verticalCenter

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            ctx.strokeStyle = "#62D7EE"
            ctx.lineWidth = 1.5

            ctx.beginPath()
            ctx.arc(7.5, 7.5, 6, 0, Math.PI * 2)
            ctx.moveTo(7.5, 4)
            ctx.lineTo(7.5, 7.5)
            ctx.lineTo(10.5, 9)
            ctx.stroke()
        }
    }

    Text {
        text: "View prediction history"
        color: "#EAF3FC"
        font.pixelSize: 10
        font.bold: true
        anchors.verticalCenter: parent.verticalCenter
    }

    Text {
        text: "›"
        color: "#FFBD64"
        font.pixelSize: 18
        font.bold: true
        anchors.verticalCenter: parent.verticalCenter
    }
}

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.navigateToHistory()
                        }
                    }
                }
            }

            // ----------------------------------------------------
            // ACCOUNT TOOLS - ONLY REAL / CLEARLY LABELLED FEATURES
            // ----------------------------------------------------
            Column {
                width: parent.width - 28
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                opacity: root.showTools ? 1 : 0
                transform: Translate {
                    y: root.showTools ? 0 : 10
                    Behavior on y { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                }

                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

                Text {
                    text: "ACCOUNT & APP"
                    color: "#8EA5C0"
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 1.1
                    leftPadding: 2
                }

                // Functional: start a new prediction.
                Rectangle {
                    width: parent.width
                    height: 54
                    radius: 15
                    color: predictMouse.containsMouse ? "#E01C3855" : "#C811223A"
                    border.width: 1
                    border.color: predictMouse.containsMouse ? "#E8A65D" : "#3A5877"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 11

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                            width: 34
                            height: 34
                            radius: 11
                            color: "#2A594C37"
                            Text { anchors.centerIn: parent; text: "✣"; color: "#FFB45A"; font.pixelSize: 18 }
                        }

                        Column {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2
                            Text { text: "New prediction"; color: "#F4F7FD"; font.pixelSize: 12; font.bold: true }
                            Text { text: "Open the forecasting studio"; color: "#9FB2C9"; font.pixelSize: 10 }
                        }

                        Text {
                            text: "›"
                            color: "#EAF2FC"
                            font.pixelSize: 25
                            font.bold: true
                            Layout.preferredWidth: 22
                            Layout.alignment: Qt.AlignVCenter
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    MouseArea {
                        id: predictMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.navigateToPredict()
                    }
                }

                // Development feature cards: show a transparent status popup.
                Repeater {
                    model: [
                        {
                            icon: "♧",
                            title: "Notification preferences",
                            description: "Personalized heatwave alerts and reminders",
                            detail: "Notification scheduling, alert permissions and personalized reminder controls are planned for a future update. No notifications are being sent by this version."
                        },
                        {
                            icon: "⌖",
                            title: "Saved locations",
                            description: "Manage multiple cities and weather locations",
                            detail: "Multiple saved cities, location switching and per-location forecast dashboards are planned. The current live weather dashboard uses Gwalior coordinates."
                        },
                        {
                            icon: "AI",
                            title: "Model settings",
                            description: "Model details, thresholds and advanced controls",
                            detail: "Advanced model configuration, threshold selection and model diagnostics are planned. Current predictions use the configured backend models and threshold."
                        }
                    ]

                    delegate: Rectangle {
                        id: developmentCard
                        required property var modelData
                        width: parent.width
                        height: 54
                        radius: 15
                        color: developmentMouse.containsMouse ? "#D51C3048" : "#B8112037"
                        border.width: 1
                        border.color: developmentMouse.containsMouse ? "#A47A52" : "#344D69"

                        Behavior on color { ColorAnimation { duration: 140 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 11
                            spacing: 11

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                Layout.alignment: Qt.AlignVCenter
                                width: 34
                                height: 34
                                radius: 11
                                color: "#293B5169"
                                border.color: "#354E6C"

                                Text {
                                    anchors.centerIn: parent
                                    text: developmentCard.modelData.icon
                                    color: developmentCard.modelData.icon === "AI" ? "#5AD9F1" : "#E8B76C"
                                    font.pixelSize: developmentCard.modelData.icon === "AI" ? 13 : 18
                                    font.bold: true
                                }
                            }

                            Column {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: developmentCard.modelData.title
                                    color: "#F1F5FB"
                                    font.pixelSize: 11
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: "IN DEVELOPMENT"
                                    color: "#E7B56F"
                                    font.pixelSize: 8
                                    font.bold: true
                                    font.letterSpacing: 0.6
                                }
                            }

                            Text {
                                text: "›"
                                color: "#DCE7F4"
                                font.pixelSize: 25
                                font.bold: true
                                Layout.preferredWidth: 22
                                Layout.alignment: Qt.AlignVCenter
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        MouseArea {
                            id: developmentMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openDevelopment(
                                developmentCard.modelData.title,
                                developmentCard.modelData.detail
                            )
                        }
                    }
                }

                // Functional about card.
                Rectangle {
                    width: parent.width
                    height: 54
                    radius: 15
                    color: aboutMouse.containsMouse ? "#D51A3C56" : "#B8112037"
                    border.width: 1
                    border.color: aboutMouse.containsMouse ? "#58BFE0" : "#344D69"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 11
                        spacing: 11

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                            width: 34; height: 34; radius: 11
                            color: "#25334D67"
                            Text { anchors.centerIn: parent; text: "ⓘ"; color: "#62D7F0"; font.pixelSize: 18 }
                        }

                        Column {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2
                            Text { text: "About HeatWave AI"; color: "#F1F5FB"; font.pixelSize: 11; font.bold: true }
                            Text { text: "Version and application information"; color: "#9FB2C9"; font.pixelSize: 10 }
                        }

                        Text {
                            text: "›"
                            color: "#DCE7F4"
                            font.pixelSize: 25
                            font.bold: true
                            Layout.preferredWidth: 22
                            Layout.alignment: Qt.AlignVCenter
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    MouseArea {
                        id: aboutMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openAbout()
                    }
                }
            }

            // ----------------------------------------------------
            // LOGOUT
            // ----------------------------------------------------
            Rectangle {
                width: parent.width - 28
                height: 49
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 15
                color: logoutMouse.containsMouse ? "#4C342C3A" : "#25202A3B"
                border.width: 1
                border.color: logoutMouse.containsMouse ? "#FF8A83" : "#704E6680"
                opacity: root.showTools ? 1 : 0

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on opacity { NumberAnimation { duration: 400 } }

                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Text { text: "↪"; color: "#FF8A83"; font.pixelSize: 17 }
                    Text { text: "Log out"; color: "#FFB0AA"; font.pixelSize: 12; font.bold: true }
                }

                MouseArea {
                    id: logoutMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.logoutDialogVisible = true
                }
            }

            // PERMANENT ACCOUNT DELETION (separate from logout)
            Rectangle {
                width: parent.width - 28
                height: 47
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 15
                color: deleteAccountMouse.containsMouse ? "#522E202D" : "#211A202C"
                border.width: 1
                border.color: deleteAccountMouse.containsMouse ? "#FF777D" : "#744A596B"
                opacity: root.showTools ? 1 : 0

                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on opacity { NumberAnimation { duration: 400 } }

                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Canvas {
                        width: 17
                        height: 19
                        anchors.verticalCenter: parent.verticalCenter
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = "#FF8589"
                            ctx.lineWidth = 1.6
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"
                            ctx.beginPath()
                            ctx.moveTo(3, 5)
                            ctx.lineTo(14, 5)
                            ctx.moveTo(5, 5)
                            ctx.lineTo(6, 17)
                            ctx.lineTo(12, 17)
                            ctx.lineTo(13, 5)
                            ctx.moveTo(7, 2)
                            ctx.lineTo(11, 2)
                            ctx.moveTo(7, 8)
                            ctx.lineTo(7, 14)
                            ctx.moveTo(11, 8)
                            ctx.lineTo(11, 14)
                            ctx.stroke()
                        }
                    }
                    Text { text: "Delete account permanently"; color: "#FF9B9D"; font.pixelSize: 11; font.bold: true }
                }

                MouseArea {
                    id: deleteAccountMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.deleteConfirmationText = ""
                        root.deleteAccountError = ""
                        root.deleteAccountDialogVisible = true
                    }
                }
            }

            Item { width: 1; height: 8 }
        }
    }

    // ------------------------------------------------------------
    // RENAME DISPLAY NAME MODAL
    // ------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        visible: root.renameDialogVisible
        z: 50
        color: "#B9000712"
        opacity: root.renameDialogVisible ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 160 } }

        MouseArea { anchors.fill: parent }

        Rectangle {
            width: Math.min(parent.width - 38, 350)
            height: 222
            anchors.centerIn: parent
            radius: 22
            color: "#F0122036"
            border.width: 1.2
            border.color: "#6284A6"

            Column {
                anchors.fill: parent
                anchors.margins: 17
                spacing: 10

                Text {
                    text: "Edit display name"
                    color: "#FFFFFF"
                    font.pixelSize: 17
                    font.bold: true
                }

                Text {
                    width: parent.width
                    text: "This name is saved locally on this device. It does not change your login credentials."
                    color: "#AFC1D7"
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                }

                TextField {
                    id: nameInput
                    width: parent.width
                    height: 42
                    text: root.nameDraft
                    placeholderText: "Enter your name"
                    maximumLength: 32
                    color: "#FFFFFF"
                    placeholderTextColor: "#7F93AC"
                    font.pixelSize: 12
                    selectByMouse: true
                    background: Rectangle {
                        radius: 11
                        color: "#1B2C43"
                        border.width: nameInput.activeFocus ? 1.4 : 1
                        border.color: nameInput.activeFocus ? "#FFB14D" : "#405A77"
                    }
                    onTextChanged: root.nameDraft = text
                    onAccepted: root.saveDisplayName()
                }

                Text {
                    visible: root.renameError.length > 0
                    text: root.renameError
                    color: "#FF9D98"
                    font.pixelSize: 8
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        color: "#293B526D"
                        border.color: "#526C89"
                        Text { anchors.centerIn: parent; text: "Cancel"; color: "#D9E4F2"; font.pixelSize: 12; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.renameDialogVisible = false
                        }
                    }

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#FFB94D" }
                            GradientStop { position: 1; color: "#FF7B50" }
                        }
                        Text { anchors.centerIn: parent; text: "Save name"; color: "#21170F"; font.pixelSize: 12; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.saveDisplayName()
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------
    // IN-DEVELOPMENT / ABOUT POPUP
    // ------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        visible: root.infoDialogVisible
        z: 51
        color: "#B9000712"
        opacity: root.infoDialogVisible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        MouseArea { anchors.fill: parent }

        Rectangle {
            width: Math.min(parent.width - 38, 350)
            height: infoBody.implicitHeight + 104
            anchors.centerIn: parent
            radius: 22
            color: "#F0122036"
            border.width: 1.2
            border.color: root.infoAccent

            Column {
                id: infoBody
                anchors.fill: parent
                anchors.margins: 18
                spacing: 11

                Rectangle {
                    width: 42
                    height: 42
                    radius: 14
                    color: "#273B526B"
                    border.color: root.infoAccent
                    Text {
                        anchors.centerIn: parent
                        text: root.infoBadge === "IN DEVELOPMENT" ? "⚙" : "ⓘ"
                        color: root.infoAccent
                        font.pixelSize: 21
                    }
                }

                Text {
                    width: parent.width
                    text: root.infoTitle
                    color: "#FFFFFF"
                    font.pixelSize: 17
                    font.bold: true
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    width: 122
                    height: 22
                    radius: 11
                    color: "#25384E61"
                    border.color: root.infoAccent
                    Text {
                        anchors.centerIn: parent
                        text: root.infoBadge
                        color: root.infoAccent
                        font.pixelSize: 7
                        font.bold: true
                    }
                }

                Text {
                    width: parent.width
                    text: root.infoDescription
                    color: "#B8C9DD"
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                    lineHeight: 1.2
                }

                Rectangle {
                    width: parent.width
                    height: 38
                    radius: 12
                    color: "#2A3C536C"
                    border.color: "#526A85"
                    Text { anchors.centerIn: parent; text: "Got it"; color: "#F1F6FC"; font.pixelSize: 12; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.infoDialogVisible = false
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------
    // LOGOUT CONFIRMATION
    // ------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        visible: root.logoutDialogVisible
        z: 52
        color: "#BC000711"
        MouseArea { anchors.fill: parent }

        Rectangle {
            width: Math.min(parent.width - 42, 330)
            height: 174
            anchors.centerIn: parent
            radius: 21
            color: "#F0122036"
            border.width: 1.2
            border.color: "#A65D667A"

            Column {
                anchors.fill: parent
                anchors.margins: 17
                spacing: 10

                Text { text: "Log out of HeatWave AI?"; color: "#FFFFFF"; font.pixelSize: 15; font.bold: true }
                Text {
                    width: parent.width
                    text: "Your locally saved prediction history and display name will remain on this device."
                    color: "#AFC1D7"
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                }
                Item { width: 1; height: 2 }
                Row {
                    width: parent.width
                    spacing: 8
                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        color: "#293B526D"
                        border.color: "#526C89"
                        Text { anchors.centerIn: parent; text: "Stay"; color: "#E4EDF8"; font.pixelSize: 12; font.bold: true }
                        MouseArea { anchors.fill: parent; onClicked: root.logoutDialogVisible = false }
                    }
                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        color: "#58352D3A"
                        border.color: "#D8797D"
                        Text { anchors.centerIn: parent; text: "Log out"; color: "#FFA6A0"; font.pixelSize: 12; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.logoutDialogVisible = false
                                root.logoutRequested()
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------
    // PERMANENT DELETE ACCOUNT CONFIRMATION
    // ------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        visible: root.deleteAccountDialogVisible
        z: 59
        color: "#D0000611"
        opacity: root.deleteAccountDialogVisible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 170 } }
        MouseArea { anchors.fill: parent }

        Rectangle {
            width: Math.min(parent.width - 38, 350)
            height: deleteDialogContent.implicitHeight + 34
            anchors.centerIn: parent
            radius: 22
            color: "#F0182035"
            border.width: 1.3
            border.color: "#C66B747F"

            Column {
                id: deleteDialogContent
                anchors.fill: parent
                anchors.margins: 17
                spacing: 10

                Row {
                    spacing: 8
                    Text { text: "⚠"; color: "#FF8589"; font.pixelSize: 20 }
                    Text { text: "Delete this account?"; color: "#FFFFFF"; font.pixelSize: 16; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                }

                Text {
                    width: parent.width
                    text: "This permanently removes the local account, password verifier, remembered session, display profile and all prediction history saved for " + root.profileEmail + ". This cannot be undone. Other accounts on this device are not affected."
                    color: "#C2CDDC"
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                }

                Text {
                    text: "Type DELETE to confirm"
                    color: "#FFB3A1"
                    font.pixelSize: 9
                    font.bold: true
                }

                TextField {
                    id: deleteConfirmField
                    width: parent.width
                    height: 40
                    text: root.deleteConfirmationText
                    placeholderText: "DELETE"
                    maximumLength: 6
                    color: "#FFFFFF"
                    placeholderTextColor: "#8497AF"
                    font.pixelSize: 11
                    selectByMouse: true
                    background: Rectangle {
                        radius: 10
                        color: "#1A2A40"
                        border.width: deleteConfirmField.activeFocus ? 1.4 : 1
                        border.color: deleteConfirmField.activeFocus ? "#FF8589" : "#53677F"
                    }
                    onTextChanged: root.deleteConfirmationText = text
                }

                Text {
                    visible: root.deleteAccountError.length > 0
                    width: parent.width
                    text: root.deleteAccountError
                    color: "#FF9696"
                    font.pixelSize: 8
                    wrapMode: Text.WordWrap
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        color: "#293B526D"
                        border.color: "#526C89"
                        Text { anchors.centerIn: parent; text: "Cancel"; color: "#E1EAF5"; font.pixelSize: 12; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.deleteAccountDialogVisible = false
                        }
                    }

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        color: root.deleteConfirmationText === "DELETE" ? "#A9363D" : "#49343A"
                        border.color: root.deleteConfirmationText === "DELETE" ? "#FF8589" : "#77575D"
                        opacity: root.deleteConfirmationText === "DELETE" ? 1 : 0.55

                        Text { anchors.centerIn: parent; text: "Delete forever"; color: "#FFFFFF"; font.pixelSize: 11; font.bold: true }

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.deleteConfirmationText === "DELETE"
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                root.deleteAccountError = ""
                                if (typeof authStore === "undefined" || authStore === null) {
                                    root.deleteAccountError = "Account storage is unavailable."
                                    return
                                }
                                var response = authStore.deleteCurrentAccount()
                                if (!response || response.success !== true) {
                                    root.deleteAccountError = response && response.message
                                            ? response.message
                                            : "Account deletion failed. Please try again."
                                } else {
                                    root.deleteAccountDialogVisible = false
                                    root.showToastMessage("Account and its personal history deleted.")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------
    // TOAST FEEDBACK
    // ------------------------------------------------------------
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 15
        z: 60
        visible: root.showToast
        width: Math.min(root.width - 42, toastText.implicitWidth + 34)
        height: 38
        radius: 19
        color: "#E5253D55"
        border.color: "#6E91B4"
        opacity: root.showToast ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 160 } }

        Text {
            id: toastText
            anchors.centerIn: parent
            text: root.toastMessage
            color: "#F2F7FD"
            font.pixelSize: 9
        }
    }
}
