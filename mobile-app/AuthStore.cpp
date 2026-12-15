#include "AuthStore.h"

#include <QDateTime>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QPasswordDigestor>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QDebug>
#include <QUuid>

namespace {
constexpr int kPasswordIterations = 600000;
constexpr int kPasswordHashBytes = 32;
constexpr int kSaltBytes = 16;
constexpr int kMinimumPasswordLength = 8;
constexpr int kMaximumPasswordLength = 128;
}

AuthStore::AuthStore(QObject *parent)
    : QObject(parent)
{
    const QString appDataDirectory =
        QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);

    if (appDataDirectory.isEmpty()) {
        const QString message = QStringLiteral("The local account storage folder is unavailable.");
        qWarning() << "[AuthStore]" << message;
        emit storageError(message);
        return;
    }

    if (!QDir().mkpath(appDataDirectory)) {
        const QString message = QStringLiteral("Could not create the local account storage folder.");
        qWarning() << "[AuthStore]" << message;
        emit storageError(message);
        return;
    }

    m_storageFilePath = QDir(appDataDirectory).filePath(QStringLiteral("accounts.json"));
    m_storageReady = loadAccounts();

    QSettings settings;
    m_lastUsedEmail = normalizeEmail(
        settings.value(QStringLiteral("auth/lastUsedEmail")).toString()
    );

    if (m_storageReady)
        restoreRememberedSession();

    qInfo() << "[AuthStore] Local account store:" << m_storageFilePath
            << "Accounts:" << m_accounts.size()
            << "Remembered session:" << m_authenticated;
}

bool AuthStore::isAuthenticated() const
{
    return m_authenticated;
}

QString AuthStore::currentEmail() const
{
    return m_currentEmail;
}

QString AuthStore::currentDisplayName() const
{
    return m_currentDisplayName;
}

QString AuthStore::lastUsedEmail() const
{
    return m_lastUsedEmail;
}

QString AuthStore::storageFilePath() const
{
    return m_storageFilePath;
}

int AuthStore::accountCount() const
{
    return m_accounts.size();
}

QString AuthStore::normalizeEmail(const QString &email)
{
    return email.trimmed().toLower();
}

QString AuthStore::normalizeName(const QString &name)
{
    QString value = name.trimmed();
    value.replace(QRegularExpression(QStringLiteral("\\s+")), QStringLiteral(" "));
    return value;
}

bool AuthStore::isValidEmail(const QString &email)
{
    static const QRegularExpression expression(
        QStringLiteral("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$"),
        QRegularExpression::CaseInsensitiveOption
    );
    return expression.match(email).hasMatch();
}

QByteArray AuthStore::createSalt(int size)
{
    QByteArray salt(size, '\0');
    QRandomGenerator *generator = QRandomGenerator::system();

    for (int i = 0; i < size; ++i)
        salt[i] = static_cast<char>(generator->generate() & 0xFFu);

    return salt;
}

QByteArray AuthStore::derivePasswordHash(
    const QString &password,
    const QByteArray &salt,
    int iterations
)
{
    return QPasswordDigestor::deriveKeyPbkdf2(
        QCryptographicHash::Sha256,
        password.toUtf8(),
        salt,
        iterations,
        kPasswordHashBytes
    );
}

bool AuthStore::constantTimeEquals(
    const QByteArray &left,
    const QByteArray &right
)
{
    if (left.size() != right.size())
        return false;

    unsigned char difference = 0;
    for (qsizetype i = 0; i < left.size(); ++i) {
        difference |= static_cast<unsigned char>(left.at(i) ^ right.at(i));
    }
    return difference == 0;
}

QVariantMap AuthStore::result(
    bool success,
    const QString &message,
    const QString &email,
    const QString &displayName
)
{
    QVariantMap response;
    response.insert(QStringLiteral("success"), success);
    response.insert(QStringLiteral("message"), message);
    response.insert(QStringLiteral("email"), email);
    response.insert(QStringLiteral("displayName"), displayName);
    return response;
}

bool AuthStore::loadAccounts()
{
    m_accounts = QJsonArray();

    if (m_storageFilePath.isEmpty())
        return false;

    if (!QFile::exists(m_storageFilePath))
        return true;

    QFile file(m_storageFilePath);
    if (!file.open(QIODevice::ReadOnly)) {
        const QString message =
            QStringLiteral("Could not read local accounts: ") + file.errorString();
        qWarning() << "[AuthStore]" << message;
        emit storageError(message);
        return false;
    }

    QJsonParseError parseError;
    const QJsonDocument document =
        QJsonDocument::fromJson(file.readAll(), &parseError);

    if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
        const QString message =
            QStringLiteral("The local account file is invalid JSON. It was not overwritten. ")
            + parseError.errorString();
        qWarning() << "[AuthStore]" << message;
        emit storageError(message);
        return false;
    }

    m_accounts = document.array();
    return true;
}

