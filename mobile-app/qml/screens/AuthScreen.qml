import QtQuick
import QtQuick.Controls.Basic

Item {
    id: root

    // Authentication state
    property bool registerMode: false
    property bool passwordVisible: false
    property bool rememberMe: true
    property bool isSubmitting: false
    property bool statusIsError: true
    property string statusMessage: ""

    signal authenticationSucceeded(string displayName, string email)
    signal loginRequested(string email, string password)
    signal registerRequested(string email, string password)
    signal forgotPasswordRequested(string email)
    signal socialLoginRequested(string provider)

    // Background image
    Image {
        anchors.fill: parent
        source: "../../assets/images/splash-background.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    // Dark overlay
    Rectangle {
        anchors.fill: parent

        gradient: Gradient {
            GradientStop { position: 0.0; color: "#B0051025" }
            GradientStop { position: 0.55; color: "#60040D20" }
            GradientStop { position: 1.0; color: "#C0081125" }
        }
    }


    // Fixed header: logo and welcome text never move while registering.
    Column {
        id: fixedHeader
        width: parent.width
        anchors.top: parent.top
        anchors.topMargin: 8
        spacing: 3

    // Brand logo
        Image {
            width: Math.min(root.width * 0.67, 270)
            height: width / 1.777
            anchors.horizontalCenter: parent.horizontalCenter
            source: "../../assets/images/heatwave-ai-logo.png"
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            smooth: true
        }

        // Welcome heading
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            Text {
                text: root.registerMode ? "Create" : "Welcome"
                color: "#F8FAFF"
                font.pixelSize: 30
                font.bold: true
            }

            Text {
                text: root.registerMode ? "Account" : "Back"
                color: "#FF923A"
                font.pixelSize: 30
                font.bold: true
                font.italic: true
            }
        }

        Text {
            width: root.width * 0.82
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.registerMode
                  ? "Join HeatWave AI for climate prediction and intelligent heatwave alerts."
                  : "Login to access climate prediction,\nheatwave alerts and analytics"
            color: "#BCC9DC"
            font.pixelSize: 14
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

    }

    // Only the form area scrolls. Header and device-information footer stay fixed.
    Flickable {
        id: formScroll
        anchors {
            top: fixedHeader.bottom
            topMargin: 5
            left: parent.left
            right: parent.right
            bottom: deviceInfoFooter.top
            bottomMargin: 7
        }
        clip: true
        contentWidth: width
        contentHeight: authCard.height + 12
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: root.registerMode && contentHeight > height
        visible: true

                // Authentication card
                Rectangle {
                    id: authCard
                    width: root.width * 0.90
                    height: formContent.implicitHeight + 36
                    anchors.horizontalCenter: parent.horizontalCenter
                    radius: 28
                    color: "#D20A1930"
                    border.width: 1.5
                    border.color: "#68547FAE"

                    Column {
                        id: formContent
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 14

                        // Login / Register selector
                        Rectangle {
                            width: parent.width
                            height: 48
                            radius: 24
                            color: "#2515223A"
                            border.color: "#65536C87"

                            Row {
                                anchors.fill: parent
                                anchors.margins: 3
                                spacing: 4

                                Button {
                                    id: loginTabButton
                                    width: (parent.width - 4) / 2
                                    height: parent.height
                                    hoverEnabled: true
                                    focusPolicy: Qt.StrongFocus
                                    text: "♙  Login"

                                    background: Rectangle {
                                        radius: 22

                                        gradient: Gradient {
                                            GradientStop {
                                                position: 0
                                                color: root.registerMode
                                                       ? (loginTabButton.down ? "#30445D" : loginTabButton.hovered ? "#293F58" : "transparent")
                                                       : (loginTabButton.down ? "#E88B28" : loginTabButton.hovered ? "#FFB84D" : "#FF9A32")
                                            }
                                            GradientStop {
                                                position: 1
                                                color: root.registerMode
                                                       ? (loginTabButton.down ? "#263A52" : loginTabButton.hovered ? "#263B55" : "transparent")
                                                       : (loginTabButton.down ? "#E63D36" : loginTabButton.hovered ? "#FF7056" : "#FF493E")
                                            }
                                        }

                                        border.color: (loginTabButton.hovered || loginTabButton.visualFocus)
                                                      ? "#FFBD73" : "transparent"
                                        border.width: (loginTabButton.hovered || loginTabButton.visualFocus) ? 1.2 : 0

                                        Behavior on border.color {
                                            ColorAnimation { duration: 140 }
                                        }
                                    }

                                    contentItem: Text {
                                        text: loginTabButton.text
                                        color: "#FFFFFF"
                                        font.pixelSize: 15
                                        font.bold: true
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }

                                    onClicked: {
                                        root.registerMode = false
                                        root.statusMessage = ""
                                        root.statusIsError = true
                                        root.passwordVisible = false
                                    }
                                }

                                Button {
                                    id: registerTabButton
                                    width: (parent.width - 4) / 2
                                    height: parent.height
                                    hoverEnabled: true
                                    focusPolicy: Qt.StrongFocus
                                    text: "♙  Register"

                                    background: Rectangle {
                                        radius: 22

                                        gradient: Gradient {
                                            GradientStop {
                                                position: 0
                                                color: root.registerMode
                                                       ? (registerTabButton.down ? "#E88B28" : registerTabButton.hovered ? "#FFB84D" : "#FF9A32")
                                                       : (registerTabButton.down ? "#30445D" : registerTabButton.hovered ? "#293F58" : "transparent")
                                            }
                                            GradientStop {
                                                position: 1
                                                color: root.registerMode
                                                       ? (registerTabButton.down ? "#E63D36" : registerTabButton.hovered ? "#FF7056" : "#FF493E")
                                                       : (registerTabButton.down ? "#263A52" : registerTabButton.hovered ? "#263B55" : "transparent")
                                            }
                                        }

                                        border.color: (registerTabButton.hovered || registerTabButton.visualFocus)
                                                      ? "#FFBD73" : (root.registerMode ? "#FF8B3C" : "transparent")
                                        border.width: (registerTabButton.hovered || registerTabButton.visualFocus) ? 1.2 : 0

                                        Behavior on border.color {
                                            ColorAnimation { duration: 140 }
                                        }
                                    }

                                    contentItem: Text {
                                        text: registerTabButton.text
                                        color: "#FFFFFF"
                                        font.pixelSize: 15
                                        font.bold: true
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }

                                    onClicked: {
                                        root.registerMode = true
                                        root.statusMessage = ""
                                        root.statusIsError = true
                                        root.passwordVisible = false
                                        nameField.clear()
                                        emailField.clear()
                                        passwordField.clear()
                                        confirmPasswordField.clear()
                                    }
                                }
                            }
                        }

                        // Full name (registration only)
                        Rectangle {
                            width: parent.width
                            height: root.registerMode ? 55 : 0
                            visible: root.registerMode
                            radius: 27
                            color: "#401B2A42"
                            border.color: nameField.activeFocus ? "#FF9A42" : "#59627691"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 17
                                anchors.rightMargin: 14
                                spacing: 12

                                Text {
                                    text: "♙"
                                    color: "#FFFFFF"
                                    font.pixelSize: 21
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                TextField {
                                    id: nameField
                                    width: parent.width - 48
                                    height: parent.height
                                    placeholderText: "Enter your full name"
                                    color: "#FFFFFF"
                                    placeholderTextColor: "#AAB8CD"
                                    font.pixelSize: 14
                                    maximumLength: 40
                                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                                    verticalAlignment: TextInput.AlignVCenter
                                    background: Item {}
                                    selectByMouse: true
                                }
                            }
                        }

                        // Email field
                        Rectangle {
                            width: parent.width
                            height: 55
                            radius: 27
                            color: "#401B2A42"
                            border.color: "#59627691"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 17
                                anchors.rightMargin: 14
                                spacing: 12

                                Text {
                                    text: "✉"
                                    color: "#FFFFFF"
                                    font.pixelSize: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                TextField {
                                    id: emailField
                                    width: parent.width - 48
                                    height: parent.height
                                    placeholderText: "Enter your email"
                                    color: "#FFFFFF"
                                    placeholderTextColor: "#AAB8CD"
                                    font.pixelSize: 15
                                    verticalAlignment: TextInput.AlignVCenter
                                    background: Item {}
                                    selectByMouse: true
                                    inputMethodHints: Qt.ImhEmailCharactersOnly
                                            | Qt.ImhNoPredictiveText
                                            | Qt.ImhNoAutoUppercase
                                            | Qt.ImhSensitiveData
                                }
                            }
                        }

                        // Password field
                        Rectangle {
                            width: parent.width
                            height: 55
                            radius: 27
                            color: "#401B2A42"
                            border.color: "#59627691"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 17
                                anchors.rightMargin: 8
                                spacing: 10

                                Text {
                                    text: "▣"
                                    color: "#FFFFFF"
                                    font.pixelSize: 21
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                TextField {
                                    id: passwordField
                                    width: parent.width - 85
                                    height: parent.height
                                    placeholderText: "Enter your password"
                                    echoMode: root.passwordVisible ? TextInput.Normal : TextInput.Password
                                    color: "#FFFFFF"
                                    placeholderTextColor: "#AAB8CD"
                                    font.pixelSize: 15
                                    verticalAlignment: TextInput.AlignVCenter
                                    background: Item {}
                                    selectByMouse: true
                                    maximumLength: 128
                                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                                }

                                Button {
                                    id: passwordVisibilityButton
                                    width: 35
                                    height: parent.height
                                    hoverEnabled: true
                                    focusPolicy: Qt.StrongFocus
                                    text: root.passwordVisible ? "◉" : "◎"

                                    background: Rectangle {
                                        radius: 12
                                        color: passwordVisibilityButton.down ? "#1A3049"
                                               : passwordVisibilityButton.hovered ? "#263B55" : "transparent"
                                        border.color: (passwordVisibilityButton.hovered || passwordVisibilityButton.visualFocus)
                                                      ? "#FF9A42" : "transparent"
                                        border.width: (passwordVisibilityButton.hovered || passwordVisibilityButton.visualFocus) ? 1 : 0

                                        Behavior on color {
                                            ColorAnimation { duration: 140 }
                                        }
                                        Behavior on border.color {
                                            ColorAnimation { duration: 140 }
                                        }
                                    }

                                    contentItem: Text {
                                        text: passwordVisibilityButton.text
                                        color: "#DDE8F8"
                                        font.pixelSize: 19
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }

                                    onClicked: {
                                        root.passwordVisible = !root.passwordVisible
                                    }
                                }
                            }
                        }

                        // Confirm password (Register only)
                        Rectangle {
                            width: parent.width
                            height: root.registerMode ? 55 : 0
                            visible: root.registerMode
                            radius: 27
                            color: "#401B2A42"
                            border.color: "#59627691"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 17
                                spacing: 12

                                Text {
                                    text: "▣"
                                    color: "#FFFFFF"
                                    font.pixelSize: 21
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                TextField {
                                    id: confirmPasswordField
                                    width: parent.width - 50
                                    height: parent.height
                                    placeholderText: "Confirm your password"
                                    echoMode: TextInput.Password
                                    color: "#FFFFFF"
                                    placeholderTextColor: "#AAB8CD"
                                    background: Item {}
                                    verticalAlignment: TextInput.AlignVCenter
                                    maximumLength: 128
                                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                                }
                            }
                        }

                        // Remember this device session / explain offline password reset
                        Item {
                            width: parent.width
                            height: 29

                            Rectangle {
                                width: 20
                                height: 20
                                radius: 5
                                color: root.rememberMe ? "#FF8038" : "transparent"
                                border.color: "#FF9242"
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    anchors.centerIn: parent
                                    text: root.rememberMe ? "✓" : ""
                                    color: "white"
                                    font.bold: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.rememberMe = !root.rememberMe
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 30
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Remember this device"
                                color: "#D8E0ED"
                                font.pixelSize: 12
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Forgot password?"
                                color: "#FF9848"
                                font.pixelSize: 12
                                visible: !root.registerMode

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.statusIsError = true
                                        root.statusMessage = "Password recovery is unavailable in local-only mode because no verified email or authentication server is connected. If you are still signed in, use the account password-change option when it becomes available."
                                        root.forgotPasswordRequested(emailField.text.trim())
                                    }
                                }
                            }
                        }

                        // Form feedback
                        Text {
                            width: parent.width
                            text: root.statusMessage
                            visible: text.length > 0
                            color: root.statusIsError ? "#FF8C78" : "#65DFA8"
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }

                        // Main authentication button
                        Button {
                            id: mainAuthButton
                            width: parent.width
                            height: 58
                            hoverEnabled: true
                            focusPolicy: Qt.StrongFocus
                            enabled: !root.isSubmitting

                            text: root.isSubmitting
                                  ? "Please wait..."
                                  : (root.registerMode ? "Create Account   →" : "Login   →")

                            background: Rectangle {
                                radius: 30

                                gradient: Gradient {
                                    GradientStop {
                                        position: 0
                                        color: mainAuthButton.down ? "#E98A28"
                                               : mainAuthButton.hovered ? "#F6A340" : "#FFAC32"
                                    }
                                    GradientStop {
                                        position: 1
                                        color: mainAuthButton.down ? "#D93632"
                                               : mainAuthButton.hovered ? "#F45A49" : "#FF443B"
                                    }
                                }

                                border.color: (mainAuthButton.hovered || mainAuthButton.visualFocus)
                                              ? "#FFC47E" : "transparent"
                                border.width: (mainAuthButton.hovered || mainAuthButton.visualFocus) ? 1.5 : 0

                                Behavior on border.color {
                                    ColorAnimation { duration: 140 }
                                }
                            }

                            contentItem: Text {
                                text: mainAuthButton.text
                                color: "#FFFFFF"
                                font.pixelSize: 18
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                            onClicked: {
                                root.statusMessage = ""
                                root.statusIsError = true

                                if (typeof authStore === "undefined" || authStore === null) {
                                    root.statusMessage = "Local authentication is not connected. Check AuthStore registration in main.cpp."
                                    return
                                }

                                var email = emailField.text.trim().toLowerCase()
                                var password = passwordField.text

                                if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
                                    root.statusMessage = "Please enter a valid email address."
                                    emailField.forceActiveFocus()
                                    return
                                }

                                if (password.length === 0) {
                                    root.statusMessage = "Please enter your password."
                                    passwordField.forceActiveFocus()
                                    return
                                }

                                root.isSubmitting = true
                                var response = ({})

                                try {
                                    if (root.registerMode) {
                                        var displayName = nameField.text.trim().replace(/\s+/g, " ")

                                        if (displayName.length < 2 || displayName.length > 40) {
                                            root.isSubmitting = false
                                            root.statusMessage = "Enter your full name (2 to 40 characters)."
                                            nameField.forceActiveFocus()
                                            return
                                        }

                                        if (password.length < 8) {
                                            root.isSubmitting = false
                                            root.statusMessage = "Password must contain at least 8 characters."
                                            passwordField.forceActiveFocus()
                                            return
                                        }

                                        if (password.length > 128) {
                                            root.isSubmitting = false
                                            root.statusMessage = "Password must be 128 characters or fewer."
                                            passwordField.forceActiveFocus()
                                            return
                                        }

                                        if (password !== confirmPasswordField.text) {
                                            root.isSubmitting = false
                                            root.statusMessage = "Passwords do not match."
                                            confirmPasswordField.forceActiveFocus()
                                            return
                                        }

                                        response = authStore.registerAccount(
                                            displayName,
                                            email,
                                            password,
                                            root.rememberMe
                                        )
                                    } else {
                                        response = authStore.loginAccount(
                                            email,
                                            password,
                                            root.rememberMe
                                        )
                                    }
                                } catch (error) {
                                    root.isSubmitting = false
                                    root.statusMessage = "Authentication error: " + String(error)
                                    console.error("[HeatWave AI] Local authentication error: " + String(error))
                                    return
                                }

                                root.isSubmitting = false

                                if (response && response.success === true) {
                                    root.statusIsError = false
                                    root.statusMessage = response.message || "Authentication successful."
                                    root.authenticationSucceeded(
                                        response.displayName || "",
                                        response.email || email
                                    )
                                    // AuthGate observes authStore.authenticated and opens AppShell.
                                } else {
                                    root.statusIsError = true
                                    root.statusMessage = response && response.message
                                            ? response.message
                                            : "Could not verify this local account. Please try again."
                                }
                            }
                        }


                    }
                }

        }

    // Fixed bottom information: remains visible while the registration form scrolls.
    Rectangle {
        id: deviceInfoFooter
        width: root.width * 0.90
        height: 62
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        radius: 15
        color: "#32182B42"
        border.width: 1
        border.color: "#4D6684A0"

        Row {
            anchors.fill: parent
            anchors.margins: 11
            spacing: 9

            Text {
                text: "▣"
                color: "#62D8EF"
                font.pixelSize: 18
                anchors.verticalCenter: parent.verticalCenter
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                width: parent.width - 34

                Text {
                    text: "DEVICE-LOCAL ACCOUNT"
                    color: "#EAF3FC"
                    font.pixelSize: 8
                    font.bold: true
                    font.letterSpacing: 0.7
                }

                Text {
                    width: parent.width
                    text: "Your account stays on this device. No cloud database or social sign-in is used."
                    color: "#AFC0D5"
                    font.pixelSize: 8
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
