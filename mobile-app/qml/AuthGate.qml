import QtQuick

// Place AuthGate in Main.qml where the application currently loads AppShell.
// It automatically restores a remembered local session on application startup.
Item {
    id: root

    function syncHistoryScope() {
        if (typeof historyStore !== "undefined" && historyStore !== null) {
            var activeEmail = authStore.authenticated ? authStore.currentEmail : ""
            historyStore.setCurrentAccount(activeEmail)
        }
    }

    Component.onCompleted: {
        // AuthStore restores a remembered session before Main.qml loads.
        // Select the matching history file before AppShell is instantiated.
        syncHistoryScope()
    }

    Loader {
        id: pageLoader
        anchors.fill: parent
        sourceComponent: (authStore.authenticated
                          && historyStore.accountEmail === authStore.currentEmail)
                         ? appComponent : authComponent
        opacity: 1

        onLoaded: {
            opacity = 0
            revealTimer.restart()
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 230
                easing.type: Easing.OutCubic
            }
        }
    }

    Timer {
        id: revealTimer
        interval: 35
        repeat: false
        onTriggered: pageLoader.opacity = 1
    }

    Component {
        id: authComponent

        AuthScreen {
            anchors.fill: parent
        }
    }

    Component {
        id: appComponent

        AppShell {
            anchors.fill: parent

            onLogoutRequested: {
                // This clears only the remembered session.
                // The locally registered account and prediction history stay saved.
                authStore.logout()
            }
        }
    }

    Connections {
        target: authStore

        function onAuthenticationChanged() {
            // Switch account scope before revealing the authenticated screens.
            root.syncHistoryScope()
            pageLoader.opacity = 0
            revealTimer.restart()
        }
    }
}