bool AuthStore::saveAccounts(const QJsonArray &accounts) const
{
    if (m_storageFilePath.isEmpty())
        return false;

    const QByteArray jsonData =
        QJsonDocument(accounts).toJson(QJsonDocument::Indented);

    QSaveFile file(m_storageFilePath);
    if (!file.open(QIODevice::WriteOnly)) {
        qWarning() << "[AuthStore] Cannot open account file:" << file.errorString();
        return false;
    }

    if (file.write(jsonData) != jsonData.size()) {
        qWarning() << "[AuthStore] Incomplete account write:" << file.errorString();
        file.cancelWriting();
        return false;
    }

    if (!file.commit()) {
        qWarning() << "[AuthStore] Could not commit account file:" << file.errorString();
        return false;
    }

    return true;
}

int AuthStore::findAccountIndex(const QString &normalizedEmail) const
{
    for (qsizetype i = 0; i < m_accounts.size(); ++i) {
        const QJsonObject account = m_accounts.at(i).toObject();
        if (normalizeEmail(account.value(QStringLiteral("email")).toString())
                == normalizedEmail) {
            return static_cast<int>(i);
        }
    }

    return -1;
}

void AuthStore::restoreRememberedSession()
{
    QSettings settings;
    const QString rememberedEmail = normalizeEmail(
        settings.value(QStringLiteral("auth/rememberedEmail")).toString()
    );

    if (rememberedEmail.isEmpty())
        return;

    const int index = findAccountIndex(rememberedEmail);
    if (index < 0) {
        settings.remove(QStringLiteral("auth/rememberedEmail"));
        settings.sync();
        return;
    }

    const QJsonObject account = m_accounts.at(index).toObject();
    m_currentEmail = rememberedEmail;
    m_currentDisplayName = account.value(QStringLiteral("displayName")).toString();
    m_authenticated = true;
}

void AuthStore::beginSession(
    const QString &email,
    const QString &displayName,
    bool rememberMe
)
{
    const bool changed = !m_authenticated
            || m_currentEmail != email
            || m_currentDisplayName != displayName;

    m_authenticated = true;
    m_currentEmail = email;
    m_currentDisplayName = displayName;

    QSettings settings;
    settings.setValue(QStringLiteral("auth/lastUsedEmail"), email);

    if (rememberMe)
        settings.setValue(QStringLiteral("auth/rememberedEmail"), email);
    else
        settings.remove(QStringLiteral("auth/rememberedEmail"));

    settings.sync();

    if (m_lastUsedEmail != email) {
        m_lastUsedEmail = email;
        emit lastUsedEmailChanged();
    }

    if (changed)
        emit authenticationChanged();
}

QVariantMap AuthStore::registerAccount(
    const QString &displayName,
    const QString &email,
    const QString &password,
    bool rememberMe
)
{
    if (!m_storageReady)
        return result(false, QStringLiteral("Local account storage is unavailable. Check the application data folder."));

    const QString cleanName = normalizeName(displayName);
    const QString cleanEmail = normalizeEmail(email);

    if (cleanName.size() < 2 || cleanName.size() > 40)
        return result(false, QStringLiteral("Name must contain 2 to 40 characters."));

    if (!isValidEmail(cleanEmail) || cleanEmail.size() > 254)
        return result(false, QStringLiteral("Enter a valid email address."));

    if (password.size() < kMinimumPasswordLength)
        return result(false, QStringLiteral("Password must contain at least 8 characters."));

    if (password.size() > kMaximumPasswordLength)
        return result(false, QStringLiteral("Password must be 128 characters or fewer."));

    if (findAccountIndex(cleanEmail) >= 0)
        return result(false, QStringLiteral("An account with this email already exists on this device. Please log in."));

    const QByteArray salt = createSalt(kSaltBytes);
    const QByteArray passwordHash =
        derivePasswordHash(password, salt, kPasswordIterations);

    if (salt.size() != kSaltBytes || passwordHash.size() != kPasswordHashBytes)
        return result(false, QStringLiteral("Could not generate the local password verifier. Please try again."));

    QJsonObject account;
    account.insert(QStringLiteral("email"), cleanEmail);
    account.insert(QStringLiteral("displayName"), cleanName);
    account.insert(QStringLiteral("salt"), QString::fromLatin1(salt.toBase64()));
    account.insert(QStringLiteral("passwordHash"), QString::fromLatin1(passwordHash.toBase64()));
    account.insert(QStringLiteral("hashAlgorithm"), QStringLiteral("PBKDF2-HMAC-SHA256"));
    account.insert(QStringLiteral("iterations"), kPasswordIterations);
    account.insert(QStringLiteral("createdAtUtc"),
                   QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs));

    QJsonArray updatedAccounts = m_accounts;
    updatedAccounts.append(account);

    if (!saveAccounts(updatedAccounts))
        return result(false, QStringLiteral("Could not save your account on this device. Please check folder permissions."));

    m_accounts = updatedAccounts;
    emit accountsChanged();

    beginSession(cleanEmail, cleanName, rememberMe);

    qInfo() << "[AuthStore] Registered local account:" << cleanEmail;
    return result(true, QStringLiteral("Account created successfully."), cleanEmail, cleanName);
}

