#include "CsvExporter.h"

#include <QDir>
#include <QFileInfo>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStringConverter>
#include <QTextStream>
#include <QDebug>

CsvExporter::CsvExporter(QObject *parent)
    : QObject(parent)
{
}

QString CsvExporter::exportToCsv(const QString &csvText)
{
    if (csvText.trimmed().isEmpty()) {
        qWarning() << "[CsvExporter] Refusing to save an empty CSV.";
        return {};
    }

    // Use the platform's Downloads location. On Android 11+ Qt may return
    // an app-scoped Downloads directory because public folders are restricted
    // by scoped storage. On desktop this resolves to the user's Downloads folder.
    QString downloadDirectory =
        QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);

    if (downloadDirectory.isEmpty()) {
        downloadDirectory =
            QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    }

    if (downloadDirectory.isEmpty()) {
        qWarning() << "[CsvExporter] No writable download/documents location.";
        return {};
    }

    const QString appDirectory =
        QDir(downloadDirectory).filePath(QStringLiteral("HeatWaveAI"));

    if (!QDir().mkpath(appDirectory)) {
        qWarning() << "[CsvExporter] Could not create export directory:" << appDirectory;
        return {};
    }

    const QString filePath =
        QDir(appDirectory).filePath(QStringLiteral("HeatWaveAI_History.csv"));

    QSaveFile file(filePath);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text)) {
        qWarning() << "[CsvExporter] Could not open CSV:" << file.errorString()
                   << "Path:" << filePath;
        return {};
    }

    QTextStream stream(&file);
    stream.setEncoding(QStringConverter::Utf8);
    stream << csvText;
    stream.flush();

    if (stream.status() != QTextStream::Ok || !file.commit()) {
        qWarning() << "[CsvExporter] CSV write/commit failed:" << file.errorString();
        file.cancelWriting();
        return {};
    }

    qInfo() << "[CsvExporter] CSV exported successfully:" << QFileInfo(filePath).absoluteFilePath();
    return QFileInfo(filePath).absoluteFilePath();
}
