
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QCoreApplication>
#include <QObject>
#include <QDebug>
#include <QSslSocket>

#include "ApiClient.h"
#include "CsvExporter.h"
#include "HistoryStore.h"
#include "AuthStore.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);

    QCoreApplication::setOrganizationName(
        QStringLiteral("HeatWaveAI")
    );

    QCoreApplication::setApplicationName(
        QStringLiteral("HeatWave AI")
    );

    // SSL diagnostics
    qDebug() << "========== HEATWAVE AI SSL CHECK ==========";

    qDebug() << "SSL SUPPORTED:"
             << QSslSocket::supportsSsl();

    qDebug() << "SSL BUILD VERSION:"
             << QSslSocket::sslLibraryBuildVersionString();

    qDebug() << "SSL RUNTIME VERSION:"
             << QSslSocket::sslLibraryVersionString();

    qDebug() << "===========================================";

    // Application services
    CsvExporter csvExporter;
    ApiClient apiClient;
    HistoryStore historyStore;
    AuthStore authStore;

    QQmlApplicationEngine engine;

    // Register services with QML
    engine.rootContext()->setContextProperty(
        "csvExporter", &csvExporter
    );

    engine.rootContext()->setContextProperty(
        "apiClient", &apiClient
    );

    engine.rootContext()->setContextProperty(
        "historyStore", &historyStore
    );

    engine.rootContext()->setContextProperty(
        "authStore", &authStore
    );

    // Local storage diagnostics
    qDebug() << "[HeatWave AI] History file:"
             << historyStore.storageFilePath();

    qDebug() << "[HeatWave AI] Local account file:"
             << authStore.storageFilePath();

    // QML load failure handling
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() {
            qCritical() << "[HeatWave AI] QML object creation failed.";
            QCoreApplication::exit(-1);
        },
        Qt::QueuedConnection
    );

    // Load application
    qDebug() << "[HeatWave AI] Loading Main QML...";

    engine.loadFromModule("HeatWaveAI", "Main");

    if (engine.rootObjects().isEmpty()) {
        qCritical() << "[HeatWave AI] Main QML failed to load.";
        return -1;
    }

    qDebug() << "[HeatWave AI] Application started successfully.";

    return app.exec();
}
