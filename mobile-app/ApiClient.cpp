#include "ApiClient.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTextStream>
#include <QStringList>
#include <QUrl>

#include <cmath>

namespace {

QString debugLogPath()
{
    return QDir::temp().filePath(QStringLiteral("HeatWaveAI_api_debug.log"));
}

void writeLog(const QString &message)
{
    QFile file(debugLogPath());
    if (!file.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text))
        return;

    QTextStream stream(&file);
    stream << QDateTime::currentDateTime().toString(Qt::ISODateWithMs)
           << " | " << message << '\n';
    stream.flush();
}

} // namespace

ApiClient::ApiClient(QObject *parent)
    : QObject(parent)
{
    m_networkAccessManager.setProxy(QNetworkProxy::NoProxy);

    QFile file(debugLogPath());
    if (file.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        QTextStream stream(&file);
        stream << "========== HEATWAVE AI API SESSION ==========\n";
    }

    writeLog(QStringLiteral("ApiClient initialized."));
    writeLog(QStringLiteral("Backend URL: ") + m_baseUrl);
}

bool ApiClient::busy() const
{
    return m_busy;
}

QString ApiClient::baseUrl() const
{
    return m_baseUrl;
}

void ApiClient::setBaseUrl(const QString &url)
{
    QString cleaned = url.trimmed();
    while (cleaned.endsWith('/'))
        cleaned.chop(1);

    if (cleaned.isEmpty() || cleaned == m_baseUrl)
        return;

    m_baseUrl = cleaned;
    emit baseUrlChanged();
    writeLog(QStringLiteral("Backend URL updated: ") + m_baseUrl);
}

void ApiClient::setBusy(bool value)
{
    if (m_busy == value)
        return;

    m_busy = value;
    emit busyChanged();
}

void ApiClient::logFromQml(const QString &message)
{
    writeLog(QStringLiteral("[QML EVENT] ") + message);
}

bool ApiClient::validatePayload(const QVariantMap &payload, QString &errorMessage) const
{
    static const QStringList requiredFeatures = {
        QStringLiteral("YEAR"),
        QStringLiteral("DOY"),
        QStringLiteral("T2M_MAX"),
        QStringLiteral("T2M_MIN"),
        QStringLiteral("T2M_RANGE"),
        QStringLiteral("RH2M"),
        QStringLiteral("PRECTOTCORR"),
        QStringLiteral("WS2M"),
        QStringLiteral("T2M_lag1"),
        QStringLiteral("T2M_lag2"),
        QStringLiteral("T2M_lag3"),
        QStringLiteral("T2M_lag4"),
        QStringLiteral("T2M_lag5"),
        QStringLiteral("T2M_lag6"),
        QStringLiteral("T2M_lag7")
    };

    if (payload.size() != requiredFeatures.size()) {
        errorMessage = QStringLiteral("Expected 15 features, received %1.").arg(payload.size());
        return false;
    }

    for (const QString &feature : requiredFeatures) {
        if (!payload.contains(feature)) {
            errorMessage = QStringLiteral("Missing required feature: ") + feature;
            return false;
        }

        bool converted = false;
        const double value = payload.value(feature).toDouble(&converted);
        if (!converted || !std::isfinite(value)) {
            errorMessage = QStringLiteral("Feature must be a finite number: ") + feature;
            return false;
        }
    }

    return true;
}

bool ApiClient::postForecastJson(const QString &payloadJson)
{
    writeLog(QStringLiteral("postForecastJson() ENTERED FROM QML."));

    if (payloadJson.trimmed().isEmpty()) {
        const QString message = QStringLiteral("Forecast JSON payload is empty.");
        writeLog(message);
        emit requestFailed(message);
        return false;
    }

    QJsonParseError parseError;
    const QJsonDocument document = QJsonDocument::fromJson(payloadJson.toUtf8(), &parseError);

    if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
        const QString message = QStringLiteral("Invalid JSON from QML: ") + parseError.errorString();
        writeLog(message);
        emit requestFailed(message);
        return false;
    }

    const QVariantMap payload = document.object().toVariantMap();
    writeLog(QStringLiteral("QML JSON parsed. Feature count: %1").arg(payload.size()));

    return postForecast(payload);
}

