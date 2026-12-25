#include "glbbinary.h"

#include <QBuffer>
#include <QColor>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QMatrix4x4>
#include <QQuaternion>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QtEndian>

#include <cmath>
#include <functional>
#include <limits>
#include <cstring>

namespace {

constexpr quint32 GlbMagic = 0x46546C67; // "glTF"
constexpr quint32 GlbVersion = 2;
constexpr quint32 ChunkJson = 0x4E4F534A;
constexpr quint32 ChunkBin = 0x004E4942;

struct BufferView {
    int buffer = 0;
    int byteOffset = 0;
    int byteLength = 0;
    int byteStride = 0;
};

struct Accessor {
    int bufferView = -1;
    int byteOffset = 0;
    int componentType = 0;
    int count = 0;
    QString type;
    bool normalized = false;
};

int componentSize(int type)
{
    switch (type) {
    case 5120: case 5121: return 1; // BYTE / UNSIGNED_BYTE
    case 5122: case 5123: return 2; // SHORT / UNSIGNED_SHORT
    case 5125: case 5126: return 4; // UNSIGNED_INT / FLOAT
    default: return 0;
    }
}

int componentCount(const QString &type)
{
    if (type == QStringLiteral("SCALAR")) return 1;
    if (type == QStringLiteral("VEC2")) return 2;
    if (type == QStringLiteral("VEC3")) return 3;
    if (type == QStringLiteral("VEC4")) return 4;
    if (type == QStringLiteral("MAT2")) return 4;
    if (type == QStringLiteral("MAT3")) return 9;
    if (type == QStringLiteral("MAT4")) return 16;
    return 0;
}

QString hexColor(const QJsonArray &factor)
{
    auto channel = [&factor](int index, double fallback) {
        const double d = index < factor.size() ? factor[index].toDouble(fallback) : fallback;
        return qBound(0, qRound(d * 255.0), 255);
    };
    const int r = channel(0, 1.0), g = channel(1, 1.0), b = channel(2, 1.0);
    return QStringLiteral("#%1%2%3")
        .arg(r, 2, 16, QLatin1Char('0'))
        .arg(g, 2, 16, QLatin1Char('0'))
        .arg(b, 2, 16, QLatin1Char('0'))
        .toUpper();
}

QString safeName(const QString &value, const QString &fallback)
{
    const QString trimmed = value.trimmed();
    return trimmed.isEmpty() ? fallback : trimmed;
}

QString variantString(const QVariant &value, const QString &fallback)
{
    return value.isValid() && !value.toString().isEmpty() ? value.toString() : fallback;
}

double variantDouble(const QVariant &value, double fallback)
{
    bool ok = false;
    const double result = value.toDouble(&ok);
    return ok ? result : fallback;
}

bool readUInt32(const QByteArray &data, qsizetype at, quint32 &value)
{
    if (at < 0 || at + 4 > data.size())
        return false;
    value = qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(data.constData()) + at);
    return true;
}

QByteArray decodeDataUri(const QString &uri)
{
    const int comma = uri.indexOf(QLatin1Char(','));
    if (comma < 0 || !uri.startsWith(QStringLiteral("data:")))
        return {};
    const QString header = uri.left(comma);
    if (!header.contains(QStringLiteral(";base64")))
        return {};
    return QByteArray::fromBase64(uri.mid(comma + 1).toLatin1());
}

QString cachedImage(const QByteArray &bytes, const QString &mimeType, const QString &hint)
{
    if (bytes.isEmpty())
        return {};
    QString extension;
    QString mime = mimeType;
    if (mime == QStringLiteral("image/png") || bytes.startsWith("\x89PNG"))
        extension = QStringLiteral(".png");
    else if (mime == QStringLiteral("image/jpeg") || bytes.startsWith("\xFF\xD8"))
        extension = QStringLiteral(".jpg");
    QByteArray output = bytes;
    if (extension.isEmpty()) {
        QImage image = QImage::fromData(bytes);
        if (image.isNull())
            return {};
        QByteArray png;
        {
            QBuffer buffer(&png);
            buffer.open(QIODevice::WriteOnly);
            if (!image.save(&buffer, "PNG"))
                return {};
        }
        output = png;
        extension = QStringLiteral(".png");
        mime = QStringLiteral("image/png");
    }

    QString dirPath = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (!dirPath.isEmpty())
        dirPath += QStringLiteral("/glb-textures");
    bool cacheReady = !dirPath.isEmpty() && QDir().mkpath(dirPath);
    if (!cacheReady) {
        // Sandboxed/test runs may not be allowed to write the user cache.
        dirPath = QDir::tempPath() + QStringLiteral("/mimic-glb-textures");
        cacheReady = QDir().mkpath(dirPath);
    }
    if (!cacheReady)
        return {};
    const QByteArray hash = QCryptographicHash::hash(output, QCryptographicHash::Sha1).toHex();
    const QString path = QDir(dirPath).filePath(QString::fromLatin1(hash) + extension);
    if (!QFileInfo::exists(path)) {
        QSaveFile file(path);
        if (!file.open(QIODevice::WriteOnly) || file.write(output) != output.size()
                || !file.commit())
            return {};
    }
    return QUrl::fromLocalFile(path).toString();
}

} // namespace

