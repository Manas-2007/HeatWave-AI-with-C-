
import QtQuick

Item {
    id: root

    signal finished()

    property real progress: 0

    readonly property color cyan: "#62DDF5"
    readonly property color orange: "#FF963D"
    readonly property color white: "#F4F8FF"

    property string loadingStatus: {
        if (progress < 25) return "Initializing Climate Engine..."
        if (progress < 50) return "Loading AI Prediction Models..."
        if (progress < 75) return "Analyzing Climate Parameters..."
        if (progress < 100) return "Preparing Your Dashboard..."
        return "HeatWave AI is Ready!"
    }

    // =========================================
    // BACKGROUND
    // =========================================

    Rectangle {
        anchors.fill: parent
        color: "#050D1E"
    }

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
            GradientStop { position: 0.0; color: "#70030A1B" }
            GradientStop { position: 0.48; color: "#30030A1B" }
            GradientStop { position: 1.0; color: "#C0051022" }
        }
    }

    // =========================================
    // ATMOSPHERIC PARTICLES
    // =========================================

    Repeater {
        model: 15

        delegate: Rectangle {
            id: particle

            required property int index

            property real travel: 0

            width: 2 + (index % 3)
            height: width
            radius: width / 2

            x: (index * 73 + 31) % Math.max(1, root.width)
            y: root.height * 0.12 + travel * root.height * 0.65

            color: index % 3 === 0 ? root.orange : root.cyan
            opacity: 0.12 + (index % 4) * 0.07

            NumberAnimation on travel {
                from: 0
                to: 1
                duration: 4500 + (particle.index % 5) * 900
                loops: Animation.Infinite
                easing.type: Easing.Linear
            }
        }
    }

    // =========================================
    // CINEMATIC HEAVY RAIN
    // =========================================

    Repeater {
        model: 78

        delegate: Item {
            required property int index
            property real fall: 0

            width: 2
            height: 24 + (index % 7) * 9

            x: (index * 47 + 13) % Math.max(1, root.width)
            y: fall * (root.height + height + 40) - height

            Rectangle {
                anchors.fill: parent
                radius: 2
                rotation: 10
                transformOrigin: Item.Top
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.35; color: index % 5 === 0 ? "#FFFFA45A" : "#B8A9DFFF" }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                opacity: 0.28 + (index % 5) * 0.09
            }

            NumberAnimation on fall {
                from: 0
                to: 1
                duration: 620 + (index % 9) * 115
                loops: Animation.Infinite
                easing.type: Easing.Linear
            }
        }
    }

    // Fiery embers rising through the rain.
    Repeater {
        model: 24

        delegate: Rectangle {
            required property int index
            property real rise: 0

            width: 2 + (index % 3)
            height: width
            radius: width / 2
            x: (index * 61 + 19) % Math.max(1, root.width)
            y: root.height * (0.98 - rise * 0.78)
            color: index % 3 === 0 ? "#FFD45A" : "#FF713D"
            opacity: (1 - rise) * 0.8

            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 3.5
                height: width
                radius: width / 2
                color: parent.color
                opacity: 0.16
                z: -1
            }

            NumberAnimation on rise {
                from: 0
                to: 1
                duration: 2100 + (index % 8) * 260
                loops: Animation.Infinite
                easing.type: Easing.OutCubic
            }
        }
    }

    // Occasional distant lightning illuminates the storm.
    Rectangle {
        id: lightningFlash
        anchors.fill: parent
        color: "#A9D9FF"
        opacity: 0

        SequentialAnimation on opacity {
            loops: Animation.Infinite
            PauseAnimation { duration: 2400 }
            NumberAnimation { to: 0.16; duration: 65 }
            NumberAnimation { to: 0.025; duration: 90 }
            NumberAnimation { to: 0.22; duration: 45 }
            NumberAnimation { to: 0.0; duration: 260 }
            PauseAnimation { duration: 3100 }
        }
    }

    // =========================================
    // BRANDING AREA
    // =========================================

    Item {
        id: brandArea

        width: parent.width
        height: parent.height * 0.58

        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.105

        // Soft ambient glow
        Rectangle {
            anchors.centerIn: parent

            width: Math.min(root.width * 0.83, 340)
            height: width

            radius: width / 2

            color: "#193D91C0"
            opacity: 0.28

            scale: 0.92

            SequentialAnimation on scale {
                loops: Animation.Infinite

                NumberAnimation {
                    to: 1.04
                    duration: 2200
                    easing.type: Easing.InOutSine
                }

                NumberAnimation {
                    to: 0.92
                    duration: 2200
                    easing.type: Easing.InOutSine
                }
            }

            SequentialAnimation on opacity {
                loops: Animation.Infinite

                NumberAnimation {
                    to: 0.42
                    duration: 2200
                }

                NumberAnimation {
                    to: 0.18
                    duration: 2200
                }
            }
        }

        // Outer pulse ring
        Rectangle {
            anchors.centerIn: parent

            width: Math.min(root.width * 0.90, 350)
            height: width

            radius: width / 2

            color: "transparent"
            border.color: "#4266DDF5"
            border.width: 1

            opacity: 0

            SequentialAnimation on opacity {
                loops: Animation.Infinite

                NumberAnimation {
                    from: 0.0
                    to: 0.30
                    duration: 1600
                }

                NumberAnimation {
                    to: 0.0
                    duration: 1600
                }
            }

            SequentialAnimation on scale {
                loops: Animation.Infinite

                NumberAnimation {
                    from: 0.90
                    to: 1.08
                    duration: 3200
                }

                NumberAnimation {
                    from: 1.08
                    to: 0.90
                    duration: 0
                }
            }
        }

        // Existing futuristic HUD ring
        Image {
            id: hudRing

            anchors.centerIn: parent

            width: Math.min(
                       root.width * 0.94,
                       root.height * 0.47
                   )

            height: width

            source: "../../assets/images/hud-ring.png"

            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            smooth: true

            opacity: 0.85

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 45000
                loops: Animation.Infinite
            }
        }

        // Central AI logo
        Image {
            id: logo

            anchors.centerIn: parent

            width: root.width * 0.86
            height: width / 1.777

            source: "../../assets/images/heatwave-ai-logo.png"

            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            smooth: true

            opacity: 0

            NumberAnimation on opacity {
                from: 0
                to: 1
                duration: 1000
                easing.type: Easing.OutCubic
            }

            scale: 0.94

            NumberAnimation on scale {
                from: 0.94
                to: 1.0
                duration: 1100
                easing.type: Easing.OutBack
            }
        }

        // Small AI status indicator
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: logo.bottom
            anchors.topMargin: -8

            width: 108
            height: 25
            radius: 13

            color: "#A20A1B30"
            border.color: "#5262DDF5"
            border.width: 1

            Row {
                anchors.centerIn: parent
                spacing: 6

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    color: "#61E6B2"

                    anchors.verticalCenter: parent.verticalCenter

                    SequentialAnimation on opacity {
                        loops: Animation.Infinite

                        NumberAnimation { to: 0.35; duration: 650 }
                        NumberAnimation { to: 1.0; duration: 650 }
                    }
                }

                Text {
                    text: "AI SYSTEM"
                    color: "#D9F5FF"
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 1.4

                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // =========================================
    // LOADING AREA
    // =========================================

    Column {
        id: loadingArea

        width: parent.width * 0.82

        spacing: 15

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: parent.height * 0.095

        // Dynamic loading message
        Text {
            width: parent.width

            text: root.loadingStatus

            color: root.white
            font.pixelSize: Math.max(14, root.width * 0.039)
            font.weight: Font.DemiBold

            horizontalAlignment: Text.AlignHCenter

            Behavior on opacity {
                NumberAnimation { duration: 180 }
            }
        }

        // Supporting caption
        Text {
            width: parent.width

            text: "Intelligent climate insights powered by AI"

            color: "#A8BBD2"
            font.pixelSize: 11

            horizontalAlignment: Text.AlignHCenter
        }

        // Progress bar
        Row {
            width: parent.width
            spacing: 12

            Rectangle {
                id: progressTrack

                width: parent.width - 52
                height: 8

                radius: 5
                color: "#26364F"
                border.color: "#6687A9C8"
                border.width: 1

                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    id: progressFill
                    width: progressTrack.width * root.progress / 100
                    height: parent.height

                    radius: parent.radius

                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: "#FF4058"
                        }

                        GradientStop {
                            position: 0.55
                            color: "#FF7545"
                        }

                        GradientStop {
                            position: 1.0
                            color: "#FFC05C"
                        }
                    }

                    // Soft orange glow below the active fill.
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: 8
                        color: "#FFFF8748"
                        opacity: 0.28
                        z: -1
                    }

                    // Bright moving highlight travelling across the colored fill.
                    Rectangle {
                        id: progressShimmer
                        width: 34
                        height: parent.height + 8
                        y: -4
                        radius: 6
                        opacity: root.progress > 2 ? 0.72 : 0
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.5; color: "#FFFFF4D6" }
                            GradientStop { position: 1.0; color: "transparent" }
                        }

                        NumberAnimation on x {
                            from: -36
                            to: Math.max(0, progressFill.width)
                            duration: 1250
                            loops: Animation.Infinite
                            easing.type: Easing.Linear
                        }
                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        width: 14
                        height: parent.height + 6
                        radius: 5

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        color: "#FFFFC0"
                        opacity: root.progress > 1 ? 0.65 : 0
                    }

                    clip: true
                }

                clip: true
            }

            Text {
                width: 40

                text: Math.round(root.progress) + "%"

                color: root.white
                font.pixelSize: 14
                font.bold: true

                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Footer branding
        Text {
            width: parent.width

            text: "HEATWAVE AI  •  CLIMATE INTELLIGENCE"

            color: "#718AA8"
            font.pixelSize: 8
            font.bold: true
            font.letterSpacing: 1.5

            horizontalAlignment: Text.AlignHCenter
        }
    }

    // =========================================
    // PROGRESS ANIMATION
    // =========================================

    SequentialAnimation {
        id: progressAnimation
        running: true

        // Stage 1: start the loading line.
        NumberAnimation {
            target: root
            property: "progress"
            from: 0
            to: 10
            duration: 500
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 600 }

        // Stage 2: load AI models.
        NumberAnimation {
            target: root
            property: "progress"
            to: 25
            duration: 650
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 600 }

        // Stage 3: analyze climate parameters.
        NumberAnimation {
            target: root
            property: "progress"
            to: 50
            duration: 750
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 600 }

        // Stage 4: prepare the dashboard.
        NumberAnimation {
            target: root
            property: "progress"
            to: 75
            duration: 800
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 600 }

        NumberAnimation {
            target: root
            property: "progress"
            to: 95
            duration: 700
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 600 }

        // Final stage: complete the line.
        NumberAnimation {
            target: root
            property: "progress"
            to: 100
            duration: 1000
            easing.type: Easing.OutCubic
        }
    }

    // =========================================
    // SPLASH COMPLETION
    // =========================================

    Timer {
        interval: 8500
        running: true
        repeat: false

        onTriggered: root.finished()
    }
}
