#include "textureimage.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QUrl>
#include <QtEndian>
#include <cstring>
#include <zlib.h>

namespace {
QString pathOf(const QString &ref)
{
    if (ref.startsWith("file:", Qt::CaseInsensitive))
        return QUrl(ref).toLocalFile();
    if (ref.startsWith("qrc:/"))
        return ":" + QUrl(ref).path();
    QString path = ref;
    return path.replace('\\', '/');
}

bool unpackRow(QByteArrayView input, char *out, int size)
{
    while (!input.empty()) {
        const int code = quint8(input.front());
        input = input.sliced(1);
        if (code == 128)
            continue;
        const int count = code < 128 ? code + 1 : 257 - code;
        const int consumed = code < 128 ? count : 1;
        if (count > size || consumed > input.size())
            return false;
        if (code < 128)
            memcpy(out, input.data(), count);
        else
            memset(out, input.front(), count);
        out += count;
        size -= count;
        input = input.sliced(consumed);
    }
    return size == 0;
}

// Adobe Photoshop File Formats Specification, Image Data section.
// Read the merged composite only. Layer records and masks can be very large.
QImage composite(QFile &file)
{
    const auto header = file.read(26);
    if (header.size() != 26 || !header.startsWith("8BPS")
        || qFromBigEndian<quint16>(header.data() + 4) != 1)
        return {};
    const auto channels = qFromBigEndian<quint16>(header.data() + 12);
    const auto h = qFromBigEndian<quint32>(header.data() + 14);
    const auto w = qFromBigEndian<quint32>(header.data() + 18);
    const auto depth = qFromBigEndian<quint16>(header.data() + 22);
    const auto mode = qFromBigEndian<quint16>(header.data() + 24);
    const int colors = mode == 3 ? 3 : 1;
    if ((mode != 3 && mode != 1) || channels < colors || channels > 56 || (depth != 8 && depth != 16) || !w
        || !h || w > 30000 || h > 30000 || quint64(w) * h > 64 * 1024 * 1024)
        return {};
    bool alpha = false;
    for (int i = 0; i < 3; ++i) {
        auto size = file.read(4);
        if (size.size() != 4)
            return {};
        const auto length = qFromBigEndian<quint32>(size.data());
        if (length > file.size() - file.pos())
            return {};
        const auto end = file.pos() + length;
        if (i == 2 && length >= 6) {
            const auto layers = file.read(6);
            if (layers.size() != 6)
                return {};
            alpha = channels > colors && qFromBigEndian<quint32>(layers.data()) >= 2
                && qFromBigEndian<qint16>(layers.data() + 4) < 0;
        }
        if (!file.seek(end))
            return {};
    }
    const auto compression = file.read(2);
    if (compression.size() != 2)
        return {};
    const int codec = qFromBigEndian<quint16>(compression.data());
    const int stride = depth / 8, bytes = int(w) * stride;
    const qint64 rows = qint64(h) * channels;
    QByteArray lengths, pixels;
    if (codec == 1) {
        lengths = file.read(rows * 2);
        if (lengths.size() != rows * 2)
            return {};
    } else if (codec == 2 || codec == 3) {
        constexpr int limit = 256 * 1024 * 1024;
        if (rows * bytes > limit || file.bytesAvailable() > limit)
            return {};
        const auto input = file.readAll();
        uLongf n = uLongf(rows * bytes);
        pixels.resize(n);
        if (uncompress(reinterpret_cast<Bytef *>(pixels.data()), &n,
                reinterpret_cast<const Bytef *>(input.constData()), uLong(input.size()))
                != Z_OK
            || n != uLongf(rows * bytes))
            return {};
    } else if (codec != 0 || rows * bytes > file.bytesAvailable())
        return {};
    QImage image(int(w), int(h), QImage::Format_RGBA8888);
    if (image.isNull())
        return {};
    image.fill(Qt::white);
    QByteArray row(bytes, Qt::Uninitialized);
    for (int c = 0; c < colors + int(alpha); ++c) {
        for (int y = 0; y < int(h); ++y) {
            const qint64 index = qint64(c) * h + y;
            if (codec == 0) {
                if (file.read(row.data(), bytes) != bytes)
                    return {};
            } else if (codec == 1) {
                const int length = qFromBigEndian<quint16>(lengths.constData() + index * 2);
                const auto packed = file.read(length);
                if (packed.size() != length || !unpackRow(packed, row.data(), bytes))
                    return {};
            } else {
                memcpy(row.data(), pixels.constData() + index * bytes, bytes);
                if (codec == 3) {
                    quint16 sum = 0;
                    for (int x = 0; x < bytes; x += stride) {
                        if (stride == 1)
                            row[x] = char(sum += quint8(row[x]));
                        else {
                            sum += qFromBigEndian<quint16>(row.data() + x);
                            row[x] = char(sum >> 8);
                        }
                    }
                }
            }
            uchar *p = image.scanLine(y);
            for (int x = 0; x < int(w); ++x, p += 4) {
                const auto v = quint8(row[x * stride]);
                if (c == colors)
                    p[3] = v;
                else if (colors == 1)
                    p[0] = p[1] = p[2] = v;
                else
                    p[c] = v;
            }
        }
    }
    return image;
}
}

QString TextureImage::resolve(const QString &reference, const QString &scenePath)
{
    if (reference.isEmpty())
        return {};
    QString path = pathOf(reference);
    if (path.startsWith(":/"))
        return "qrc" + path;
    if (path.isEmpty())
        return {};
    if (QDir::isRelativePath(path)) {
        if (!QUrl(path).scheme().isEmpty())
            return {};
        const QDir base = scenePath.isEmpty() ? QDir::current() : QFileInfo(scenePath).absoluteDir();
        path = base.absoluteFilePath(path);
    }
    return QUrl::fromLocalFile(QDir::cleanPath(path)).toString(QUrl::FullyEncoded);
}

QString TextureImage::relative(const QString &reference, const QString &scenePath)
{
    if (scenePath.isEmpty() || reference.isEmpty() || !QUrl(reference).isLocalFile())
        return reference;
    const auto rel = QFileInfo(scenePath).absoluteDir().relativeFilePath(pathOf(reference));
    return QDir::isAbsolutePath(rel) ? reference : rel;
}

QImage TextureImage::read(const QString &reference, QString *error, QString *format)
{
    const QString path = pathOf(reference);
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        if (error)
            *error = file.errorString();
        return {};
    }
    if (file.peek(4) == "8BPS") {
        if (format)
            *format = "psd";
        auto image = composite(file);
        if (!image.isNull())
            return image;
        if (error)
            *error = QStringLiteral(
                "Invalid or unsupported PSD. Use a merged 8/16-bit RGB or grayscale image.");
        return {};
    }
    QImageReader reader(&file);
    reader.setDecideFormatFromContent(true);
    if (format)
        *format = QString::fromLatin1(reader.format());
    auto image = reader.read();
    if (image.isNull() && error)
        *error = reader.errorString();
    return image;
}
