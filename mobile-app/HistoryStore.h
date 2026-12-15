#ifndef HISTORYSTORE_H
#define HISTORYSTORE_H

#include <QObject>
#include <QString>
#include <QVariantList>

class HistoryStore final : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QVariantList records READ records NOTIFY recordsChanged)
    Q_PROPERTY(QString storageFilePath READ storageFilePath NOTIFY storageFilePathChanged)
    Q_PROPERTY(QString accountEmail READ accountEmail NOTIFY accountChanged)

public:
    explicit HistoryStore(QObject *parent = nullptr);

    QVariantList records() const;
    QString storageFilePath() const;
    QString accountEmail() const;

    // Switches the in-memory history to the signed-in account. Each account's records are stored in a separate JSON file. Empty email clears the active scope.
    Q_INVOKABLE bool setCurrentAccount(const QString &email);

    // Accepts the exact successful JSON response returned by FastAPI.
    // Returns true only when the record was validated and saved to disk.
    Q_INVOKABLE bool addSuccessfulForecastJson(
        const QString &responseJson,
        const QString &location
    );

    Q_INVOKABLE bool clearHistory();

signals:
    void recordsChanged();
    void storageFilePathChanged();
    void accountChanged();
    void historyError(const QString &message);

private:
    bool loadFromDisk();
    bool saveToDisk() const;

    QVariantList m_records;
    QString m_storageFilePath;
    QString m_accountEmail;
    QString m_accountKey;
};

#endif // HISTORYSTORE_H
