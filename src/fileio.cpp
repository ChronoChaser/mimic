#include "fileio.h"
#include "fbxbinary.h"
#include "glbbinary.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include "textureimage.h"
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
    QString format, error;
    const QImage image = TextureImage::read(url.toString(QUrl::FullyEncoded), &error, &format);
    if (image.isNull())
        setError(tr("无法读取图像：%1").arg(error));
    return {{QStringLiteral("valid"), !image.isNull()},
            {QStringLiteral("width"), image.width()},
            {QStringLiteral("height"), image.height()},
            {QStringLiteral("format"), format},
            {QStringLiteral("error"), m_lastError}};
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

// Accept relative image references only inside the same MCP project tree.
// Reject links at every component, including a link to a missing target.
bool FileIo::isMcpTexture(const QString &reference) const
{
    QString path = reference;
    path.replace(QLatin1Char('\\'), QLatin1Char('/'));
    if (path.isEmpty() || path.startsWith('/') || path.contains(':') || path.contains(QChar(0)))
        return false;
    QDir dir(mcpOutputDirectory());
    for (const auto &part : path.split('/')) {
        if (part.isEmpty() || part == ".." || part != part.trimmed()) return false;
        const QFileInfo info(dir, part);
        if (info.isSymLink() || info.isJunction()) return false;
        dir.setPath(info.absoluteFilePath());
    }
    const QFileInfo file(dir.absolutePath());
    return !file.exists() || file.isFile();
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

// Preserve Mimic's existing preferences while isolating each application's list.
static QSettings projectSettings()
{
    return QSettings(QStringLiteral("Mimic"), QCoreApplication::applicationName());
}

bool FileIo::recentEnabled() const
{
    return projectSettings().value(QStringLiteral("recentEnabled"), true).toBool();
}

void FileIo::setRecentEnabled(bool enabled)
{
    projectSettings().setValue(QStringLiteral("recentEnabled"), enabled);
    emit recentFilesChanged();
}

int FileIo::recentLimit() const
{
    return qBound(1, projectSettings().value(QStringLiteral("recentLimit"), 10).toInt(), 16);
}

void FileIo::setRecentLimit(int limit)
{
    auto settings = projectSettings();
    limit = qBound(1, limit, 16);
    settings.setValue(QStringLiteral("recentLimit"), limit);
    settings.setValue(QStringLiteral("recentFiles"),
                      settings.value(QStringLiteral("recentFiles")).toStringList().mid(0, limit));
    emit recentFilesChanged();
}

QStringList FileIo::recentFiles() const
{
    if (!recentEnabled())
        return {};
    auto settings = projectSettings();
    const auto stored = settings.value(QStringLiteral("recentFiles")).toStringList();
    const int limit = recentLimit();
    QStringList result;
    for (const QString &path : stored) {
        if (path.isEmpty() || !QFileInfo(path).isFile() || result.contains(path))
            continue;
        result.append(path);
        if (result.size() >= limit)
            break;
    }
    if (result != stored)
        settings.setValue(QStringLiteral("recentFiles"), result);
    return result;
}

void FileIo::addRecentFile(const QString &path)
{
    if (path.isEmpty() || !recentEnabled() || !QFileInfo(path).isFile())
        return;
    const QString absolute = QFileInfo(path).absoluteFilePath();
    QStringList recent = recentFiles();
    recent.removeAll(absolute);
    recent.prepend(absolute);
    projectSettings().setValue(QStringLiteral("recentFiles"), recent.mid(0, recentLimit()));
    emit recentFilesChanged();
}

void FileIo::clearRecentFiles()
{
    projectSettings().remove(QStringLiteral("recentFiles"));
    emit recentFilesChanged();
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
