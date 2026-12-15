import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: appWindow

    visible: true

    width: 430
    height: 860

    minimumWidth: 360
    minimumHeight: 640

    title: "HeatWave AI"
    color: "#050D1E"

    property bool splashFinished: false

    // ---------------------------------------------
    // 1. SPLASH SCREEN
    // ---------------------------------------------
    SplashScreen {
        anchors.fill: parent
        visible: !appWindow.splashFinished

        onFinished: {
            appWindow.splashFinished = true
        }
    }

    // ---------------------------------------------
    // 2. AUTHENTICATION GATE
    // ---------------------------------------------
    // Automatically decides whether to show:
    // AuthScreen OR AppShell.
    //
    // It also restores a remembered session.
    // ---------------------------------------------
    AuthGate {
        anchors.fill: parent
        visible: appWindow.splashFinished
    }
}