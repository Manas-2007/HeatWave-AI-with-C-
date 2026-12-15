#include "HistoryStore.h"

#include <QDate>
#include <QDateTime>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>
#include <QDebug>

HistoryStore::HistoryStore(QObject *parent)
    : QObject(parent)
{
    // No account is selected until AuthGate supplies the authenticated email.
    // This prevents the old shared history file from appearing for new users.
    qInfo() << "[HistoryStore] Waiting for an authenticated account scope.";
}

QVariantList HistoryStore::records() const
{
    return m_records;
}

QString HistoryStore::storageFilePath() const
{
    return m_storageFilePath;
}

QString HistoryStore::accountEmail() const
{
    return m_accountEmail;
}

bool HistoryStore::setCurrentAccount(const QString &email)
{
    const QString normalizedEmail = email.trimmed().toLower();

    if (normalizedEmail.isEmpty()) {
        const bool hadScope = !m_accountEmail.isEmpty() || !m_storageFilePath.isEmpty();
        m_accountEmail.clear();
        m_accountKey.clear();
        m_storageFilePath.clear();
        m_records.clear();

        if (hadScope) {
            emit accountChanged();
            emit storageFilePathChanged();
            emit recordsChanged();
        }
        return true;
    }

    const QByteArray accountHash = QCryptographicHash::hash(
        normalizedEmail.toUtf8(), QCryptographicHash::Sha256
    ).toHex();
    const QString accountKey = QString::fromLatin1(accountHash);

    if (accountKey == m_accountKey)
        return true;

    const QString appDataDirectory =
        QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (appDataDirectory.isEmpty()) {
        emit historyError(QStringLiteral("History storage location is unavailable."));
        return false;
    }

    const QString historyDirectory = QDir(appDataDirectory).filePath(
        QStringLiteral("prediction_history")
    );
    if (!QDir().mkpath(historyDirectory)) {
        emit historyError(QStringLiteral("Could not create account history storage."));
        return false;
    }

    const QString newPath = QDir(historyDirectory).filePath(
        QStringLiteral("account_") + accountKey + QStringLiteral(".json")
    );

    // Clear the previous account's in-memory records BEFORE notifying QML
    // that the account scope changed. This prevents even a brief cross-account
    // flash while AppShell/Home/History are being recreated.
    m_accountEmail = normalizedEmail;
    m_accountKey = accountKey;
    m_storageFilePath = newPath;
    m_records.clear();

    const bool loaded = loadFromDisk();
    emit accountChanged();
    emit storageFilePathChanged();
    emit recordsChanged();

    qInfo() << "[HistoryStore] Active account history:" << normalizedEmail
            << "Records:" << m_records.size()
            << "File:" << m_storageFilePath;
    return loaded;
}

bool HistoryStore::loadFromDisk()
{
    m_records.clear();

    if (m_storageFilePath.isEmpty() || !QFile::exists(m_storageFilePath))
        return true;

    QFile file(m_storageFilePath);
    if (!file.open(QIODevice::ReadOnly)) {
        const QString message =
            QStringLiteral("Could not read prediction history: ") + file.errorString();
        qWarning() << "[HistoryStore]" << message;
        emit historyError(message);
        return false;
    }

    QJsonParseError parseError;
    const QJsonDocument document =
        QJsonDocument::fromJson(file.readAll(), &parseError);

    if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
        const QString message =
            QStringLiteral("Prediction history file is invalid JSON: ")
            + parseError.errorString();
        qWarning() << "[HistoryStore]" << message;
        emit historyError(message);
        return false;
    }

    m_records = document.array().toVariantList();
    return true;
}

bool HistoryStore::saveToDisk() const
{
    if (m_storageFilePath.isEmpty())
        return false;

    QJsonArray array;
    for (const QVariant &recordValue : m_records) {
        array.append(QJsonObject::fromVariantMap(recordValue.toMap()));
    }

    const QByteArray jsonData =
        QJsonDocument(array).toJson(QJsonDocument::Indented);

    QSaveFile file(m_storageFilePath);
    if (!file.open(QIODevice::WriteOnly)) {
        qWarning() << "[HistoryStore] Cannot open history file:" << file.errorString();
        return false;
    }

    if (file.write(jsonData) != jsonData.size()) {
        qWarning() << "[HistoryStore] Incomplete history write:" << file.errorString();
        file.cancelWriting();
        return false;
    }

    if (!file.commit()) {
        qWarning() << "[HistoryStore] Could not commit history file:" << file.errorString();
        return false;
    }

    return true;
}