QVariantMap AuthStore::loginAccount(
    const QString &email,
    const QString &password,
    bool rememberMe
)
{
    if (!m_storageReady)
        return result(false, QStringLiteral("Local account storage is unavailable. Check the application data folder."));

    const QString cleanEmail = normalizeEmail(email);

    if (!isValidEmail(cleanEmail))
        return result(false, QStringLiteral("Enter a valid email address."));

    if (password.isEmpty())
        return result(false, QStringLiteral("Enter your password."));

    if (password.size() > kMaximumPasswordLength)
        return result(false, QStringLiteral("Password must be 128 characters or fewer."));

    const int index = findAccountIndex(cleanEmail);
    if (index < 0)
        return result(false, QStringLiteral("No local account was found for this email. Please register first."));

    const QJsonObject account = m_accounts.at(index).toObject();
    const QByteArray salt = QByteArray::fromBase64(
        account.value(QStringLiteral("salt")).toString().toLatin1()
    );
    const QByteArray expectedHash = QByteArray::fromBase64(
        account.value(QStringLiteral("passwordHash")).toString().toLatin1()
    );
    const int iterations = account.value(QStringLiteral("iterations")).toInt();

    if (salt.size() != kSaltBytes
            || expectedHash.size() != kPasswordHashBytes
            || iterations < 600000
            || iterations > 1000000
            || account.value(QStringLiteral("hashAlgorithm")).toString()
                    != QStringLiteral("PBKDF2-HMAC-SHA256")) {
        return result(false, QStringLiteral("This local account record is invalid. Please contact support."));
    }

    const QByteArray actualHash = derivePasswordHash(password, salt, iterations);
    if (!constantTimeEquals(actualHash, expectedHash))
        return result(false, QStringLiteral("Incorrect email or password."));

    const QString displayName = account.value(QStringLiteral("displayName")).toString();
    beginSession(cleanEmail, displayName, rememberMe);

    qInfo() << "[AuthStore] Local login successful:" << cleanEmail;
    return result(true, QStringLiteral("Welcome back."), cleanEmail, displayName);
}

bool AuthStore::logout()
{
    QSettings settings;
    settings.remove(QStringLiteral("auth/rememberedEmail"));
    settings.sync();

    const bool wasAuthenticated = m_authenticated;
    m_authenticated = false;
    m_currentEmail.clear();
    m_currentDisplayName.clear();

    if (wasAuthenticated)
        emit authenticationChanged();

    qInfo() << "[AuthStore] Session ended. Local accounts were preserved.";
    return true;
}


