#include "whackassets.h"

#include <QBuffer>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QImage>
#include <QImageReader>

QString WhackAssets::importImage(const QUrl &source)
{
    if (!source.isLocalFile() && source.scheme() != QStringLiteral("qrc"))
        return {};
    QImageReader reader(source.isLocalFile() ? source.toLocalFile() : ":" + source.path());
    const QImage image = reader.read();
    QByteArray bytes;
    QBuffer buffer(&bytes);
    if (image.isNull() || !buffer.open(QIODevice::WriteOnly) || !image.save(&buffer, "PNG"))
        return {};
    return cache(bytes);
}

QString WhackAssets::decode(const QString &png)
{
    auto bytes = QByteArray::fromBase64(png.toLatin1(), QByteArray::AbortOnBase64DecodingErrors);
    if (QImage::fromData(bytes, "PNG").isNull())
        return {};
    return cache(bytes);
}

QString WhackAssets::cache(const QByteArray &png)
{
    if (!m_dir.isValid())
        return {};
    const auto id = QCryptographicHash::hash(png, QCryptographicHash::Sha256).toHex();
    const auto path = m_dir.filePath(QString::fromLatin1(id) + ".png");
    QFile file(path);
    if (!file.exists() && (!file.open(QIODevice::WriteOnly) || file.write(png) != png.size()
                          || !file.flush())) {
        file.remove();
        return {};
    }
    return QUrl::fromLocalFile(path).toString();
}

QString WhackAssets::encode(const QUrl &cached) const
{
    QFile file(cached.toLocalFile());
    if (!m_dir.isValid() || QFileInfo(file).canonicalPath() != QDir(m_dir.path()).canonicalPath()
        || !file.open(QIODevice::ReadOnly))
        return {};
    return QString::fromLatin1(file.readAll().toBase64());
}