bool HistoryStore::addSuccessfulForecastJson(
    const QString &responseJson,
    const QString &location
)
{
    if (m_accountEmail.isEmpty() || m_storageFilePath.isEmpty()) {
        emit historyError(QStringLiteral("Cannot save a prediction without an authenticated account."));
        return false;
    }

    if (responseJson.trimmed().isEmpty()) {
        emit historyError(QStringLiteral("Cannot save an empty forecast response."));
        return false;
    }

    QJsonParseError parseError;
    const QJsonDocument document =
        QJsonDocument::fromJson(responseJson.toUtf8(), &parseError);

    if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
        const QString message =
            QStringLiteral("Cannot save forecast: invalid JSON response. ")
            + parseError.errorString();
        qWarning() << "[HistoryStore]" << message;
        emit historyError(message);
        return false;
    }

    const QJsonObject response = document.object();
    if (response.value(QStringLiteral("status")).toString() != QStringLiteral("success")) {
        emit historyError(QStringLiteral("Only successful forecasts can be saved."));
        return false;
    }

    const QString issueDate = response.value(QStringLiteral("issue_date")).toString();
    const QString forecastDate = response.value(QStringLiteral("forecast_date")).toString();
    const QJsonObject inputFeatures = response.value(QStringLiteral("input_features")).toObject();
    const QJsonObject reference = response.value(QStringLiteral("reference")).toObject();
    const QJsonObject results = response.value(QStringLiteral("results")).toObject();
    const QJsonObject models = response.value(QStringLiteral("models")).toObject();

    if (issueDate.isEmpty() || forecastDate.isEmpty() || inputFeatures.isEmpty()) {
        emit historyError(QStringLiteral("Forecast response is missing date or input-feature data."));
        return false;
    }

    const QJsonValue anomalyValue =
        results.value(QStringLiteral("predicted_next_day_temperature_anomaly_C"));
    const QJsonValue scoreValue =
        results.value(QStringLiteral("heatwave_proxy_score_percent"));
    const QJsonValue alertValue =
        results.value(QStringLiteral("heatwave_proxy_alert"));

    if (!anomalyValue.isDouble() || !scoreValue.isDouble() || !alertValue.isBool()) {
        emit historyError(QStringLiteral("Forecast response is missing valid result fields."));
        return false;
    }

    const double anomaly = anomalyValue.toDouble();
    const double modelScore = scoreValue.toDouble();
    const bool heatwaveAlert = alertValue.toBool();

    const QDate parsedForecastDate = QDate::fromString(forecastDate, Qt::ISODate);
    const QString displayDate = parsedForecastDate.isValid()
        ? parsedForecastDate.toString(QStringLiteral("dd MMM yyyy"))
        : forecastDate;

    QVariantMap record;
    record.insert(QStringLiteral("id"), QUuid::createUuid().toString(QUuid::WithoutBraces));
    record.insert(QStringLiteral("savedAtUtc"),
                  QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs));
    record.insert(QStringLiteral("issueDate"), issueDate);
    record.insert(QStringLiteral("forecastDate"), forecastDate);
    record.insert(QStringLiteral("date"), displayDate);
    record.insert(QStringLiteral("location"),
                  location.trimmed().isEmpty() ? QStringLiteral("Location not specified") : location.trimmed());

    record.insert(QStringLiteral("anomaly"), anomaly);
    record.insert(QStringLiteral("score"), modelScore);
    record.insert(QStringLiteral("heatwave"), heatwaveAlert
                  ? QStringLiteral("Alert")
                  : QStringLiteral("No alert"));
    record.insert(QStringLiteral("heatwaveAlert"), heatwaveAlert);
    record.insert(QStringLiteral("hasAnomaly"), true);
    record.insert(QStringLiteral("hasHeatwave"), true);
    record.insert(QStringLiteral("weather"), heatwaveAlert
                  ? QStringLiteral("☀")
                  : QStringLiteral("☁"));
    record.insert(QStringLiteral("accent"), heatwaveAlert
                  ? QStringLiteral("#F05252")
                  : QStringLiteral("#25C786"));

    // Preserve the complete model request context and the complete API result.
    record.insert(QStringLiteral("input_features"), inputFeatures.toVariantMap());
    record.insert(QStringLiteral("reference"), reference.toVariantMap());
    record.insert(QStringLiteral("results"), results.toVariantMap());
    record.insert(QStringLiteral("models"), models.toVariantMap());
    record.insert(QStringLiteral("model_note"), response.value(QStringLiteral("model_note")).toString());

    m_records.prepend(record);

    if (!saveToDisk()) {
        m_records.removeFirst();
        const QString message = QStringLiteral("Could not write prediction history to disk.");
        qWarning() << "[HistoryStore]" << message;
        emit historyError(message);
        return false;
    }

    emit recordsChanged();
    qInfo() << "[HistoryStore] Saved forecast" << forecastDate
            << "for" << record.value(QStringLiteral("location")).toString();
    return true;
}

bool HistoryStore::clearHistory()
{
    if (m_accountEmail.isEmpty() || m_storageFilePath.isEmpty())
        return false;

    const QVariantList previousRecords = m_records;
    m_records.clear();

    if (!saveToDisk()) {
        m_records = previousRecords;
        emit historyError(QStringLiteral("Could not clear prediction history."));
        return false;
    }

    emit recordsChanged();
    return true;
}
