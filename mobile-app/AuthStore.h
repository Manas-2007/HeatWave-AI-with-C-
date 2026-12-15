#ifndef AUTHSTORE_H
#define AUTHSTORE_H

#include <QObject>
#include <QString>
#include <QVariantMap>
#include <QJsonArray>

class AuthStore final : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool authenticated READ isAuthenticated NOTIFY authenticationChanged)
    Q_PROPERTY(QString currentEmail READ currentEmail NOTIFY authenticationChanged)
    Q_PROPERTY(QString currentDisplayName READ currentDisplayName NOTIFY authenticationChanged)
    Q_PROPERTY(QString lastUsedEmail READ lastUsedEmail NOTIFY lastUsedEmailChanged)
    Q_PROPERTY(QString storageFilePath READ storageFilePath CONSTANT)
    Q_PROPERTY(int accountCount READ accountCount NOTIFY accountsChanged)

public:
    explicit AuthStore(QObject *parent = nullptr);

    bool isAuthenticated() const;
    QString currentEmail() const;
    QString currentDisplayName() const;
    QString lastUsedEmail() const;
    QString storageFilePath() const;
    int accountCount() const;

    // Creates a device-local account. Passwords are stored only as salted
    // PBKDF2-HMAC-SHA256 verifiers, never as plain text.
    Q_INVOKABLE QVariantMap registerAccount(
        const QString &displayName,
        const QString &email,
        const QString &password,
        bool rememberMe
    );

    // Verifies a previously registered account on this Windows user profile.
    Q_INVOKABLE QVariantMap loginAccount(
        const QString &email,
        const QString &password,
        bool rememberMe
    );

    // Clears the remembered session but intentionally keeps the local account.
    Q_INVOKABLE bool logout();

    // Permanently deletes the currently signed-in local account and its
    // account-scoped prediction history from this device.
    Q_INVOKABLE QVariantMap deleteCurrentAccount();

    // Keeps the Profile tab's display name in sync with the signed-in account.
    Q_INVOKABLE bool updateDisplayName(const QString &displayName);

    // Password changes require the current password. This does not provide
    // password recovery; there is no verified email/server in local-only mode.
    Q_INVOKABLE QVariantMap changePassword(
        const QString &currentPassword,
        const QString &newPassword
    );

signals:
    void authenticationChanged();
    void lastUsedEmailChanged();
    void accountsChanged();
    void storageError(const QString &message);

private:
    bool loadAccounts();
    bool saveAccounts(const QJsonArray &accounts) const;
    void restoreRememberedSession();
    void beginSession(const QString &email, const QString &displayName, bool rememberMe);
    int findAccountIndex(const QString &normalizedEmail) const;

    static QString normalizeEmail(const QString &email);
    static QString normalizeName(const QString &name);
    static bool isValidEmail(const QString &email);
    static QByteArray createSalt(int size = 16);
    static QByteArray derivePasswordHash(const QString &password,
                                         const QByteArray &salt,
                                         int iterations);
    static bool constantTimeEquals(const QByteArray &left, const QByteArray &right);
    static QVariantMap result(bool success, const QString &message,
                              const QString &email = QString(),
                              const QString &displayName = QString());

    QJsonArray m_accounts;
    QString m_storageFilePath;
    QString m_lastUsedEmail;
    QString m_currentEmail;
    QString m_currentDisplayName;
    bool m_authenticated = false;
    bool m_storageReady = false;
};

#endif // AUTHSTORE_H
