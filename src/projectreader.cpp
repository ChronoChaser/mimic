#include "projectreader.h"

#include <QFile>
#include <QJSEngine>
#include <QJsonDocument>
#include <QtConcurrent/QtConcurrentRun>

ProjectReader::Result ProjectReader::read(const QString &path, bool animation)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {{}, {}, file.errorString()};
    QJsonParseError error;
    const auto doc = QJsonDocument::fromJson(file.readAll(), &error);
    if (file.error() != QFileDevice::NoError)
        return {{}, {}, file.errorString()};
    if (error.error != QJsonParseError::NoError)
        return {{}, {}, tr("JSON 解析失败（字节 %1）：%2").arg(error.offset).arg(error.errorString())};

    auto header = doc.object();
    auto scene = animation ? header.take("scene").toObject() : header;
    if ((animation && header.value("format") != "whack-project")
        || scene.value("format") != "mimic-scene" || !scene.value("objects").isArray())
        return {{}, {}, tr("项目类型或场景数据无效")};
    const auto objects = scene.take("objects").toArray();
    if (animation)
        header.insert("scene", scene);
    else
        header = scene;
    return {header, objects, {}};
}

void ProjectReader::start(const QString &path, bool animation)
{
    clear();
    auto *task = new QFutureWatcher<Result>(this);
    m_task = task;
    connect(task, &QFutureWatcher<Result>::finished, this, [this, task] {
        if (task != m_task)
            return;
        m_task = nullptr;
        auto result = task->result();
        task->deleteLater();
        if (!result.error.isEmpty()) {
            emit failed(result.error);
            return;
        }
        m_objects = result.objects;
        emit ready(qjsEngine(this)->toScriptValue(result.header), int(m_objects.size()));
    });
    task->setFuture(QtConcurrent::run(&ProjectReader::read, path, animation));
}

QJSValue ProjectReader::takeObject(int index)
{
    if (index < 0 || index >= m_objects.size())
        return {};
    auto value = m_objects.at(index);
    m_objects.replace(index, QJsonValue());
    return qjsEngine(this)->toScriptValue(value);
}

void ProjectReader::clear()
{
    if (m_task) {
        m_task->cancel();
        m_task->deleteLater();
        m_task = nullptr;
    }
    m_objects = {};
}