namespace GlbBinary {

QVariantMap readFile(const QString &path)
{
    QVariantMap result;
    result.insert(QStringLiteral("valid"), false);
    result.insert(QStringLiteral("format"), QStringLiteral("glb"));
    result.insert(QStringLiteral("version"), 0);
    result.insert(QStringLiteral("parts"), QVariantList());

    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("无法打开 GLB 文件：%1").arg(file.errorString()));
        return result;
    }
    const QByteArray data = file.readAll();
    if (data.size() < 20) {
        result.insert(QStringLiteral("error"), QStringLiteral("GLB 文件为空或过短"));
        return result;
    }
    quint32 magic = 0, version = 0, totalLength = 0;
    readUInt32(data, 0, magic);
    readUInt32(data, 4, version);
    readUInt32(data, 8, totalLength);
    if (magic != GlbMagic) {
        result.insert(QStringLiteral("error"), QStringLiteral("不是 glTF 二进制 .glb 文件"));
        return result;
    }
    if (version != GlbVersion) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("仅支持 glTF 2.0（文件版本 %1）").arg(version));
        return result;
    }
    const qsizetype end = qMin<qsizetype>(data.size(), totalLength > 0 ? totalLength : data.size());
    qsizetype at = 12;
    QByteArray jsonChunk, binChunk;
    while (at + 8 <= end) {
        quint32 length = 0, type = 0;
        if (!readUInt32(data, at, length) || !readUInt32(data, at + 4, type))
            break;
        at += 8;
        if (length > quint32(end - at)) {
            result.insert(QStringLiteral("error"), QStringLiteral("GLB 区块长度无效"));
            return result;
        }
        const QByteArray chunk = data.mid(at, qsizetype(length));
        if (type == ChunkJson && jsonChunk.isEmpty())
            jsonChunk = chunk;
        else if (type == ChunkBin && binChunk.isEmpty())
            binChunk = chunk;
        at += length;
    }
    if (jsonChunk.isEmpty()) {
        result.insert(QStringLiteral("error"), QStringLiteral("GLB 缺少 JSON 区块"));
        return result;
    }

    QJsonParseError jsonError;
    const QJsonDocument document = QJsonDocument::fromJson(jsonChunk, &jsonError);
    if (jsonError.error != QJsonParseError::NoError || !document.isObject()) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("GLB JSON 无效：%1").arg(jsonError.errorString()));
        return result;
    }
    const QJsonObject root = document.object();
    const QJsonObject asset = root.value(QStringLiteral("asset")).toObject();
    if (asset.value(QStringLiteral("version")).toString() != QStringLiteral("2.0")) {
        result.insert(QStringLiteral("error"), QStringLiteral("仅支持 glTF 2.0"));
        return result;
    }
    result.insert(QStringLiteral("version"), 2);

    // Buffers -------------------------------------------------------------
    QVector<QByteArray> buffers;
    const QJsonArray bufferArray = root.value(QStringLiteral("buffers")).toArray();
    for (int i = 0; i < bufferArray.size(); ++i) {
        const QJsonObject object = bufferArray[i].toObject();
        const QString uri = object.value(QStringLiteral("uri")).toString();
        QByteArray bytes;
        if (uri.isEmpty() && i == 0)
            bytes = binChunk;
        else if (uri.startsWith(QStringLiteral("data:")))
            bytes = decodeDataUri(uri);
        else if (!uri.isEmpty()) {
            const QString local = QUrl::fromPercentEncoding(uri.toUtf8());
            const QString resolved = QFileInfo(local).isAbsolute()
                ? local : QFileInfo(path).absoluteDir().filePath(local);
            QFile external(resolved);
            if (external.open(QIODevice::ReadOnly))
                bytes = external.readAll();
        }
        buffers.push_back(bytes);
    }
    if (buffers.isEmpty())
        buffers.push_back(binChunk);

    // BufferViews / accessors --------------------------------------------
    QVector<BufferView> views;
    for (const QJsonValue &value : root.value(QStringLiteral("bufferViews")).toArray()) {
        const QJsonObject object = value.toObject();
        BufferView view;
        view.buffer = object.value(QStringLiteral("buffer")).toInt(0);
        view.byteOffset = object.value(QStringLiteral("byteOffset")).toInt(0);
        view.byteLength = object.value(QStringLiteral("byteLength")).toInt(0);
        view.byteStride = object.value(QStringLiteral("byteStride")).toInt(0);
        views.push_back(view);
    }
    QVector<Accessor> accessors;
    for (const QJsonValue &value : root.value(QStringLiteral("accessors")).toArray()) {
        const QJsonObject object = value.toObject();
        Accessor accessor;
        accessor.bufferView = object.value(QStringLiteral("bufferView")).toInt(-1);
        accessor.byteOffset = object.value(QStringLiteral("byteOffset")).toInt(0);
        accessor.componentType = object.value(QStringLiteral("componentType")).toInt(0);
        accessor.count = object.value(QStringLiteral("count")).toInt(0);
        accessor.type = object.value(QStringLiteral("type")).toString();
        accessor.normalized = object.value(QStringLiteral("normalized")).toBool(false);
        accessors.push_back(accessor);
    }

    auto accessorBytes = [&](int index, const Accessor *&accessorOut) -> const QByteArray * {
        if (index < 0 || index >= accessors.size()) {
            accessorOut = nullptr;
            return nullptr;
        }
        accessorOut = &accessors[index];
        if (accessorOut->bufferView < 0 || accessorOut->bufferView >= views.size())
            return nullptr;
        const BufferView &view = views[accessorOut->bufferView];
        if (view.buffer < 0 || view.buffer >= buffers.size())
            return nullptr;
        return &buffers[view.buffer];
    };

    auto readFloats = [&](int index, int wantedComponents, QVector<float> &out) -> bool {
        const Accessor *accessor = nullptr;
        const QByteArray *buffer = accessorBytes(index, accessor);
        if (!accessor || !buffer || accessor->count <= 0)
            return false;
        const int size = componentSize(accessor->componentType);
        const int components = componentCount(accessor->type);
        if (size == 0 || components < wantedComponents)
            return false;
        const BufferView &view = views[accessor->bufferView];
        const int stride = view.byteStride > 0 ? view.byteStride : size * components;
        const qsizetype base = qsizetype(view.byteOffset) + accessor->byteOffset;
        if (base < 0 || base + qsizetype(accessor->count - 1) * stride
                + qsizetype(components * size) > buffer->size())
            return false;
        out.clear();
        out.reserve(accessor->count * wantedComponents);
        for (int i = 0; i < accessor->count; ++i) {
            const char *row = buffer->constData() + base + qsizetype(i) * stride;
            for (int c = 0; c < wantedComponents; ++c) {
                const char *p = row + c * size;
                double value = 0.0;
                switch (accessor->componentType) {
                case 5126: {
                    quint32 bits = qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(p));
                    float f;
                    std::memcpy(&f, &bits, sizeof(f));
                    value = f;
                    break;
                }
                case 5121: value = double(quint8(*p)) / (accessor->normalized ? 255.0 : 1.0); break;
                case 5120: value = double(qint8(*p)) / (accessor->normalized ? 127.0 : 1.0); break;
                case 5123: value = double(qFromLittleEndian<quint16>(reinterpret_cast<const uchar *>(p)))
                                      / (accessor->normalized ? 65535.0 : 1.0); break;
                case 5122: value = double(qFromLittleEndian<qint16>(reinterpret_cast<const uchar *>(p)))
                                      / (accessor->normalized ? 32767.0 : 1.0); break;
                case 5125: value = double(qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(p))); break;
                default: return false;
                }
                out.push_back(float(value));
            }
        }
        return true;
    };

    auto readIndices = [&](int index, QVector<quint32> &out) -> bool {
        const Accessor *accessor = nullptr;
        const QByteArray *buffer = accessorBytes(index, accessor);
        if (!accessor || !buffer || accessor->count <= 0)
            return false;
        const int size = componentSize(accessor->componentType);
        if (size == 0 || accessor->type != QStringLiteral("SCALAR"))
            return false;
        const BufferView &view = views[accessor->bufferView];
        const int stride = view.byteStride > 0 ? view.byteStride : size;
        const qsizetype base = qsizetype(view.byteOffset) + accessor->byteOffset;
        if (base < 0 || base + qsizetype(accessor->count - 1) * stride + size > buffer->size())
            return false;
        out.clear();
        out.reserve(accessor->count);
        for (int i = 0; i < accessor->count; ++i) {
            const char *p = buffer->constData() + base + qsizetype(i) * stride;
            if (accessor->componentType == 5121)
                out.push_back(quint8(*p));
            else if (accessor->componentType == 5123)
                out.push_back(qFromLittleEndian<quint16>(reinterpret_cast<const uchar *>(p)));
            else if (accessor->componentType == 5125)
                out.push_back(qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(p)));
            else
                return false;
        }
        return true;
    };

    // Images --------------------------------------------------------------
    QVector<QString> imageUrls;
    const QJsonArray images = root.value(QStringLiteral("images")).toArray();
    for (const QJsonValue &value : images) {
        const QJsonObject object = value.toObject();
        QString url;
        const QString uri = object.value(QStringLiteral("uri")).toString();
        if (!uri.isEmpty()) {
            if (uri.startsWith(QStringLiteral("data:"))) {
                url = cachedImage(decodeDataUri(uri),
                                  object.value(QStringLiteral("mimeType")).toString(), uri);
            } else {
                const QString local = QUrl::fromPercentEncoding(uri.toUtf8());
                const QString resolved = QFileInfo(local).isAbsolute()
                    ? local : QFileInfo(path).absoluteDir().filePath(local);
                if (QFileInfo::exists(resolved))
                    url = QUrl::fromLocalFile(resolved).toString();
            }
        } else if (object.contains(QStringLiteral("bufferView"))) {
            const int viewIndex = object.value(QStringLiteral("bufferView")).toInt(-1);
            if (viewIndex >= 0 && viewIndex < views.size()) {
                const BufferView &view = views[viewIndex];
                if (view.buffer >= 0 && view.buffer < buffers.size()) {
                    const QByteArray bytes = buffers[view.buffer].mid(view.byteOffset, view.byteLength);
                    url = cachedImage(bytes, object.value(QStringLiteral("mimeType")).toString(), uri);
                }
            }
        }
        imageUrls.push_back(url);
    }

    QVector<QString> textureUrls;
    for (const QJsonValue &value : root.value(QStringLiteral("textures")).toArray()) {
        const QJsonObject object = value.toObject();
        const int source = object.value(QStringLiteral("source")).toInt(-1);
        textureUrls.push_back(source >= 0 && source < imageUrls.size()
                              ? imageUrls[source] : QString());
    }

    // Materials -----------------------------------------------------------
    struct MaterialData {
        QString name;
        QString color = QStringLiteral("#FFFFFF");
        double roughness = 1.0;
        double metalness = 1.0;
        double opacity = 1.0;
        double emissive = 0.0;
        QString emissiveColor = QStringLiteral("#000000");
        QString texture;
    };
    QVector<MaterialData> materials;
    for (const QJsonValue &value : root.value(QStringLiteral("materials")).toArray()) {
        const QJsonObject object = value.toObject();
        MaterialData material;
        material.name = safeName(object.value(QStringLiteral("name")).toString(),
                                 QStringLiteral("GLB Material"));
        const QJsonObject pbr = object.value(QStringLiteral("pbrMetallicRoughness")).toObject();
        const QJsonArray baseColor = pbr.value(QStringLiteral("baseColorFactor")).toArray();
        material.color = baseColor.isEmpty() ? QStringLiteral("#FFFFFF") : hexColor(baseColor);
        const double alpha = baseColor.size() >= 4 ? baseColor[3].toDouble(1.0) : 1.0;
        const QString alphaMode = object.value(QStringLiteral("alphaMode")).toString();
        material.opacity = (alphaMode == QStringLiteral("OPAQUE") ? 1.0 : alpha);
        material.roughness = pbr.value(QStringLiteral("roughnessFactor")).toDouble(1.0);
        material.metalness = pbr.value(QStringLiteral("metallicFactor")).toDouble(1.0);
        const QJsonObject baseTexture = pbr.value(QStringLiteral("baseColorTexture")).toObject();
        const int textureIndex = baseTexture.value(QStringLiteral("index")).toInt(-1);
        if (textureIndex >= 0 && textureIndex < textureUrls.size())
            material.texture = textureUrls[textureIndex];
        const QJsonArray emissive = object.value(QStringLiteral("emissiveFactor")).toArray();
        if (!emissive.isEmpty()) {
            const double er = emissive[0].toDouble(), eg = emissive[1].toDouble();
            const double eb = emissive[2].toDouble();
            const double peak = qMax(er, qMax(eg, eb));
            if (peak > 0.0001) {
                const int r = qBound(0, qRound(er / peak * 255.0), 255);
                const int g = qBound(0, qRound(eg / peak * 255.0), 255);
                const int b = qBound(0, qRound(eb / peak * 255.0), 255);
                material.emissiveColor = QStringLiteral("#%1%2%3")
                    .arg(r, 2, 16, QLatin1Char('0'))
                    .arg(g, 2, 16, QLatin1Char('0'))
                    .arg(b, 2, 16, QLatin1Char('0')).toUpper();
                material.emissive = qMin(2.0, peak);
            }
        }
        materials.push_back(material);
    }

    // Nodes / meshes ------------------------------------------------------
    const QJsonArray nodes = root.value(QStringLiteral("nodes")).toArray();
    const QJsonArray meshes = root.value(QStringLiteral("meshes")).toArray();
    QVariantList parts;
    int partNumber = 0;

    auto materialPayload = [&](int index, QVariantMap &payload, QString &name) -> bool {
        if (index < 0 || index >= materials.size())
            return false;
        const MaterialData &material = materials[index];
        name = material.name;
        payload.insert(QStringLiteral("color"), material.color);
        payload.insert(QStringLiteral("roughness"), material.roughness);
        payload.insert(QStringLiteral("metalness"), material.metalness);
        payload.insert(QStringLiteral("opacity"), qBound(0.02, material.opacity, 1.0));
        payload.insert(QStringLiteral("emissive"), material.emissive);
        payload.insert(QStringLiteral("emissiveColor"), material.emissiveColor);
        payload.insert(QStringLiteral("texture"), material.texture);
        payload.insert(QStringLiteral("preset"), QString());
        return true;
    };

    auto appendPrimitive = [&](const QJsonObject &primitive, const QMatrix4x4 &transform,
                               const QString &baseName) {
        if (primitive.value(QStringLiteral("mode")).toInt(4) != 4)
            return;
        const QJsonObject attributes = primitive.value(QStringLiteral("attributes")).toObject();
        const int positionAccessor = attributes.value(QStringLiteral("POSITION")).toInt(-1);
        QVector<float> sourcePositions;
        if (positionAccessor < 0 || !readFloats(positionAccessor, 3, sourcePositions))
            return;
        const int vertexCount = sourcePositions.size() / 3;
        if (vertexCount <= 0)
            return;

        QVector<float> uvs;
        const int uvAccessor = attributes.value(QStringLiteral("TEXCOORD_0")).toInt(-1);
        const bool hasUVs = uvAccessor >= 0 && readFloats(uvAccessor, 2, uvs)
                            && uvs.size() == vertexCount * 2;

        QVector<quint32> indices;
        if (primitive.contains(QStringLiteral("indices"))) {
            if (!readIndices(primitive.value(QStringLiteral("indices")).toInt(-1), indices))
                return;
        } else {
            indices.reserve(vertexCount);
            for (int i = 0; i < vertexCount; ++i)
                indices.push_back(quint32(i));
        }
        if (indices.size() < 3 || indices.size() % 3 != 0)
            return;

        QVariantList positions;
        positions.reserve(vertexCount * 3);
        for (int i = 0; i < vertexCount; ++i) {
            const QVector3D p = transform.map(QVector3D(sourcePositions[i * 3],
                                                        sourcePositions[i * 3 + 1],
                                                        sourcePositions[i * 3 + 2]));
            positions.push_back(double(p.x()));
            positions.push_back(double(p.y()));
            positions.push_back(double(p.z()));
        }

        QVariantList outIndices;
        QVariantList faceUVs;
        for (int i = 0; i + 2 < indices.size(); i += 3) {
            const quint32 a = indices[i], b = indices[i + 1], c = indices[i + 2];
            if (a >= quint32(vertexCount) || b >= quint32(vertexCount) || c >= quint32(vertexCount))
                continue;
            outIndices.push_back(int(a));
            outIndices.push_back(int(b));
            outIndices.push_back(-int(c) - 1);
            if (hasUVs) {
                QVariantList triangle;
                for (quint32 index : {a, b, c}) {
                    QVariantList uv;
                    uv.push_back(double(uvs[index * 2]));
                    uv.push_back(1.0 - double(uvs[index * 2 + 1]));
                    triangle.push_back(uv);
                }
                faceUVs.push_back(triangle);
            }
        }
        if (outIndices.isEmpty())
            return;

        QVariantMap part;
        QString materialName;
        QVariantMap payload;
        const int materialIndex = primitive.value(QStringLiteral("material")).toInt(-1);
        const bool hasMaterial = materialPayload(materialIndex, payload, materialName);
        QString name = baseName;
        if (hasMaterial && name.isEmpty())
            name = materialName;
        if (name.isEmpty())
            name = QStringLiteral("GLB Mesh %1").arg(++partNumber);
        else
            ++partNumber;
        part.insert(QStringLiteral("name"), name);
        part.insert(QStringLiteral("positions"), positions);
        part.insert(QStringLiteral("indices"), outIndices);
        if (hasUVs)
            part.insert(QStringLiteral("faceUVs"), faceUVs);
        if (hasMaterial) {
            part.insert(QStringLiteral("material"), payload);
            part.insert(QStringLiteral("materialName"), materialName);
        }
        parts.push_back(part);
    };

    QMatrix4x4 identity;
    std::function<void(int, const QMatrix4x4 &, int)> visitNode;
    visitNode = [&](int nodeIndex, const QMatrix4x4 &parent, int depth) {
        if (nodeIndex < 0 || nodeIndex >= nodes.size() || depth > 128)
            return;
        const QJsonObject node = nodes[nodeIndex].toObject();
        QMatrix4x4 local;
        if (node.contains(QStringLiteral("matrix"))) {
            const QJsonArray m = node.value(QStringLiteral("matrix")).toArray();
            if (m.size() == 16) {
                for (int row = 0; row < 4; ++row)
                    for (int col = 0; col < 4; ++col)
                        local(row, col) = float(m[col * 4 + row].toDouble());
            }
        } else {
            const QJsonArray t = node.value(QStringLiteral("translation")).toArray();
            const QJsonArray r = node.value(QStringLiteral("rotation")).toArray();
            const QJsonArray s = node.value(QStringLiteral("scale")).toArray();
            if (t.size() == 3)
                local.translate(float(t[0].toDouble()), float(t[1].toDouble()), float(t[2].toDouble()));
            if (r.size() == 4)
                local.rotate(QQuaternion(float(r[3].toDouble()), float(r[0].toDouble()),
                                         float(r[1].toDouble()), float(r[2].toDouble())));
            if (s.size() == 3)
                local.scale(float(s[0].toDouble()), float(s[1].toDouble()), float(s[2].toDouble()));
        }
        const QMatrix4x4 world = parent * local;
        if (node.contains(QStringLiteral("mesh"))) {
            const int meshIndex = node.value(QStringLiteral("mesh")).toInt(-1);
            if (meshIndex >= 0 && meshIndex < meshes.size()) {
                const QJsonObject mesh = meshes[meshIndex].toObject();
                const QString baseName = safeName(node.value(QStringLiteral("name")).toString(),
                                                  safeName(mesh.value(QStringLiteral("name")).toString(), QString()));
                const QJsonArray primitives = mesh.value(QStringLiteral("primitives")).toArray();
                for (const QJsonValue &value : primitives)
                    appendPrimitive(value.toObject(), world, baseName);
            }
        }
        for (const QJsonValue &value : node.value(QStringLiteral("children")).toArray())
            visitNode(value.toInt(-1), world, depth + 1);
    };

    QJsonArray roots;
    const QJsonArray scenes = root.value(QStringLiteral("scenes")).toArray();
    int sceneIndex = root.value(QStringLiteral("scene")).toInt(0);
    if (sceneIndex >= 0 && sceneIndex < scenes.size())
        roots = scenes[sceneIndex].toObject().value(QStringLiteral("nodes")).toArray();
    if (roots.isEmpty()) {
        for (const QJsonValue &value : nodes) {
            const QJsonObject node = value.toObject();
            if (node.contains(QStringLiteral("mesh")))
                roots.push_back(value);
        }
    }
    for (const QJsonValue &value : roots)
        visitNode(value.toInt(-1), identity, 0);

    if (parts.isEmpty()) {
        result.insert(QStringLiteral("error"), QStringLiteral("GLB 中没有可导入的三角网格"));
        return result;
    }
    result.insert(QStringLiteral("valid"), true);
    result.insert(QStringLiteral("error"), QString());
    result.insert(QStringLiteral("parts"), parts);
    return result;
}

