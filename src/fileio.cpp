#include "fileio.h"
#include "fbxbinary.h"
#include "glbbinary.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QImageReader>
#include <QFileInfo>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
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

bool FileIo::fileExists(const QUrl &url) const
{
    return QFileInfo::exists(toLocalPath(url));
}

QVariantMap FileIo::imageInfo(const QUrl &url) const
{
    m_lastError.clear();
    const QString path = toLocalPath(url);
    QImageReader reader(path);
    reader.setDecideFormatFromContent(true);
    if (!reader.canRead()) {
        setError(tr("无法读取图像：%1").arg(reader.errorString()));
        return {{QStringLiteral("valid"), false},
                {QStringLiteral("error"), m_lastError}};
    }
    const QSize size = reader.size();
    return {{QStringLiteral("valid"), true},
            {QStringLiteral("width"), size.width()},
            {QStringLiteral("height"), size.height()},
            {QStringLiteral("format"), QString::fromLatin1(reader.format())},
            {QStringLiteral("error"), QString()}};
}

QVariantMap FileIo::readBinaryFbx(const QUrl &url) const
{
    m_lastError.clear();
    const QVariantMap result = FbxBinary::readFile(toLocalPath(url));
    if (result.value(QStringLiteral("binary")).toBool()
            && !result.value(QStringLiteral("valid")).toBool())
        setError(result.value(QStringLiteral("error")).toString());
    return result;
}

QVariantMap FileIo::readBinaryGlb(const QUrl &url) const
{
    m_lastError.clear();
    const QVariantMap result = GlbBinary::readFile(toLocalPath(url));
    if (!result.value(QStringLiteral("valid")).toBool())
        setError(result.value(QStringLiteral("error")).toString());
    return result;
}

bool FileIo::writeBinaryGlb(const QUrl &url, const QVariantList &parts) const
{
    m_lastError.clear();
    QString error;
    if (!GlbBinary::writeFile(toLocalPath(url), parts, error)) {
        setError(error);
        return false;
    }
    return true;
}

QVariantMap FileIo::loadPanelLayout() const
{
    QSettings settings(QStringLiteral("Mimic"), QStringLiteral("Mimic"));
    return settings.value(QStringLiteral("panelLayout")).toMap();
}

void FileIo::savePanelLayout(const QVariantMap &layout) const
{
    QSettings settings(QStringLiteral("Mimic"), QStringLiteral("Mimic"));
    settings.setValue(QStringLiteral("panelLayout"), layout);
}

QString FileIo::mcpOutputDirectory() const
{
    const bool whack = QCoreApplication::applicationName() == QStringLiteral("Whack");
    QString root = qEnvironmentVariable(whack ? "WHACK_MCP_OUTPUT_DIR" : "MIMIC_MCP_OUTPUT_DIR").trimmed();
    if (root.isEmpty()) {
        const QString documents = QStandardPaths::writableLocation(
            QStandardPaths::DocumentsLocation);
        root = (documents.isEmpty() ? QDir::homePath() : documents)
               + (whack ? QStringLiteral("/Whack") : QStringLiteral("/Mimic"));
    } else if (QDir::isRelativePath(root)) {
        root = QDir::home().absoluteFilePath(root);
    }
    return QDir::cleanPath(QDir(root).absolutePath());
}

QString FileIo::resolveMcpOutputPath(const QString &fileName) const
{
    m_lastError.clear();
    const QString root = mcpOutputDirectory();
    if (root.isEmpty() || !QDir().mkpath(root)) {
        setError(tr("MCP 输出目录不可用：%1").arg(root));
        return {};
    }

    const QString name = fileName.trimmed();
    if (name.isEmpty() || name == QStringLiteral(".")
            || name == QStringLiteral("..")
            || name.contains(QLatin1Char('/'))
            || name.contains(QLatin1Char('\\'))
            || name.contains(QChar(0))) {
        setError(tr("MCP 输出文件名必须是不含路径的文件名"));
        return {};
    }

    const QString path = QDir(root).absoluteFilePath(name);
    const QFileInfo info(path);
    if (info.isSymLink() || (info.exists() && !info.isFile())) {
        setError(tr("MCP 输出目标已存在且不是普通文件：%1").arg(name));
        return {};
    }
    return path;
}

QStringList FileIo::recentFiles() const
{
    QSettings settings(QStringLiteral("Mimic"), QStringLiteral("Mimic"));
    const QStringList stored = settings.value(QStringLiteral("recentFiles")).toStringList();
    QStringList result;
    for (const QString &path : stored) {
        if (path.isEmpty() || !QFileInfo::exists(path) || result.contains(path))
            continue;
        result.append(path);
        if (result.size() >= 10)
            break;
    }
    if (result != stored)
        settings.setValue(QStringLiteral("recentFiles"), result);
    return result;
}

void FileIo::addRecentFile(const QString &path) const
{
    if (path.isEmpty())
        return;
    const QString absolute = QFileInfo(path).absoluteFilePath();
    QSettings settings(QStringLiteral("Mimic"), QStringLiteral("Mimic"));
    QStringList recent = settings.value(QStringLiteral("recentFiles")).toStringList();
    recent.removeAll(absolute);
    recent.prepend(absolute);
    while (recent.size() > 10)
        recent.removeLast();
    settings.setValue(QStringLiteral("recentFiles"), recent);
}

void FileIo::clearRecentFiles() const
{
    QSettings settings(QStringLiteral("Mimic"), QStringLiteral("Mimic"));
    settings.remove(QStringLiteral("recentFiles"));
}

QString FileIo::readText(const QUrl &url) const
{
    m_lastError.clear();
    const QString path = url.scheme() == QStringLiteral("qrc")
                         ? QStringLiteral(":") + url.path()
                         : toLocalPath(url);
    QFile file(path);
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
