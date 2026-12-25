#pragma once

#include <QFutureWatcher>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>

// The background task owns only file data. Build JS objects on the owning
// engine's thread, one mesh at a time, as the loading dialog requests them.
class ProjectReader : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void start(const QString &path, bool animation);
    Q_INVOKABLE QJSValue takeObject(int index);
    Q_INVOKABLE void clear();

signals:
    void ready(QJSValue project, int count);
    void failed(QString error);

private:
    struct Result {
        QJsonObject header;
        QJsonArray objects;
        QString error;
    };
    static Result read(const QString &path, bool animation);
    QFutureWatcher<Result> *m_task = nullptr;
    QJsonArray m_objects;
};
