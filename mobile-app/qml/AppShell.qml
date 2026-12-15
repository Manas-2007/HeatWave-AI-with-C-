
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic

Item {
    id: root

    property int currentTab: 0

    signal logoutRequested()

    // =========================================
    // CENTRALIZED DESIGN TOKENS
    // =========================================

    QtObject {
        id: theme

        // Colors
        readonly property color backgroundTop: "#08182D"
        readonly property color backgroundMiddle: "#061326"
        readonly property color backgroundBottom: "#030B18"

        readonly property color navBackground: "#071629"
        readonly property color separator: "#263B55"

        readonly property color accent: "#FFB94E"
        readonly property color inactive: "#91A4B9"

        // Navigation dimensions
        readonly property int navHeight: 56
        readonly property int iconSize: 26
        readonly property int iconViewBox: 28

        // Typography
        readonly property int labelSize: 11

        // Spacing
        readonly property int iconOffsetY: -8
        readonly property int labelBottom: 7

        // Indicator
        readonly property int indicatorWidth: 32
        readonly property int indicatorHeight: 2
        readonly property int indicatorBottom: 1

        // Animation
        readonly property int animationDuration: 180
    }

    // =========================================
    // BACKGROUND
    // =========================================

    Rectangle {
        anchors.fill: parent

        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: theme.backgroundTop
            }

            GradientStop {
                position: 0.55
                color: theme.backgroundMiddle
            }

            GradientStop {
                position: 1.0
                color: theme.backgroundBottom
            }
        }
    }

    // =========================================
    // MAIN SCREEN LOADER
    // =========================================

    Loader {
        id: screenLoader

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: bottomNavigation.top
            bottomMargin: 4
        }

        opacity: 1

        sourceComponent: {
            switch (root.currentTab) {
            case 0:
                return homeScreenComponent
            case 1:
                return predictScreenComponent
            case 2:
                return historyScreenComponent
            default:
                return profileScreenComponent
            }
        }

        onLoaded: {
            opacity = 0
            screenRevealTimer.restart()
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }
    }

    Timer {
        id: screenRevealTimer

        interval: 45
        repeat: false

        onTriggered: screenLoader.opacity = 1
    }

    Connections {
        target: root

        function onCurrentTabChanged() {
            screenLoader.opacity = 0
            screenRevealTimer.restart()
        }
    }

    // =========================================
    // SCREEN COMPONENTS
    // =========================================

    Component {
        id: homeScreenComponent

        HomeScreen {
            anchors.fill: parent

            onNavigateToPredict: root.currentTab = 1
            onNavigateToHistory: root.currentTab = 2
            onNavigateToProfile: root.currentTab = 3
        }
    }

    Component {
        id: predictScreenComponent

        PredictScreen {
            anchors.fill: parent

            onBackToHomeRequested: root.currentTab = 0
            onHistoryRequested: root.currentTab = 2
        }
    }

    Component {
        id: historyScreenComponent

        HistoryScreen {
            anchors.fill: parent

            onNavigateToPredict: root.currentTab = 1
        }
    }

    Component {
        id: profileScreenComponent

        ProfileScreen {
            anchors.fill: parent

            onNavigateToHistory: root.currentTab = 2
            onNavigateToPredict: root.currentTab = 1
            onLogoutRequested: root.logoutRequested()
        }
    }

    // =========================================
    // BOTTOM NAVIGATION
    // =========================================

    Rectangle {
        id: bottomNavigation

        width: parent.width
        height: theme.navHeight

        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }

        z: 20

        color: theme.navBackground

        // Top separator
        Rectangle {
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }

            height: 1
            color: theme.separator
        }

        Row {
            id: navRow

            anchors.fill: parent
            spacing: 0

            Repeater {
                model: [
                    { label: "Home" },
                    { label: "Predict" },
                    { label: "History" },
                    { label: "Profile" }
                ]

                delegate: Item {
                    id: navItem

                    required property var modelData
                    required property int index

                    width: navRow.width / 4
                    height: navRow.height

                    property bool selected:
                        root.currentTab === index

                    property bool pressed: false

                    // =================================
                    // VECTOR ICON
                    // =================================

                    Canvas {
                        id: iconCanvas

                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            verticalCenter: parent.verticalCenter
                            verticalCenterOffset: theme.iconOffsetY
                        }

                        width: theme.iconSize
                        height: theme.iconSize

                        onPaint: {
                            var ctx = getContext("2d")

                            ctx.clearRect(0, 0, width, height)

                            // Scale the original 28x28 drawing
                            // to the actual Canvas dimensions.
                            ctx.save()

                            ctx.scale(
                                width / theme.iconViewBox,
                                height / theme.iconViewBox
                            )

                            ctx.strokeStyle = navItem.selected
                                ? theme.accent
                                : theme.inactive

                            ctx.fillStyle = ctx.strokeStyle

                            ctx.lineWidth = 1.8
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"

                            // HOME
                            if (navItem.index === 0) {
                                ctx.beginPath()

                                ctx.moveTo(4, 12)
                                ctx.lineTo(14, 3)
                                ctx.lineTo(24, 12)

                                ctx.moveTo(7, 10)
                                ctx.lineTo(7, 25)
                                ctx.lineTo(21, 25)
                                ctx.lineTo(21, 10)

                                ctx.stroke()
                            }

                            // PREDICT
                            else if (navItem.index === 1) {
                                ctx.beginPath()

                                ctx.moveTo(3, 23)
                                ctx.lineTo(9, 16)
                                ctx.lineTo(14, 19)
                                ctx.lineTo(24, 6)

                                ctx.moveTo(19, 6)
                                ctx.lineTo(24, 6)
                                ctx.lineTo(24, 11)

                                ctx.stroke()

                                ctx.beginPath()
                                ctx.arc(3, 23, 1.1, 0, Math.PI * 2)
                                ctx.fill()
                            }

                            // HISTORY
                            else if (navItem.index === 2) {
                                ctx.beginPath()

                                ctx.arc(14, 14, 10, 0, Math.PI * 2)

                                ctx.moveTo(14, 7)
                                ctx.lineTo(14, 14)
                                ctx.lineTo(19, 17)

                                ctx.stroke()
                            }

                            // PROFILE
                            else if (navItem.index === 3) {
                                ctx.beginPath()

                                ctx.arc(14, 9, 4, 0, Math.PI * 2)

                                ctx.moveTo(4, 25)

                                ctx.bezierCurveTo(
                                    4, 17,
                                    24, 17,
                                    24, 25
                                )

                                ctx.stroke()
                            }

                            ctx.restore()
                        }

                        Connections {
                            target: navItem

                            function onSelectedChanged() {
                                iconCanvas.requestPaint()
                            }
                        }

                        Component.onCompleted: requestPaint()
                    }

                    // =================================
                    // NAVIGATION LABEL
                    // =================================

                    Text {
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            bottom: parent.bottom
                            bottomMargin: theme.labelBottom
                        }

                        text: navItem.modelData.label

                        font.pixelSize: theme.labelSize
                        font.bold: navItem.selected
                        font.family: "Roboto"

                        color: navItem.selected
                            ? theme.accent
                            : theme.inactive

                        Behavior on color {
                            ColorAnimation {
                                duration: theme.animationDuration
                            }
                        }
                    }

                    // =================================
                    // ACTIVE INDICATOR
                    // =================================

                    Rectangle {
                        width: theme.indicatorWidth
                        height: theme.indicatorHeight

                        radius: height / 2

                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            bottom: parent.bottom
                            bottomMargin: theme.indicatorBottom
                        }

                        color: theme.accent

                        opacity: navItem.selected ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: theme.animationDuration
                            }
                        }
                    }

                    // =================================
                    // CLICK HANDLING
                    // =================================

                    MouseArea {
                        anchors.fill: parent

                        onPressed: navItem.pressed = true
                        onReleased: navItem.pressed = false
                        onCanceled: navItem.pressed = false

                        onClicked: {
                            if (root.currentTab !== navItem.index)
                                root.currentTab = navItem.index
                        }
                    }

                    scale: pressed ? 0.98 : 1.0

                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                        }
                    }
                }
            }
        }
    }
}