bool writeFile(const QString &path, const QVariantList &parts, QString &error)
{
    error.clear();
    if (parts.isEmpty()) {
        error = QStringLiteral("没有可导出的网格");
        return false;
    }

    QByteArray bin;
    QJsonArray bufferViews, accessors, meshesJson, nodesJson, materialsJson;
    QJsonArray imagesJson, texturesJson, samplersJson;
    QJsonObject asset;
    asset.insert(QStringLiteral("version"), QStringLiteral("2.0"));
    const bool hierarchical = parts.first().toMap().contains(QStringLiteral("node"));
    asset.insert(QStringLiteral("generator"), hierarchical ? QStringLiteral("Whack") : QStringLiteral("Mimic"));

    auto align4 = [&bin]() {
        while (bin.size() % 4 != 0)
            bin.push_back('\0');
    };

    auto appendBufferView = [&](const QByteArray &bytes, int target = 0,
                                const QJsonObject &extras = QJsonObject()) {
        align4();
        QJsonObject view;
        view.insert(QStringLiteral("buffer"), 0);
        view.insert(QStringLiteral("byteOffset"), bin.size());
        view.insert(QStringLiteral("byteLength"), bytes.size());
        if (target != 0)
            view.insert(QStringLiteral("target"), target);
        for (auto it = extras.begin(); it != extras.end(); ++it)
            view.insert(it.key(), it.value());
        bin.append(bytes);
        align4();
        bufferViews.append(view);
        return int(bufferViews.size() - 1);
    };

    auto appendFloatAccessor = [&](const QVector<float> &values, int components,
                                   const QString &type, bool withBounds, int target = 34962) {
        QByteArray bytes;
        bytes.resize(values.size() * 4);
        for (int i = 0; i < values.size(); ++i) {
            float value = values[i];
            std::memcpy(bytes.data() + i * 4, &value, 4);
        }
        for (int i = 0; i < values.size(); ++i) {
            float value;
            std::memcpy(&value, bytes.constData() + i * 4, 4);
            if (!std::isfinite(value))
                return -1;
        }
        const int viewIndex = appendBufferView(bytes, target);
        QJsonObject accessor;
        accessor.insert(QStringLiteral("bufferView"), viewIndex);
        accessor.insert(QStringLiteral("componentType"), 5126);
        accessor.insert(QStringLiteral("count"), values.size() / components);
        accessor.insert(QStringLiteral("type"), type);
        if (withBounds) {
            QJsonArray minValues, maxValues;
            for (int c = 0; c < components; ++c) {
                double minimum = std::numeric_limits<double>::max();
                double maximum = std::numeric_limits<double>::lowest();
                for (int i = c; i < values.size(); i += components) {
                    minimum = qMin(minimum, double(values[i]));
                    maximum = qMax(maximum, double(values[i]));
                }
                minValues.append(minimum);
                maxValues.append(maximum);
            }
            accessor.insert(QStringLiteral("min"), minValues);
            accessor.insert(QStringLiteral("max"), maxValues);
        }
        accessors.append(accessor);
        return int(accessors.size() - 1);
    };

    auto appendIndexAccessor = [&](const QVector<quint32> &values) {
        QByteArray bytes;
        bytes.resize(values.size() * 4);
        for (int i = 0; i < values.size(); ++i)
            qToLittleEndian<quint32>(values[i], reinterpret_cast<uchar *>(bytes.data()) + i * 4);
        const int viewIndex = appendBufferView(bytes, 34963);
        QJsonObject accessor;
        accessor.insert(QStringLiteral("bufferView"), viewIndex);
        accessor.insert(QStringLiteral("componentType"), 5125);
        accessor.insert(QStringLiteral("count"), values.size());
        accessor.insert(QStringLiteral("type"), QStringLiteral("SCALAR"));
        accessors.append(accessor);
        return int(accessors.size() - 1);
    };

    QJsonObject sampler;
    sampler.insert(QStringLiteral("magFilter"), 9729);
    sampler.insert(QStringLiteral("minFilter"), 9987);
    sampler.insert(QStringLiteral("wrapS"), 10497);
    sampler.insert(QStringLiteral("wrapT"), 10497);
    const int samplerIndex = samplersJson.size();
    samplersJson.append(sampler);

    QHash<QString, int> textureCache;
    QHash<QString, int> materialCache;

    auto textureIndexFor = [&](const QString &source) -> int {
        if (source.isEmpty())
            return -1;
        if (textureCache.contains(source))
            return textureCache[source];
        QString local = source;
        const QUrl url(source);
        if (url.isLocalFile())
            local = url.toLocalFile();
        else if (url.scheme().isEmpty())
            local = QUrl::fromPercentEncoding(source.toUtf8());
        QImageReader reader(local);
        reader.setDecideFormatFromContent(true);
        QImage image = reader.read();
        if (image.isNull())
            return -1;
        QByteArray bytes;
        QBuffer buffer(&bytes);
        buffer.open(QIODevice::WriteOnly);
        if (!image.save(&buffer, "PNG"))
            return -1;
        const int viewIndex = appendBufferView(bytes);
        QJsonObject imageJson;
        imageJson.insert(QStringLiteral("bufferView"), viewIndex);
        imageJson.insert(QStringLiteral("mimeType"), QStringLiteral("image/png"));
        const int imageIndex = imagesJson.size();
        imagesJson.append(imageJson);
        QJsonObject texture;
        texture.insert(QStringLiteral("sampler"), samplerIndex);
        texture.insert(QStringLiteral("source"), imageIndex);
        const int textureIndex = texturesJson.size();
        texturesJson.append(texture);
        textureCache.insert(source, textureIndex);
        return textureIndex;
    };

    auto materialIndexFor = [&](const QVariantMap &part, const QVariantMap &material) {
        const QString id = part.value(QStringLiteral("materialId")).toString();
        if (!id.isEmpty() && materialCache.contains(id))
            return materialCache[id];
        QJsonObject object;
        object.insert(QStringLiteral("name"),
                      variantString(material.value(QStringLiteral("name")),
                                    variantString(part.value(QStringLiteral("materialName")),
                                                  QStringLiteral("Material"))));
        QJsonObject pbr;
        const QColor color(variantString(material.value(QStringLiteral("color")),
                                         QStringLiteral("#C48D68")));
        QJsonArray factor;
        factor.append(color.redF());
        factor.append(color.greenF());
        factor.append(color.blueF());
        factor.append(color.alphaF() * variantDouble(material.value(QStringLiteral("opacity")), 1.0));
        pbr.insert(QStringLiteral("baseColorFactor"), factor);
        pbr.insert(QStringLiteral("metallicFactor"),
                   qBound(0.0, variantDouble(material.value(QStringLiteral("metalness")), 0.0), 1.0));
        pbr.insert(QStringLiteral("roughnessFactor"),
                   qBound(0.0, variantDouble(material.value(QStringLiteral("roughness")), 0.55), 1.0));
        const int textureIndex = textureIndexFor(material.value(QStringLiteral("texture")).toString());
        if (textureIndex >= 0) {
            QJsonObject textureInfo;
            textureInfo.insert(QStringLiteral("index"), textureIndex);
            pbr.insert(QStringLiteral("baseColorTexture"), textureInfo);
        }
        object.insert(QStringLiteral("pbrMetallicRoughness"), pbr);
        const double emissive = variantDouble(material.value(QStringLiteral("emissive")), 0.0);
        const QColor emissiveColor(variantString(material.value(QStringLiteral("emissiveColor")),
                                                   QStringLiteral("#000000")));
        if (emissive > 0.0001) {
            QJsonArray e;
            e.append(qMin(1.0, emissiveColor.redF() * emissive));
            e.append(qMin(1.0, emissiveColor.greenF() * emissive));
            e.append(qMin(1.0, emissiveColor.blueF() * emissive));
            object.insert(QStringLiteral("emissiveFactor"), e);
        }
        if (factor[3].toDouble() < 0.999) {
            object.insert(QStringLiteral("alphaMode"), QStringLiteral("BLEND"));
            object.insert(QStringLiteral("doubleSided"), true);
        }
        materialsJson.append(object);
        const int index = materialsJson.size() - 1;
        if (!id.isEmpty())
            materialCache.insert(id, index);
        return index;
    };

    QJsonArray sceneNodes;
    QJsonArray skins;
    int meshCount = 0;
    if (hierarchical) {
        // Preserve node indices even if a group has no mesh or follows its children.
        QVector<QJsonArray> children(parts.size());
        for (int i = 0; i < parts.size(); ++i) {
            const QVariantMap part = parts.at(i).toMap();
            const int parent = part.value(QStringLiteral("parent"), -1).toInt();
            if (parent < -1 || parent >= parts.size() || parent == i) {
                error = QStringLiteral("无效的父节点");
                return false;
            }
            if (parent < 0)
                sceneNodes.append(i);
            else
                children[parent].append(i);
        }
        QJsonArray reachable = sceneNodes;
        for (int i = 0; i < reachable.size(); ++i) {
            for (const auto &child : children.at(reachable.at(i).toInt()))
                reachable.append(child);
        }
        if (reachable.size() != parts.size()) {
            error = QStringLiteral("节点层级存在循环");
            return false;
        }
        for (int i = 0; i < parts.size(); ++i) {
            QJsonObject node = QJsonObject::fromVariantMap(parts.at(i).toMap().value(QStringLiteral("node")).toMap());
            if (!children.at(i).isEmpty())
                node.insert(QStringLiteral("children"), children.at(i));
            nodesJson.append(node);
        }
    }

    for (int i = 0; i < parts.size(); ++i) {
        const QVariantMap part = parts.at(i).toMap();
        if (hierarchical && part.value(QStringLiteral("group")).toBool())
            continue;
        ++meshCount;
        const QVariantList positions = part.value(QStringLiteral("positions")).toList();
        if (positions.isEmpty() || positions.size() % 3 != 0)
            continue;
        QVector<float> positionValues;
        positionValues.reserve(positions.size());
        for (const QVariant &v : positions)
            positionValues.push_back(float(v.toDouble()));
        const int vertexCount = positionValues.size() / 3;

        QVector<quint32> indexValues;
        const QVariantList indices = part.value(QStringLiteral("indices")).toList();
        for (const QVariant &v : indices) {
            const int index = v.toInt();
            if (index >= 0 && index < vertexCount)
                indexValues.push_back(quint32(index));
        }
        if (indexValues.size() < 3 || indexValues.size() % 3 != 0)
            continue;

        const int positionAccessor = appendFloatAccessor(positionValues, 3, QStringLiteral("VEC3"), true);
        if (positionAccessor < 0)
            continue;

        QJsonObject attributes;
        attributes.insert(QStringLiteral("POSITION"), positionAccessor);

        const auto skin = part.value(QStringLiteral("skin")).toMap();
        if (hierarchical && !skin.isEmpty()) {
            const auto joints = skin.value(QStringLiteral("joints")).toList();
            const auto matrices = skin.value(QStringLiteral("matrices")).toList();
            const auto slotsList = skin.value(QStringLiteral("indices")).toList();
            const auto weights = skin.value(QStringLiteral("weights")).toList();
            if (joints.isEmpty() || joints.size() > 65536 || matrices.size() != joints.size() * 16
                    || slotsList.size() != vertexCount * 4 || weights.size() != slotsList.size()) {
                error = QStringLiteral("蒙皮数据长度无效");
                return false;
            }
            QJsonArray jointNodes;
            for (const auto &joint : joints) {
                const int node = joint.toInt();
                if (node < 0 || node >= nodesJson.size() || jointNodes.contains(node)) {
                    error = QStringLiteral("无效或重复的蒙皮关节");
                    return false;
                }
                jointNodes.append(node);
            }
            QByteArray bytes(slotsList.size() * 2, Qt::Uninitialized);
            QVector<float> weightsData, bindData;
            for (int k = 0; k < slotsList.size(); ++k) {
                const int index = slotsList[k].toInt();
                const float weight = weights[k].toFloat();
                if (index < 0 || index >= joints.size() || weight < 0 || weight > 1) {
                    error = QStringLiteral("蒙皮关节索引或权重无效");
                    return false;
                }
                qToLittleEndian<quint16>(quint16(index), bytes.data() + 2 * k);
                weightsData.append(weight);
            }
            for (const auto &component : matrices)
                bindData.append(component.toFloat());
            const int bind = appendFloatAccessor(bindData, 16, QStringLiteral("MAT4"), false, 0);
            const int w = appendFloatAccessor(weightsData, 4, QStringLiteral("VEC4"), false);
            if (bind < 0 || w < 0) {
                error = QStringLiteral("无效的蒙皮矩阵或权重");
                return false;
            }
            attributes.insert(QStringLiteral("WEIGHTS_0"), w);
            attributes.insert(QStringLiteral("JOINTS_0"), accessors.size());
            accessors.append(QJsonObject{
                {QStringLiteral("bufferView"), appendBufferView(bytes, 34962)},
                {QStringLiteral("componentType"), 5123},
                {QStringLiteral("count"), vertexCount},
                {QStringLiteral("type"), QStringLiteral("VEC4")}});
            auto node = nodesJson.at(i).toObject();
            node.insert(QStringLiteral("skin"), skins.size());
            nodesJson[i] = node;
            skins.append(QJsonObject{{QStringLiteral("joints"), jointNodes},
                                     {QStringLiteral("inverseBindMatrices"), bind}});
        }

        QVector<float> normalValues;
        const QVariantList normals = part.value(QStringLiteral("normals")).toList();
        if (normals.size() == positions.size()) {
            normalValues.reserve(normals.size());
            for (const QVariant &v : normals)
                normalValues.push_back(float(v.toDouble()));
            const int normalAccessor = appendFloatAccessor(normalValues, 3, QStringLiteral("VEC3"), false);
            if (normalAccessor >= 0)
                attributes.insert(QStringLiteral("NORMAL"), normalAccessor);
        }

        QVector<float> uvValues;
        const QVariantList uvs = part.value(QStringLiteral("uvs")).toList();
        if (uvs.size() == vertexCount * 2) {
            uvValues.reserve(uvs.size());
            for (int i = 0; i < vertexCount; ++i) {
                uvValues.push_back(float(uvs[i * 2].toDouble()));
                uvValues.push_back(float(1.0 - uvs[i * 2 + 1].toDouble()));
            }
            const int uvAccessor = appendFloatAccessor(uvValues, 2, QStringLiteral("VEC2"), false);
            if (uvAccessor >= 0)
                attributes.insert(QStringLiteral("TEXCOORD_0"), uvAccessor);
        }

        const int indexAccessor = appendIndexAccessor(indexValues);
        if (indexAccessor < 0)
            continue;
        QJsonObject primitive;
        primitive.insert(QStringLiteral("attributes"), attributes);
        primitive.insert(QStringLiteral("indices"), indexAccessor);
        primitive.insert(QStringLiteral("mode"), 4);
        const QVariantMap material = part.value(QStringLiteral("material")).toMap();
        const int materialIndex = material.isEmpty() ? -1 : materialIndexFor(part, material);
        if (materialIndex >= 0)
            primitive.insert(QStringLiteral("material"), materialIndex);

        const QString partName = variantString(part.value(QStringLiteral("name")),
                                               QStringLiteral("Mesh"));
        QJsonObject mesh;
        mesh.insert(QStringLiteral("name"), partName);
        mesh.insert(QStringLiteral("primitives"), QJsonArray{primitive});
        meshesJson.append(mesh);

        QJsonObject node = hierarchical ? nodesJson.at(i).toObject() : QJsonObject();
        if (!hierarchical)
            node.insert(QStringLiteral("name"), partName);
        node.insert(QStringLiteral("mesh"), meshesJson.size() - 1);
        if (hierarchical)
            nodesJson[i] = node;
        else {
            sceneNodes.append(nodesJson.size());
            nodesJson.append(node);
        }
    }

    if (meshesJson.isEmpty() || (hierarchical && meshesJson.size() != meshCount)) {
        error = QStringLiteral("三角网格缺失或无效");
        return false;
    }

    QJsonArray animations;
    const QVariantList clips = parts.first().toMap().value(QStringLiteral("clips")).toList();
    for (const auto &entry : clips) {
        const QVariantMap clip = entry.toMap();
        const QVariantList tracks = clip.value(QStringLiteral("channels")).toList();
        QJsonArray channels, samplers;
        for (const auto &track : tracks) {
            const QVariantMap channel = track.toMap();
            const int node = channel.value(QStringLiteral("node"), -1).toInt();
            const QString path = channel.value(QStringLiteral("path")).toString();
            const QString interpolation = channel.value(QStringLiteral("interpolation")).toString();
            const bool rotation = path == QStringLiteral("rotation");
            const int width = rotation ? 4 : 3;
            const QVariantList timeList = channel.value(QStringLiteral("times")).toList();
            const QVariantList valueList = channel.value(QStringLiteral("values")).toList();
            if (node < 0 || node >= nodesJson.size() || timeList.isEmpty()
                || valueList.size() != timeList.size() * width
                || (!rotation && path != QStringLiteral("translation") && path != QStringLiteral("scale"))
                || (interpolation != QStringLiteral("LINEAR") && interpolation != QStringLiteral("STEP"))) {
                error = QStringLiteral("动画通道无效");
                return false;
            }
            QVector<float> times, values;
            times.reserve(timeList.size());
            values.reserve(valueList.size());
            for (const auto &time : timeList) {
                const float t = time.toFloat();
                if (t < 0 || (!times.isEmpty() && t <= times.last())) {
                    error = QStringLiteral("动画采样时间必须严格递增");
                    return false;
                }
                times.append(t);
            }
            for (const auto &value : valueList)
                values.append(value.toFloat());
            // Animation data uses generic buffer views without a GL vertex target.
            const int input = appendFloatAccessor(times, 1, QStringLiteral("SCALAR"), true, 0);
            const int output = appendFloatAccessor(values, width,
                rotation ? QStringLiteral("VEC4") : QStringLiteral("VEC3"), false, 0);
            if (input < 0 || output < 0) {
                error = QStringLiteral("动画采样值无效");
                return false;
            }
            const QJsonObject target{{QStringLiteral("node"), node}, {QStringLiteral("path"), path}};
            channels.append(QJsonObject{{QStringLiteral("sampler"), samplers.size()},
                                        {QStringLiteral("target"), target}});
            samplers.append(QJsonObject{{QStringLiteral("input"), input},
                                        {QStringLiteral("output"), output},
                                        {QStringLiteral("interpolation"), interpolation}});
        }
        if (!channels.isEmpty()) {
            animations.append(QJsonObject{
                {QStringLiteral("name"), clip.value(QStringLiteral("name")).toString()},
                {QStringLiteral("extras"), QJsonObject::fromVariantMap(clip.value(QStringLiteral("extras")).toMap())},
                {QStringLiteral("channels"), channels}, {QStringLiteral("samplers"), samplers}});
        }
    }

    QJsonObject root;
    if (!skins.isEmpty())
        root.insert(QStringLiteral("skins"), skins);
    if (!animations.isEmpty())
        root.insert(QStringLiteral("animations"), animations);
    root.insert(QStringLiteral("asset"), asset);
    QJsonArray scenes;
    QJsonObject scene;
    scene.insert(QStringLiteral("name"), QStringLiteral("Mimic Scene"));
    scene.insert(QStringLiteral("nodes"), sceneNodes);
    scenes.append(scene);
    root.insert(QStringLiteral("scene"), 0);
    root.insert(QStringLiteral("scenes"), scenes);
    root.insert(QStringLiteral("nodes"), nodesJson);
    root.insert(QStringLiteral("meshes"), meshesJson);
    root.insert(QStringLiteral("accessors"), accessors);
    root.insert(QStringLiteral("bufferViews"), bufferViews);
    QJsonObject bufferJson;
    bufferJson.insert(QStringLiteral("byteLength"), bin.size());
    root.insert(QStringLiteral("buffers"), QJsonArray{bufferJson});
    if (!materialsJson.isEmpty())
        root.insert(QStringLiteral("materials"), materialsJson);
    if (!imagesJson.isEmpty()) {
        root.insert(QStringLiteral("images"), imagesJson);
        root.insert(QStringLiteral("textures"), texturesJson);
        root.insert(QStringLiteral("samplers"), samplersJson);
    }

    QByteArray json = QJsonDocument(root).toJson(QJsonDocument::Compact);
    while (json.size() % 4 != 0)
        json.push_back(' ');
    while (bin.size() % 4 != 0)
        bin.push_back('\0');

    QByteArray glb;
    glb.reserve(12 + 8 + json.size() + 8 + bin.size());
    auto appendU32 = [&glb](quint32 value) {
        char bytes[4];
        qToLittleEndian<quint32>(value, reinterpret_cast<uchar *>(bytes));
        glb.append(bytes, 4);
    };
    appendU32(GlbMagic);
    appendU32(GlbVersion);
    appendU32(quint32(12 + 8 + json.size() + 8 + bin.size()));
    appendU32(quint32(json.size()));
    appendU32(ChunkJson);
    glb.append(json);
    appendU32(quint32(bin.size()));
    appendU32(ChunkBin);
    glb.append(bin);

    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        error = QStringLiteral("无法写入 GLB：%1").arg(file.errorString());
        return false;
    }
    if (file.write(glb) != glb.size() || !file.commit()) {
        error = QStringLiteral("保存 GLB 失败：%1").arg(file.errorString());
        return false;
    }
    return true;
}

} // namespace GlbBinary