QVariantMap AuthStore::deleteCurrentAccount()
{
    if (!m_storageReady)
        return result(false, QStringLiteral("Local account storage is unavailable."));

    if (!m_authenticated || m_currentEmail.isEmpty())
        return result(false, QStringLiteral("Please sign in before deleting an account."));

    const QString emailToDelete = m_currentEmail;
    const int index = findAccountIndex(emailToDelete);
    if (index < 0)
        return result(false, QStringLiteral("The current local account could not be found."));

    // Move this account's history file to a temporary backup first. If the
    // account registry update fails, restore the history file unchanged.
    const QString appDataDirectory =
        QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    const QString accountKey = QString::fromLatin1(
        QCryptographicHash::hash(emailToDelete.toUtf8(), QCryptographicHash::Sha256).toHex()
    );
    const QString historyDirectory = QDir(appDataDirectory).filePath(
        QStringLiteral("prediction_history")
    );
    const QString historyPath = QDir(historyDirectory).filePath(
        QStringLiteral("account_") + accountKey + QStringLiteral(".json")
    );

    QString backupPath;
    const bool hadHistory = QFile::exists(historyPath);
    if (hadHistory) {
        backupPath = historyPath + QStringLiteral(".deleting-")
                + QUuid::createUuid().toString(QUuid::WithoutBraces);
        if (!QFile::rename(historyPath, backupPath)) {
            return result(false, QStringLiteral(
                "Could not prepare this account's prediction history for deletion. No account data was removed."
            ));
        }
    }

    QJsonArray updatedAccounts = m_accounts;
    updatedAccounts.removeAt(index);

    if (!saveAccounts(updatedAccounts)) {
        if (hadHistory && !QFile::rename(backupPath, historyPath)) {
            qCritical() << "[AuthStore] Failed to restore history backup after account-file write failure:" << backupPath;
        }
        return result(false, QStringLiteral("Could not update local account storage. The account was not deleted."));
    }

    // The account has been removed from accounts.json. Now remove the staged
    // history file. If cleanup fails, restore both files to avoid orphaning data.
    if (hadHistory && QFile::exists(backupPath) && !QFile::remove(backupPath)) {
        const bool accountRestored = saveAccounts(m_accounts);
        const bool historyRestored = QFile::rename(backupPath, historyPath);
        if (!accountRestored || !historyRestored) {
            qCritical() << "[AuthStore] Account deletion rollback was incomplete."
                        << "Account restored:" << accountRestored
                        << "History restored:" << historyRestored;
        }
        return result(false, QStringLiteral("Could not permanently remove the account history file. The deletion was rolled back where possible."));
    }

    m_accounts = updatedAccounts;

    QSettings settings;
    settings.remove(QStringLiteral("auth/rememberedEmail"));
    if (normalizeEmail(settings.value(QStringLiteral("auth/lastUsedEmail")).toString())
            == emailToDelete) {
        settings.remove(QStringLiteral("auth/lastUsedEmail"));
        m_lastUsedEmail.clear();
        emit lastUsedEmailChanged();
    }
    // ProfileScreen stores its local display-name cache in this group.
    settings.remove(QStringLiteral("profile"));
    settings.sync();

    m_authenticated = false;
    m_currentEmail.clear();
    m_currentDisplayName.clear();

    emit accountsChanged();
    emit authenticationChanged();

    qInfo() << "[AuthStore] Permanently deleted local account and its scoped history:" << emailToDelete;
    return result(true, QStringLiteral("Your account and its saved prediction history were permanently deleted from this device."));
}

bool AuthStore::updateDisplayName(const QString &displayName)
{
    if (!m_storageReady || !m_authenticated)
        return false;

    const QString cleanName = normalizeName(displayName);
    if (cleanName.size() < 2 || cleanName.size() > 40)
        return false;

    const int index = findAccountIndex(m_currentEmail);
    if (index < 0)
        return false;

    QJsonArray updatedAccounts = m_accounts;
    QJsonObject account = updatedAccounts.at(index).toObject();
    account.insert(QStringLiteral("displayName"), cleanName);
    updatedAccounts.replace(index, account);

    if (!saveAccounts(updatedAccounts))
        return false;

    m_accounts = updatedAccounts;
    m_currentDisplayName = cleanName;
    emit accountsChanged();
    emit authenticationChanged();
    return true;
}

QVariantMap AuthStore::changePassword(
    const QString &currentPassword,
    const QString &newPassword
)
{
    if (!m_storageReady || !m_authenticated)
        return result(false, QStringLiteral("Please log in before changing your password."));

    if (newPassword.size() < kMinimumPasswordLength
            || newPassword.size() > kMaximumPasswordLength) {
        return result(false, QStringLiteral("New password must contain 8 to 128 characters."));
    }

    const int index = findAccountIndex(m_currentEmail);
    if (index < 0)
        return result(false, QStringLiteral("The local account could not be found."));

    QJsonObject account = m_accounts.at(index).toObject();
    const QByteArray oldSalt = QByteArray::fromBase64(
        account.value(QStringLiteral("salt")).toString().toLatin1()
    );
    const QByteArray oldHash = QByteArray::fromBase64(
        account.value(QStringLiteral("passwordHash")).toString().toLatin1()
    );
    const int iterations = account.value(QStringLiteral("iterations")).toInt();

    const QByteArray suppliedHash = derivePasswordHash(currentPassword, oldSalt, iterations);
    if (!constantTimeEquals(suppliedHash, oldHash))
        return result(false, QStringLiteral("Your current password is incorrect."));

    const QByteArray newSalt = createSalt(kSaltBytes);
    const QByteArray newHash = derivePasswordHash(newPassword, newSalt, kPasswordIterations);

    account.insert(QStringLiteral("salt"), QString::fromLatin1(newSalt.toBase64()));
    account.insert(QStringLiteral("passwordHash"), QString::fromLatin1(newHash.toBase64()));
    account.insert(QStringLiteral("iterations"), kPasswordIterations);
    account.insert(QStringLiteral("passwordUpdatedAtUtc"),
                   QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs));

    QJsonArray updatedAccounts = m_accounts;
    updatedAccounts.replace(index, account);

    if (!saveAccounts(updatedAccounts))
        return result(false, QStringLiteral("Could not save the new password."));

    m_accounts = updatedAccounts;
    emit accountsChanged();
    return result(true, QStringLiteral("Password updated successfully."), m_currentEmail, m_currentDisplayName);
}