bool ApiClient::postForecast(const QVariantMap &payload)
{
    writeLog(QStringLiteral("postForecast() ENTERED."));

    if (m_busy || (m_activeReply && m_activeReply->isRunning())) {
        const QString message = QStringLiteral("A forecast request is already in progress.");
        writeLog(message);
        emit requestFailed(message);
        return false;
    }

    QString validationError;
    if (!validatePayload(payload, validationError)) {
        writeLog(QStringLiteral("Payload validation failed: ") + validationError);
        emit requestFailed(validationError);
        return false;
    }

    const QUrl url(m_baseUrl + QStringLiteral("/forecast/next-day"));

const QString scheme = url.scheme().toLower();

if (!url.isValid()
    || (scheme != QStringLiteral("https") && scheme != QStringLiteral("http"))
    || url.host().isEmpty()) {

    const QString message = QStringLiteral("Invalid backend URL: ") + url.toString();
    writeLog(message);
    emit requestFailed(message);
    return false;
}

    const QJsonObject jsonObject = QJsonObject::fromVariantMap(payload);
    const QByteArray requestBody = QJsonDocument(jsonObject).toJson(QJsonDocument::Compact);

    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    request.setRawHeader("Accept", "application/json");
    request.setTransferTimeout(120000);

    writeLog(QStringLiteral("POST URL: ") + url.toString());
    writeLog(QStringLiteral("Payload feature count: %1").arg(payload.size()));
    writeLog(QStringLiteral("Payload: ") + QString::fromUtf8(requestBody));

    QNetworkReply *reply = m_networkAccessManager.post(request, requestBody);
    if (!reply) {
        const QString message = QStringLiteral("Qt could not create the network request.");
        writeLog(message);
        emit requestFailed(message);
        return false;
    }

    m_activeReply = reply;
    setBusy(true);
    writeLog(QStringLiteral("POST request created successfully."));
    emit requestStarted();

    connect(reply, &QNetworkReply::errorOccurred, this,
            [reply](QNetworkReply::NetworkError error) {
        Q_UNUSED(error);
        writeLog(QStringLiteral("Network error: ") + reply->errorString());
    });

    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        const QByteArray responseBody = reply->readAll();
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QNetworkReply::NetworkError networkError = reply->error();
        const QString networkErrorText = reply->errorString();

        writeLog(QStringLiteral("HTTP STATUS: %1").arg(httpStatus));
        writeLog(QStringLiteral("NETWORK ERROR CODE: %1").arg(static_cast<int>(networkError)));
        writeLog(QStringLiteral("ERROR MESSAGE: ") + networkErrorText);
        writeLog(QStringLiteral("RESPONSE: ") + QString::fromUtf8(responseBody));

        if (m_activeReply == reply)
            m_activeReply = nullptr;
        setBusy(false);

        if (networkError != QNetworkReply::NoError) {
            QString detail = networkErrorText;
            if (!responseBody.isEmpty())
                detail += QStringLiteral(" | Server response: ") + QString::fromUtf8(responseBody.left(1000));

            writeLog(QStringLiteral("RESULT: NETWORK FAILURE."));
            emit requestFailed(QStringLiteral("Backend request failed (HTTP %1): %2")
                                   .arg(httpStatus > 0 ? QString::number(httpStatus)
                                                       : QStringLiteral("no response"),
                                        detail));
            reply->deleteLater();
            return;
        }

        if (httpStatus < 200 || httpStatus >= 300) {
            writeLog(QStringLiteral("RESULT: HTTP FAILURE."));
            emit requestFailed(QStringLiteral("Backend returned HTTP %1: %2")
                                   .arg(httpStatus)
                                   .arg(QString::fromUtf8(responseBody.left(1000))));
            reply->deleteLater();
            return;
        }

        QJsonParseError parseError;
        const QJsonDocument responseDocument = QJsonDocument::fromJson(responseBody, &parseError);
        if (parseError.error != QJsonParseError::NoError || !responseDocument.isObject()) {
            const QString message = QStringLiteral("Backend returned invalid JSON: ")
                                    + parseError.errorString();
            writeLog(QStringLiteral("RESULT: INVALID JSON RESPONSE."));
            emit requestFailed(message);
            reply->deleteLater();
            return;
        }

        const QVariantMap response = responseDocument.object().toVariantMap();
        if (response.value(QStringLiteral("status")).toString() != QStringLiteral("success")) {
            const QString message = QStringLiteral("Backend response status was not success.");
            writeLog(QStringLiteral("RESULT: BACKEND STATUS NOT SUCCESS."));
            emit requestFailed(message);
            reply->deleteLater();
            return;
        }

        writeLog(QStringLiteral("RESULT: FORECAST SUCCESSFUL."));
        emit forecastReceived(response);
        reply->deleteLater();
    });

    return true;
}
