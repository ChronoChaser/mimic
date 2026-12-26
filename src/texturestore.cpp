#include "texturestore.h"
#include "textureimage.h"

#include <QBuffer>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>

QString TextureStore::resolve(const QString &reference, const QString &scenePath) const
{
    return TextureImage::resolve(reference, scenePath);
}

QString TextureStore::relative(const QString &reference, const QString &scenePath) const
{
    return TextureImage::relative(reference, scenePath);
}

QString TextureStore::preview(const QString &source)
{
    if (source.isEmpty())
        return {};
    if (m_previews.contains(source))
        return m_previews.value(source);
    const QString url = importImage(source);
    m_previews.insert(source, url);
    return url;
}

QString TextureStore::importImage(const QString &source)
{
    m_error.clear();
    const auto ref = resolve(source, { });
    if (ref.isEmpty()) {
        m_error = tr("请使用本地图像文件");
        return {};
    }
    m_previews.remove(ref);
    const QImage image = TextureImage::read(ref, &m_error);
    if (image.isNull())
        return {};
    QByteArray bytes;
    QBuffer buffer(&bytes);
    QString url;
    if (buffer.open(QIODevice::WriteOnly) && image.save(&buffer, "PNG"))
        url = cache(bytes);
    if (url.isEmpty())
        m_error = tr("无法缓存贴图");
    else
        m_previews.insert(ref, url);
    return url;
}

QString TextureStore::decode(const QString &png)
{
    auto bytes = QByteArray::fromBase64(png.toLatin1(), QByteArray::AbortOnBase64DecodingErrors);
    if (QImage::fromData(bytes, "PNG").isNull())
        return {};
    return cache(bytes);
}

QString TextureStore::cache(const QByteArray &png)
{
    if (!m_dir.isValid())
        return {};
    const auto id = QCryptographicHash::hash(png, QCryptographicHash::Sha256).toHex();
    const auto path = m_dir.filePath(QString::fromLatin1(id) + ".png");
    QFile file(path);
    if (!file.exists()
        && (!file.open(QIODevice::WriteOnly) || file.write(png) != png.size() || !file.flush())) {
        file.remove();
        return {};
    }
    return QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded);
}

QString TextureStore::encode(const QUrl &cached) const
{
    QFile file(cached.toLocalFile());
    if (!m_dir.isValid() || QFileInfo(file).canonicalPath() != QDir(m_dir.path()).canonicalPath()
        || !file.open(QIODevice::ReadOnly))
        return {};
    return QString::fromLatin1(file.readAll().toBase64());
}
