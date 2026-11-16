#include "fileio.h"

#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QTextStream>

FileIo::FileIo(QObject *parent)
    : QObject(parent)
{
}

QString FileIo::toLocalPath(const QUrl &url) const
{
    return url.isLocalFile() ? url.toLocalFile() : url.toString();
}

QUrl FileIo::fromLocalPath(const QString &path) const
{
    return QUrl::fromLocalFile(path);
}

QString FileIo::fileName(const QUrl &url) const
{
    return QFileInfo(toLocalPath(url)).fileName();
}

QString FileIo::readText(const QUrl &url) const
{
    m_lastError.clear();
    QFile file(toLocalPath(url));
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        setError(tr("无法打开文件：%1").arg(file.errorString()));
        return {};
    }
    QTextStream stream(&file);
    stream.setEncoding(QStringConverter::Utf8);
    const QString contents = stream.readAll();
    if (stream.status() != QTextStream::Ok)
        setError(tr("读取文件时发生错误"));
    return contents;
}

bool FileIo::writeText(const QUrl &url, const QString &contents) const
{
    m_lastError.clear();
    const QString path = toLocalPath(url);
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text)) {
        setError(tr("无法写入文件：%1").arg(file.errorString()));
        return false;
    }
    QTextStream stream(&file);
    stream.setEncoding(QStringConverter::Utf8);
    stream << contents;
    stream.flush();
    if (stream.status() != QTextStream::Ok || !file.commit()) {
        setError(tr("保存文件时发生错误：%1").arg(file.errorString()));
        return false;
    }
    return true;
}

void FileIo::setError(const QString &error) const
{
    if (m_lastError == error)
        return;
    m_lastError = error;
    // Const setter keeps the Q_INVOKABLE read/write API tidy; notify explicitly.
    emit const_cast<FileIo *>(this)->lastErrorChanged();
}
