#ifndef APICLIENT_H
#define APICLIENT_H

#include <QObject>
#include <QNetworkAccessManager>
#include <QPointer>
#include <QString>
#include <QVariantMap>

class QNetworkReply;

class ApiClient final : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString baseUrl READ baseUrl WRITE setBaseUrl NOTIFY baseUrlChanged)

public:
    explicit ApiClient(QObject *parent = nullptr);

    bool busy() const;

    QString baseUrl() const;
    void setBaseUrl(const QString &url);

    // Called from QML to write a trace message to the diagnostic log.
    Q_INVOKABLE void logFromQml(const QString &message);

    // JSON-string entry point used by PredictScreen.qml.
    Q_INVOKABLE bool postForecastJson(const QString &payloadJson);

    // Native map entry point used internally after JSON parsing.
    Q_INVOKABLE bool postForecast(const QVariantMap &payload);

signals:
    void busyChanged();
    void baseUrlChanged();
    void requestStarted();
    void forecastReceived(const QVariantMap &response);
    void requestFailed(const QString &message);

private:
    void setBusy(bool value);
    bool validatePayload(const QVariantMap &payload, QString &errorMessage) const;

    QNetworkAccessManager m_networkAccessManager;
    QPointer<QNetworkReply> m_activeReply;
    QString m_baseUrl = QStringLiteral(
    "https://heatwave-ai-with-c.onrender.com"
);
    bool m_busy = false;
};

#endif // APICLIENT_H
