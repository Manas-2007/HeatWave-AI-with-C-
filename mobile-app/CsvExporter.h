#ifndef CSVEXPORTER_H
#define CSVEXPORTER_H

#include <QObject>
#include <QString>

class CsvExporter : public QObject
{
    Q_OBJECT

public:
    explicit CsvExporter(QObject *parent = nullptr);

    Q_INVOKABLE QString exportToCsv(const QString &csvContent);
};

#endif // CSVEXPORTER_H