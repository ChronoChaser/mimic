#include "fbxbinary.h"

#include <QFile>
#include <QHash>
#include <QMatrix4x4>
#include <QQuaternion>
#include <QSet>
#include <QtEndian>
#include <QVector3D>

#include <zlib.h>

#include <cstring>
#include <algorithm>
#include <cmath>

namespace {

struct Node {
    QString name;
    QVariantList properties;
    QVector<Node> children;
};

struct Cursor {
    const QByteArray &data;
    qsizetype pos = 0;
    bool ok = true;

    explicit Cursor(const QByteArray &bytes) : data(bytes) {}

    bool require(qsizetype count)
    {
        if (!ok || count < 0 || pos + count > data.size()) {
            ok = false;
            return false;
        }
        return true;
    }
    quint8 u8()
    {
        if (!require(1))
            return 0;
        return quint8(data.at(pos++));
    }
    quint16 u16()
    {
        if (!require(2))
            return 0;
        const quint16 value = qFromLittleEndian<quint16>(
                    reinterpret_cast<const uchar *>(data.constData() + pos));
        pos += 2;
        return value;
    }
    quint32 u32()
    {
        if (!require(4))
            return 0;
        const quint32 value = qFromLittleEndian<quint32>(
                    reinterpret_cast<const uchar *>(data.constData() + pos));
        pos += 4;
        return value;
    }
    quint64 u64()
    {
        if (!require(8))
            return 0;
        const quint64 value = qFromLittleEndian<quint64>(
                    reinterpret_cast<const uchar *>(data.constData() + pos));
        pos += 8;
        return value;
    }
    qint32 i32() { return qint32(u32()); }
    qint16 i16() { return qint16(u16()); }
    qint64 i64() { return qint64(u64()); }
    float f32()
    {
        const quint32 bits = u32();
        float value;
        std::memcpy(&value, &bits, sizeof(value));
        return value;
    }
    double f64()
    {
        const quint64 bits = u64();
        double value;
        std::memcpy(&value, &bits, sizeof(value));
        return value;
    }
    QByteArray bytes(qsizetype count)
    {
        if (!require(count))
            return {};
        QByteArray result = data.mid(pos, count);
        pos += count;
        return result;
    }
};

struct ModelInfo {
    QString name;
    QString type = QStringLiteral("Mesh");
    QVector3D translation;
    QVector3D rotation;
    QVector3D scale = QVector3D(1, 1, 1);
    qint64 parent = 0;
};

struct DeformerInfo {
    QString type;
    QVariantList indexes;
    QVariantList weights;
};

struct MaterialInfo {
    QString name;
    QString color = QStringLiteral("#C48D68");
    double roughness = 0.55;
    double metalness = 0.0;
    double opacity = 1.0;
    double emissive = 0.0;
    QString emissiveColor = QStringLiteral("#000000");
    QString texturePath;
};

struct ParseContext {
    int version = 0;
    int wordSize = 4;
    QHash<qint64, ModelInfo> models;
    QHash<qint64, qint64> geometryToModel;
    QHash<qint64, QMatrix4x4> modelMatrices;
    QHash<qint64, bool> geometryIds;
    QHash<qint64, MaterialInfo> materials;
    QHash<qint64, DeformerInfo> deformers;
    QHash<qint64, qint64> skinToGeometry;
    QHash<qint64, qint64> clusterToSkin;
    QHash<qint64, qint64> boneToCluster;
    QHash<QString, MaterialInfo> oldMaterials;
    QHash<QString, QStringList> oldNodeMaterials;
    QHash<qint64, QString> texturePaths;
    QHash<qint64, QString> videoPaths;
    QHash<qint64, QVector<qint64>> nodeMaterials;
    QHash<qint64, qint64> textureToMaterial;
    QHash<qint64, qint64> videoToTexture;
};

bool parseArray(Cursor &cursor, char type, QVariantList &result)
{
    const quint32 length = cursor.u32();
    const quint32 encoding = cursor.u32();
    const quint32 compressedLength = cursor.u32();
    if (!cursor.ok)
        return false;
    int elementSize = 4;
    if (type == 'd' || type == 'l')
        elementSize = 8;
    else if (type == 'b')
        elementSize = 1;
    const quint64 expected = quint64(length) * quint64(elementSize);
    if (expected > quint64(1u << 30))
        return false;

    QByteArray raw;
    if (encoding == 1) {
        if (compressedLength == 0 || compressedLength > quint32(cursor.data.size()))
            return false;
        const QByteArray compressed = cursor.bytes(qsizetype(compressedLength));
        if (!cursor.ok)
            return false;
        raw.resize(qsizetype(expected));
        uLongf outLength = uLongf(expected);
        const int zr = uncompress(reinterpret_cast<Bytef *>(raw.data()), &outLength,
                                  reinterpret_cast<const Bytef *>(compressed.constData()),
                                  uLong(compressed.size()));
        if (zr != Z_OK || quint64(outLength) != expected)
            return false;
    } else if (encoding == 0) {
        raw = cursor.bytes(qsizetype(expected));
        if (!cursor.ok)
            return false;
    } else {
        return false;
    }

    result.reserve(int(length));
    const uchar *p = reinterpret_cast<const uchar *>(raw.constData());
    for (quint32 i = 0; i < length; ++i) {
        if (type == 'f') {
            const quint32 bits = qFromLittleEndian<quint32>(p + i * 4);
            float value;
            std::memcpy(&value, &bits, sizeof(value));
            result.push_back(double(value));
        } else if (type == 'd') {
            result.push_back(qFromLittleEndian<double>(p + i * 8));
        } else if (type == 'i') {
            result.push_back(qFromLittleEndian<qint32>(p + i * 4));
        } else if (type == 'l') {
            result.push_back(qFromLittleEndian<qint64>(p + i * 8));
        } else if (type == 'b') {
            result.push_back(p[i] != 0);
        }
    }
    return true;
}

bool parseProperty(Cursor &cursor, QVariant &value)
{
    const char type = char(cursor.u8());
    if (!cursor.ok)
        return false;
    switch (type) {
    case 'Y': value = int(cursor.i16()); return cursor.ok;
    case 'C': value = cursor.u8() != 0; return cursor.ok;
    case 'I': value = cursor.i32(); return cursor.ok;
    case 'F': value = double(cursor.f32()); return cursor.ok;
    case 'D': value = cursor.f64(); return cursor.ok;
    case 'L': value = qlonglong(cursor.i64()); return cursor.ok;
    case 'S': {
        const quint32 length = cursor.u32();
        const QByteArray bytes = cursor.bytes(qsizetype(length));
        if (!cursor.ok)
            return false;
        value = QString::fromUtf8(bytes);
        return true;
    }
    case 'R': {
        const quint32 length = cursor.u32();
        value = cursor.bytes(qsizetype(length));
        return cursor.ok;
    }
    case 'f':
    case 'd':
    case 'i':
    case 'l':
    case 'b': {
        QVariantList array;
        if (!parseArray(cursor, type, array))
            return false;
        value = array;
        return true;
    }
    default:
        return false;
    }
}

bool parseNode(Cursor &cursor, ParseContext &context, Node &node, int depth = 0)
{
    if (depth > 64)
        return false;
    const qsizetype start = cursor.pos;
    quint64 endOffset = 0;
    quint64 propertyCount = 0;
    quint64 propertyListLength = 0;
    if (context.wordSize == 8) {
        endOffset = cursor.u64();
        propertyCount = cursor.u64();
        propertyListLength = cursor.u64();
    } else {
        endOffset = cursor.u32();
        propertyCount = cursor.u32();
        propertyListLength = cursor.u32();
    }
    const quint8 nameLength = cursor.u8();
    if (!cursor.ok)
        return false;
    if (endOffset == 0 && propertyCount == 0 && propertyListLength == 0
            && nameLength == 0) {
        // Null record.
        cursor.pos = start + (context.wordSize == 8 ? 25 : 13);
        return false;
    }
    if (endOffset > quint64(cursor.data.size()) || endOffset <= quint64(start)
            || propertyCount > 1000000 || propertyListLength > 1024ull * 1024ull * 128ull)
        return false;
    const QByteArray nameBytes = cursor.bytes(nameLength);
    if (!cursor.ok)
        return false;
    node.name = QString::fromUtf8(nameBytes);
    const qsizetype propertiesStart = cursor.pos;
    for (quint64 i = 0; i < propertyCount; ++i) {
        QVariant value;
        if (!parseProperty(cursor, value))
            return false;
        node.properties.push_back(value);
    }
    const qsizetype propertiesEnd = propertiesStart + qsizetype(propertyListLength);
    if (propertiesEnd > cursor.data.size() || cursor.pos > propertiesEnd)
        return false;
    cursor.pos = propertiesEnd;

    while (quint64(cursor.pos) < endOffset) {
        Node child;
        const qsizetype before = cursor.pos;
        if (!parseNode(cursor, context, child, depth + 1))
            break;
        if (cursor.pos <= before)
            return false;
        node.children.push_back(child);
    }
    cursor.pos = qsizetype(endOffset);
    return cursor.ok;
}

const Node *childNamed(const Node &parent, const QString &name)
{
    for (const Node &child : parent.children) {
        if (child.name == name)
            return &child;
    }
    return nullptr;
}

bool numericArrayProperty(const Node &node, QVariantList &out)
{
    if (node.properties.isEmpty())
        return false;
    if (node.properties.first().typeId() == QMetaType::QVariantList) {
        out = node.properties.first().toList();
        return true;
    }
    out.clear();
    for (const QVariant &value : node.properties) {
        const int type = value.typeId();
        if (type == QMetaType::Double || type == QMetaType::Float
                || type == QMetaType::Int || type == QMetaType::LongLong
                || type == QMetaType::UInt || type == QMetaType::ULongLong
                || type == QMetaType::Short || type == QMetaType::UShort) {
            out.push_back(value);
        } else {
            return false;
        }
    }
    return !out.isEmpty();
}

QVector3D vectorAt(const QVariantList &values, int from)
{
    if (values.size() < from + 3)
        return QVector3D();
    return QVector3D(float(values[from].toDouble()), float(values[from + 1].toDouble()),
                     float(values[from + 2].toDouble()));
}

QString sanitizedName(const QString &raw, const QString &fallback)
{
    // FBX 6 names may include a NUL terminator (and the parser can retain
    // bytes after it in malformed files); FBX 7 names may contain invalid
    // UTF-8 in synthetic/fuzzed data. Keep the printable prefix.
    QString result;
    bool invalid = false;
    for (QChar ch : raw) {
        if (ch.unicode() == 0 || ch.unicode() < 0x20)
            break;
        if (ch == QChar::ReplacementCharacter) {
            invalid = true;
            break;
        }
        if (ch.isPrint()) {
            result.append(ch);
            if (result.size() >= 160)
                break;
        }
    }
    result = result.trimmed();
    return (invalid || result.isEmpty()) ? fallback : result;
}

void applyModelProperty(ModelInfo &info, const Node &p, int valueStart)
{
    if (p.properties.size() < valueStart + 3)
        return;
    const QString key = p.properties[0].toString();
    if (key == QStringLiteral("Lcl Translation"))
        info.translation = vectorAt(p.properties, valueStart);
    else if (key == QStringLiteral("Lcl Rotation"))
        info.rotation = vectorAt(p.properties, valueStart);
    else if (key == QStringLiteral("Lcl Scaling"))
        info.scale = vectorAt(p.properties, valueStart);
}

ModelInfo readModelInfo(const Node &model)
{
    ModelInfo info;
    if (model.properties.size() >= 3
            && model.properties[0].typeId() != QMetaType::QString) {
        info.name = sanitizedName(model.properties[1].toString(), QStringLiteral("FBX Model"));
    } else if (model.properties.size() >= 1) {
        info.name = sanitizedName(model.properties[0].toString(), QStringLiteral("FBX Model"));
    }
    if (model.properties.size() >= 3
            && model.properties[2].typeId() == QMetaType::QString) {
        const QString type = model.properties[2].toString();
        if (!type.isEmpty())
            info.type = type;
    }
    if (const Node *props = childNamed(model, QStringLiteral("Properties70"))) {
        for (const Node &p : props->children) {
            if (p.name == QStringLiteral("P"))
                applyModelProperty(info, p, 4);
        }
    }
    if (const Node *props = childNamed(model, QStringLiteral("Properties60"))) {
        for (const Node &p : props->children) {
            if (p.name == QStringLiteral("Property"))
                applyModelProperty(info, p, 3);
        }
    }
    return info;
}

QString stringChild(const Node &node, const QStringList &names)
{
    for (const Node &child : node.children) {
        if (!names.contains(child.name) || child.properties.isEmpty())
            continue;
        if (child.properties.first().typeId() == QMetaType::QString) {
            const QString value = child.properties.first().toString().trimmed();
            if (!value.isEmpty())
                return value;
        }
    }
    return QString();
}

QString colorHex(const QVariantList &values, int from)
{
    if (values.size() < from + 3)
        return QStringLiteral("#C48D68");
    auto channel = [](const QVariant &value) {
        return qBound(0, qRound(value.toDouble() * 255.0), 255);
    };
    const int r = channel(values[from]);
    const int g = channel(values[from + 1]);
    const int b = channel(values[from + 2]);
    return QStringLiteral("#%1%2%3")
        .arg(r, 2, 16, QLatin1Char('0'))
        .arg(g, 2, 16, QLatin1Char('0'))
        .arg(b, 2, 16, QLatin1Char('0'))
        .toUpper();
}

QString stripObjectPrefix(QString name, const QString &prefix)
{
    if (name.startsWith(prefix))
        name = name.mid(prefix.size());
    return name;
}

void applyMaterialProperty(MaterialInfo &info, const Node &p, int valueStart)
{
    if (p.properties.size() < valueStart + 1)
        return;
    const QString key = p.properties[0].toString();
    if (key == QStringLiteral("DiffuseColor")) {
        info.color = colorHex(p.properties, valueStart);
    } else if (key == QStringLiteral("TransparencyFactor")) {
        info.opacity = qBound(0.02, 1.0 - p.properties[valueStart].toDouble(), 1.0);
    } else if (key == QStringLiteral("Opacity")) {
        info.opacity = qBound(0.02, p.properties[valueStart].toDouble(), 1.0);
    } else if (key == QStringLiteral("Shininess")
               || key == QStringLiteral("ShininessExponent")) {
        info.roughness = qBound(0.02, 1.0 - p.properties[valueStart].toDouble() / 100.0, 1.0);
    } else if (key == QStringLiteral("EmissiveColor")) {
        info.emissiveColor = colorHex(p.properties, valueStart);
        info.emissive = 0.35;
    }
}

MaterialInfo readMaterial(const Node &node)
{
    MaterialInfo info;
    if (node.properties.size() >= 2
            && node.properties[0].typeId() != QMetaType::QString) {
        info.name = sanitizedName(stripObjectPrefix(node.properties[1].toString(),
                                                     QStringLiteral("Material::")),
                                  QStringLiteral("FBX Material"));
        if (const Node *props = childNamed(node, QStringLiteral("Properties70"))) {
            for (const Node &p : props->children) {
                if (p.name == QStringLiteral("P"))
                    applyMaterialProperty(info, p, 4);
            }
        }
        if (const Node *props = childNamed(node, QStringLiteral("Properties60"))) {
            for (const Node &p : props->children) {
                if (p.name == QStringLiteral("Property"))
                    applyMaterialProperty(info, p, 3);
            }
        }
    } else {
        info.name = sanitizedName(node.properties.isEmpty() ? QString()
                                                            : node.properties[0].toString(),
                                  QStringLiteral("FBX Material"));
        if (const Node *props = childNamed(node, QStringLiteral("Properties60"))) {
            for (const Node &p : props->children) {
                if (p.name == QStringLiteral("Property"))
                    applyMaterialProperty(info, p, 3);
            }
        }
    }
    return info;
}

QString filenameForNode(const Node &node)
{
    QString path = stringChild(node, {QStringLiteral("FileName"),
                                      QStringLiteral("RelativeFilename"),
                                      QStringLiteral("Filename")});
    if (path.isEmpty() && node.properties.size() >= 2
            && node.properties.last().typeId() == QMetaType::QString)
        path = node.properties.last().toString();
    return path;
}

QMatrix4x4 localMatrix(const ModelInfo &model)
{
    QMatrix4x4 matrix;
    matrix.translate(model.translation);
    // Mimic and its QML node hierarchy use R = Rz * Ry * Rx. FBX's
    // eEulerXYZ for this asset must use the same composition; building
    // Rx * Ry * Rz here made binary FBX bones diverge from the mesh/node
    // transforms (visible as A-pose arms on a T-pose mesh).
    matrix.rotate(model.rotation.z(), 0, 0, 1);
    matrix.rotate(model.rotation.y(), 0, 1, 0);
    matrix.rotate(model.rotation.x(), 1, 0, 0);
    matrix.scale(model.scale);
    return matrix;
}

QMatrix4x4 modelMatrix(ParseContext &context, qint64 id, int depth = 0)
{
    if (id == 0)
        return QMatrix4x4();
    auto cached = context.modelMatrices.constFind(id);
    if (cached != context.modelMatrices.constEnd())
        return *cached;
    if (depth > 64 || !context.models.contains(id))
        return QMatrix4x4();
    const ModelInfo &model = context.models[id];
    QMatrix4x4 matrix = localMatrix(model);
    if (model.parent != 0 && model.parent != id)
        matrix = modelMatrix(context, model.parent, depth + 1) * matrix;
    context.modelMatrices.insert(id, matrix);
    return matrix;
}

void parseObjects(const QVector<Node> &roots, ParseContext &context)
{
    for (const Node &root : roots) {
        if (root.name != QStringLiteral("Objects"))
            continue;
        for (const Node &object : root.children) {
            if (object.name == QStringLiteral("Model") && object.properties.size() >= 2
                    && object.properties[0].typeId() != QMetaType::QString) {
                const qint64 id = object.properties[0].toLongLong();
                context.models.insert(id, readModelInfo(object));
            } else if (object.name == QStringLiteral("Geometry")
                       && object.properties.size() >= 1
                       && object.properties[0].typeId() != QMetaType::QString) {
                context.geometryIds.insert(object.properties[0].toLongLong(), true);
            } else if (object.name == QStringLiteral("Deformer")
                       && object.properties.size() >= 2
                       && object.properties[0].typeId() != QMetaType::QString) {
                DeformerInfo info;
                info.type = object.properties.size() >= 3
                            ? object.properties[2].toString() : QString();
                if (const Node *indexes = childNamed(object, QStringLiteral("Indexes")))
                    numericArrayProperty(*indexes, info.indexes);
                if (const Node *weights = childNamed(object, QStringLiteral("Weights")))
                    numericArrayProperty(*weights, info.weights);
                context.deformers.insert(object.properties[0].toLongLong(), info);
            } else if (object.name == QStringLiteral("Material")) {
                if (object.properties.size() >= 2
                        && object.properties[0].typeId() != QMetaType::QString) {
                    context.materials.insert(object.properties[0].toLongLong(),
                                             readMaterial(object));
                } else if (!object.properties.isEmpty()) {
                    const MaterialInfo info = readMaterial(object);
                    context.oldMaterials.insert(info.name, info);
                }
            } else if (object.name == QStringLiteral("Texture")
                       && object.properties.size() >= 1
                       && object.properties[0].typeId() != QMetaType::QString) {
                context.texturePaths.insert(object.properties[0].toLongLong(),
                                            filenameForNode(object));
            } else if (object.name == QStringLiteral("Video")
                       && object.properties.size() >= 1
                       && object.properties[0].typeId() != QMetaType::QString) {
                context.videoPaths.insert(object.properties[0].toLongLong(),
                                          filenameForNode(object));
            }
        }
    }
    for (const Node &root : roots) {
        if (root.name != QStringLiteral("Connections"))
            continue;
        for (const Node &connection : root.children) {
            if ((connection.name != QStringLiteral("C")
                 && connection.name != QStringLiteral("Connect"))
                    || connection.properties.size() < 3)
                continue;
            if (connection.properties[1].typeId() == QMetaType::QString
                    && connection.properties[2].typeId() == QMetaType::QString) {
                const QString childName = sanitizedName(connection.properties[1].toString(),
                                                        QString());
                const QString parentName = sanitizedName(connection.properties[2].toString(),
                                                         QString());
                if (context.oldMaterials.contains(childName))
                    context.oldNodeMaterials[parentName].push_back(childName);
                continue;
            }
            const qint64 child = connection.properties[1].toLongLong();
            const qint64 parent = connection.properties[2].toLongLong();
            if (context.models.contains(child)
                    && (parent == 0 || context.models.contains(parent))) {
                ModelInfo &model = context.models[child];
                model.parent = parent;
            } else if (context.geometryIds.contains(child)
                       && context.models.contains(parent)) {
                context.geometryToModel.insert(child, parent);
            } else if (context.deformers.contains(child)
                       && context.geometryIds.contains(parent)) {
                context.skinToGeometry.insert(parent, child);
            } else if (context.deformers.contains(child)
                       && context.deformers.contains(parent)) {
                context.clusterToSkin.insert(child, parent);
            } else if (context.models.contains(child)
                       && context.deformers.contains(parent)) {
                context.boneToCluster.insert(child, parent);
            } else if (context.materials.contains(child)
                       && (context.models.contains(parent)
                           || context.geometryIds.contains(parent))) {
                context.nodeMaterials[parent].push_back(child);
            } else if (context.texturePaths.contains(child)
                       && context.materials.contains(parent)) {
                context.textureToMaterial.insert(child, parent);
            } else if (context.videoPaths.contains(child)
                       && context.texturePaths.contains(parent)) {
                context.videoToTexture.insert(child, parent);
            }
        }
    }
    // Video -> Texture -> Material; use the video filename when the texture
    // node itself has no FileName.
    for (auto it = context.videoToTexture.constBegin();
         it != context.videoToTexture.constEnd(); ++it) {
        if (context.texturePaths.value(it.value()).isEmpty())
            context.texturePaths[it.value()] = context.videoPaths.value(it.key());
    }
    for (auto it = context.textureToMaterial.constBegin();
         it != context.textureToMaterial.constEnd(); ++it) {
        if (!context.materials.contains(it.value()))
            continue;
        MaterialInfo &material = context.materials[it.value()];
        if (material.texturePath.isEmpty())
            material.texturePath = context.texturePaths.value(it.key());
    }
}

struct FbxFace {
    QVector<int> vertices;
    QVector<QPair<double, double>> uvs;
    bool hasUV = false;
    int materialIndex = 0;
};

struct UVLayer {
    QVariantList uvs;
    QVariantList indices;
    QString mapping;
    QString reference;
};

struct MaterialLayer {
    QVariantList indices;
    QString mapping;
};

bool readUVLayer(const Node &geometry, UVLayer &layer)
{
    for (const Node &child : geometry.children) {
        if (child.name != QStringLiteral("LayerElementUV"))
            continue;
        const Node *uvNode = childNamed(child, QStringLiteral("UV"));
        if (!uvNode)
            continue;
        QVariantList uvs;
        if (!numericArrayProperty(*uvNode, uvs) || uvs.size() < 2)
            continue;
        layer.uvs = uvs;
        if (const Node *indexNode = childNamed(child, QStringLiteral("UVIndex")))
            numericArrayProperty(*indexNode, layer.indices);
        layer.mapping = stringChild(child, {QStringLiteral("MappingInformationType")});
        layer.reference = stringChild(child, {QStringLiteral("ReferenceInformationType")});
        return true;
    }
    return false;
}

bool readMaterialLayer(const Node &geometry, MaterialLayer &layer)
{
    for (const Node &child : geometry.children) {
        if (child.name != QStringLiteral("LayerElementMaterial"))
            continue;
        const Node *materialNode = childNamed(child, QStringLiteral("Materials"));
        if (!materialNode)
            continue;
        if (!numericArrayProperty(*materialNode, layer.indices))
            continue;
        layer.mapping = stringChild(child, {QStringLiteral("MappingInformationType")});
        return true;
    }
    return false;
}

void applyUVs(const UVLayer &layer, QVector<FbxFace> &faces)
{
    const int uvCount = layer.uvs.size() / 2;
    if (uvCount <= 0)
        return;
    const QString mapping = layer.mapping.isEmpty()
                            ? QStringLiteral("ByPolygonVertex") : layer.mapping;
    const bool byPolygonVertex = mapping == QStringLiteral("ByPolygonVertex");
    const bool byVertex = mapping == QStringLiteral("ByVertice")
                          || mapping == QStringLiteral("ByVertex");
    const bool byPolygon = mapping == QStringLiteral("ByPolygon");
    const bool allSame = mapping == QStringLiteral("AllSame");
    if (!byPolygonVertex && !byVertex && !byPolygon && !allSame)
        return;

    int corner = 0;
    for (int f = 0; f < faces.size(); ++f) {
        FbxFace &face = faces[f];
        face.uvs.reserve(face.vertices.size());
        for (int c = 0; c < face.vertices.size(); ++c, ++corner) {
            int index = 0;
            if (byPolygonVertex)
                index = corner;
            else if (byVertex)
                index = face.vertices[c];
            else if (byPolygon)
                index = f;
            if (!layer.indices.isEmpty()) {
                const int sourceIndex = (byVertex && layer.indices.size() > face.vertices[c])
                                        ? face.vertices[c]
                                        : (byPolygonVertex ? corner : (byPolygon ? f : 0));
                if (sourceIndex >= 0 && sourceIndex < layer.indices.size())
                    index = layer.indices[sourceIndex].toInt();
            }
            // Fuzzed/unsafe FBX files can contain invalid UV indices. Keep
            // the face textured with a neutral coordinate instead of
            // discarding the whole UV layer.
            if (index < 0 || index >= uvCount)
                index = 0;
            face.uvs.push_back({layer.uvs[index * 2].toDouble(),
                               layer.uvs[index * 2 + 1].toDouble()});
        }
        face.hasUV = true;
    }
}

void applyMaterials(const MaterialLayer &layer, QVector<FbxFace> &faces)
{
    if (layer.indices.isEmpty())
        return;
    const QString mapping = layer.mapping.isEmpty()
                            ? QStringLiteral("AllSame") : layer.mapping;
    if (mapping == QStringLiteral("ByPolygon")) {
        for (int f = 0; f < faces.size(); ++f)
            faces[f].materialIndex = f < layer.indices.size()
                                     ? layer.indices[f].toInt() : 0;
    } else if (mapping == QStringLiteral("AllSame")) {
        const int index = layer.indices.first().toInt();
        for (FbxFace &face : faces)
            face.materialIndex = index;
    }
}

QVariantMap skinForGeometry(ParseContext &context, qint64 geometryId, int vertexCount)
{
    QVariantMap result;
    const qint64 skinId = context.skinToGeometry.value(geometryId, 0);
    if (skinId == 0 || vertexCount <= 0)
        return result;

    QHash<qint64, qint64> clusterBone;
    for (auto it = context.boneToCluster.constBegin();
         it != context.boneToCluster.constEnd(); ++it) {
        clusterBone.insert(it.value(), it.key());
    }

    constexpr int MaxInfluences = 4;
    QVector<QHash<qint64, double>> influences(vertexCount);
    for (auto it = context.clusterToSkin.constBegin();
         it != context.clusterToSkin.constEnd(); ++it) {
        if (it.value() != skinId)
            continue;
        const qint64 boneId = clusterBone.value(it.key(), 0);
        if (boneId == 0 || !context.deformers.contains(it.key()))
            continue;
        const DeformerInfo &cluster = context.deformers.value(it.key());
        const int count = qMin(cluster.indexes.size(), cluster.weights.size());
        for (int i = 0; i < count; ++i) {
            const int vertex = cluster.indexes[i].toInt();
            const double weight = cluster.weights[i].toDouble();
            if (vertex < 0 || vertex >= vertexCount || weight <= 0.0)
                continue;
            influences[vertex][boneId] += weight;
        }
    }

    QVector<qint64> boneOrder;
    QHash<qint64, int> boneSlot;
    for (int v = 0; v < vertexCount; ++v) {
        for (auto it = influences[v].constBegin(); it != influences[v].constEnd(); ++it) {
            if (!boneSlot.contains(it.key())) {
                boneSlot.insert(it.key(), boneOrder.size());
                boneOrder.push_back(it.key());
            }
        }
    }
    if (boneOrder.isEmpty())
        return result;

    QVariantList boneNodeIds;
    for (qint64 boneId : boneOrder)
        boneNodeIds.push_back(QStringLiteral("fbx-bone-%1").arg(boneId));

    QVariantList indices;
    QVariantList weights;
    indices.reserve(vertexCount * MaxInfluences);
    weights.reserve(vertexCount * MaxInfluences);
    for (int v = 0; v < vertexCount; ++v) {
        QVector<QPair<double, qint64>> sorted;
        double total = 0.0;
        for (auto it = influences[v].constBegin(); it != influences[v].constEnd(); ++it) {
            if (it.value() <= 0.0)
                continue;
            sorted.push_back({it.value(), it.key()});
            total += it.value();
        }
        std::sort(sorted.begin(), sorted.end(), [](const auto &a, const auto &b) {
            return a.first > b.first;
        });
        for (int k = 0; k < MaxInfluences; ++k) {
            if (k < sorted.size() && total > 1e-9) {
                indices.push_back(boneSlot.value(sorted[k].second));
                weights.push_back(sorted[k].first / total);
            } else {
                indices.push_back(0);
                weights.push_back(0.0);
            }
        }
    }
    result.insert(QStringLiteral("boneNodeIds"), boneNodeIds);
    result.insert(QStringLiteral("indices"), indices);
    result.insert(QStringLiteral("weights"), weights);
    result.insert(QStringLiteral("maxInfluences"), MaxInfluences);
    return result;
}

QVariantList geometryParts(const QVector<Node> &roots, ParseContext &context, QString &error)
{
    QVariantList parts;
    int partNumber = 0;

    auto appendGeometry = [&](const Node &geometry, const QMatrix4x4 &transform,
                              const QString &rawName, QVector<MaterialInfo> materialList,
                              qint64 modelId) {
        const Node *verticesNode = childNamed(geometry, QStringLiteral("Vertices"));
        const Node *indicesNode = childNamed(geometry, QStringLiteral("PolygonVertexIndex"));
        if (!verticesNode || !indicesNode)
            return false;
        QVariantList vertices;
        QVariantList sourceIndices;
        if (!numericArrayProperty(*verticesNode, vertices)
                || !numericArrayProperty(*indicesNode, sourceIndices))
            return false;
        if (vertices.size() < 3 || vertices.size() % 3 != 0 || sourceIndices.size() < 3)
            return false;

        // Geometry stays in the model's local space when a node is exported;
        // QML builds the hierarchy and applies the node transform. Legacy
        // FBX 6.x models without numeric Model IDs have no node to attach to,
        // so keep their baked transform.
        QVariantList positions;
        if (modelId == 0) {
            positions.reserve(vertices.size());
            for (int i = 0; i + 2 < vertices.size(); i += 3) {
                const QVector3D v = transform.map(QVector3D(float(vertices[i].toDouble()),
                                                            float(vertices[i + 1].toDouble()),
                                                            float(vertices[i + 2].toDouble())));
                positions.push_back(double(v.x()));
                positions.push_back(double(v.y()));
                positions.push_back(double(v.z()));
            }
        } else {
            positions = vertices;
        }

        QVector<FbxFace> faces;
        FbxFace current;
        for (const QVariant &value : sourceIndices) {
            const int index = value.toInt();
            if (index < 0) {
                current.vertices.push_back(-index - 1);
                if (current.vertices.size() >= 3)
                    faces.push_back(current);
                current = FbxFace();
            } else {
                current.vertices.push_back(index);
            }
        }

        UVLayer uvLayer;
        if (readUVLayer(geometry, uvLayer))
            applyUVs(uvLayer, faces);
        MaterialLayer materialLayer;
        if (readMaterialLayer(geometry, materialLayer))
            applyMaterials(materialLayer, faces);

        const qint64 sourceGeometryId = geometry.properties.size() >= 1
                && geometry.properties[0].typeId() != QMetaType::QString
                ? geometry.properties[0].toLongLong() : 0;
        const QVariantMap geometrySkin = skinForGeometry(context, sourceGeometryId,
                                                         vertices.size() / 3);

        QMap<int, QVector<int>> groups;
        for (int f = 0; f < faces.size(); ++f)
            groups[faces[f].materialIndex].push_back(f);

        for (auto it = groups.constBegin(); it != groups.constEnd(); ++it) {
            const int materialIndex = it.key();
            const bool hasMaterial = !materialList.isEmpty();
            const MaterialInfo material = hasMaterial
                ? (materialIndex >= 0 && materialIndex < materialList.size()
                   ? materialList[materialIndex] : materialList.first())
                : MaterialInfo();
            QString name = sanitizedName(rawName, QStringLiteral("FBX Mesh %1").arg(partNumber + 1));
            if (groups.size() > 1 && hasMaterial && !material.name.isEmpty())
                name += QStringLiteral(" · ") + material.name;

            QVariantList outIndices;
            QVariantList outFaceUVs;
            bool hasUVs = true;
            for (int groupIndex = 0; groupIndex < it.value().size(); ++groupIndex) {
                const FbxFace &face = faces[it.value()[groupIndex]];
                for (int c = 0; c < face.vertices.size(); ++c) {
                    const int index = face.vertices[c];
                    outIndices.push_back(c + 1 == face.vertices.size() ? -index - 1 : index);
                }
                if (face.hasUV) {
                    QVariantList uvs;
                    for (const auto &uv : face.uvs) {
                        QVariantList pair;
                        pair.push_back(uv.first);
                        pair.push_back(uv.second);
                        uvs.push_back(pair);
                    }
                    outFaceUVs.push_back(uvs);
                } else {
                    hasUVs = false;
                }
            }

            QVariantMap part;
            part.insert(QStringLiteral("name"), name);
            if (modelId != 0)
                part.insert(QStringLiteral("nodeId"), QStringLiteral("fbx-node-%1").arg(modelId));
            part.insert(QStringLiteral("positions"), positions);
            part.insert(QStringLiteral("indices"), outIndices);
            if (hasUVs && !faces.isEmpty())
                part.insert(QStringLiteral("faceUVs"), outFaceUVs);
            if (!geometrySkin.isEmpty())
                part.insert(QStringLiteral("skin"), geometrySkin);
            if (hasMaterial) {
                QVariantMap payload;
                payload.insert(QStringLiteral("color"), material.color);
                payload.insert(QStringLiteral("roughness"), material.roughness);
                payload.insert(QStringLiteral("metalness"), material.metalness);
                payload.insert(QStringLiteral("opacity"), material.opacity);
                payload.insert(QStringLiteral("emissive"), material.emissive);
                payload.insert(QStringLiteral("emissiveColor"), material.emissiveColor);
                payload.insert(QStringLiteral("texturePath"), material.texturePath);
                payload.insert(QStringLiteral("preset"), QString());
                part.insert(QStringLiteral("material"), payload);
                part.insert(QStringLiteral("materialName"), material.name);
            }
            parts.push_back(part);
            ++partNumber;
        }
        return true;
    };

    for (const Node &root : roots) {
        if (root.name != QStringLiteral("Objects"))
            continue;
        for (const Node &object : root.children) {
            if (object.name == QStringLiteral("Geometry") && object.properties.size() >= 3
                    && object.properties[2].toString() == QStringLiteral("Mesh")) {
                QString name = object.properties[1].toString();
                if (name.startsWith(QStringLiteral("Geometry::")))
                    name = name.mid(10);
                const qint64 geometryId = object.properties[0].toLongLong();
                qint64 modelId = 0;
                QMatrix4x4 transform;
                if (context.geometryToModel.contains(geometryId)) {
                    modelId = context.geometryToModel.value(geometryId);
                    transform = modelMatrix(context, modelId);
                    if (context.models.contains(modelId))
                        name = context.models[modelId].name;
                }
                QVector<MaterialInfo> materialsForGeometry;
                QVector<qint64> materialIds;
                if (modelId != 0 && context.nodeMaterials.contains(modelId))
                    materialIds = context.nodeMaterials.value(modelId);
                else if (geometryId != 0 && context.nodeMaterials.contains(geometryId))
                    materialIds = context.nodeMaterials.value(geometryId);
                for (qint64 id : materialIds)
                    materialsForGeometry.push_back(context.materials.value(id));
                appendGeometry(object, transform, name, materialsForGeometry, modelId);
            } else if (object.name == QStringLiteral("Model")) {
                const Node *verticesNode = childNamed(object, QStringLiteral("Vertices"));
                const Node *indicesNode = childNamed(object, QStringLiteral("PolygonVertexIndex"));
                if (!verticesNode || !indicesNode)
                    continue;
                const ModelInfo info = readModelInfo(object);
                QVector<MaterialInfo> materialsForModel;
                const QStringList names = context.oldNodeMaterials.value(info.name);
                for (const QString &materialName : names)
                    materialsForModel.push_back(context.oldMaterials.value(materialName));
                appendGeometry(object, localMatrix(info), info.name, materialsForModel,
                               object.properties[0].toLongLong());
            }
        }
    }
    if (parts.isEmpty())
        error = QStringLiteral("FBX 中没有可导入的网格");
    return parts;
}

bool isBoneType(const QString &type)
{
    return type.compare(QStringLiteral("LimbNode"), Qt::CaseInsensitive) == 0
           || type.compare(QStringLiteral("Limb"), Qt::CaseInsensitive) == 0;
}

QString fbxNodeId(qint64 id)
{
    return QStringLiteral("fbx-node-%1").arg(id);
}

QString fbxBoneId(qint64 id)
{
    return QStringLiteral("fbx-bone-%1").arg(id);
}

QVariantList modelNodes(const ParseContext &context)
{
    QVariantList nodes;
    for (auto it = context.models.constBegin(); it != context.models.constEnd(); ++it) {
        const ModelInfo &model = it.value();
        QVariantMap node;
        node.insert(QStringLiteral("id"), fbxNodeId(it.key()));
        node.insert(QStringLiteral("name"), model.name);
        node.insert(QStringLiteral("type"), model.type);
        node.insert(QStringLiteral("parentId"),
                    model.parent != 0 && context.models.contains(model.parent)
                    ? fbxNodeId(model.parent) : QString());
        node.insert(QStringLiteral("position"), QVariantList{
                        double(model.translation.x()), double(model.translation.y()),
                        double(model.translation.z())});
        node.insert(QStringLiteral("rotation"), QVariantList{
                        double(model.rotation.x()), double(model.rotation.y()),
                        double(model.rotation.z())});
        node.insert(QStringLiteral("scale"), QVariantList{
                        double(model.scale.x()), double(model.scale.y()),
                        double(model.scale.z())});
        nodes.push_back(node);
    }
    return nodes;
}

QVariantList modelBones(ParseContext &context)
{
    QVariantList bones;
    QSet<qint64> skinBones;
    for (auto it = context.boneToCluster.constBegin();
         it != context.boneToCluster.constEnd(); ++it)
        skinBones.insert(it.key());
    for (auto it = context.models.constBegin(); it != context.models.constEnd(); ++it) {
        if (!isBoneType(it.value().type) && !skinBones.contains(it.key()))
            continue;
        const qint64 id = it.key();
        const QMatrix4x4 matrix = modelMatrix(context, id);
        const QVector3D head = matrix.column(3).toVector3D();
        QQuaternion worldRotation = QQuaternion::fromRotationMatrix(matrix.normalMatrix());
        if (!std::isfinite(worldRotation.scalar()))
            worldRotation = QQuaternion();
        worldRotation.normalize();

        qint64 parentBone = 0;
        qint64 parent = it.value().parent;
        int guard = 0;
        while (parent != 0 && guard++ < 128) {
            auto parentIt = context.models.constFind(parent);
            if (parentIt == context.models.constEnd())
                break;
            if (isBoneType(parentIt.value().type) || skinBones.contains(parent)) {
                parentBone = parent;
                break;
            }
            parent = parentIt.value().parent;
        }

        double length = 0.0;
        for (auto childIt = context.models.constBegin();
             childIt != context.models.constEnd(); ++childIt) {
            if ((!isBoneType(childIt.value().type) && !skinBones.contains(childIt.key()))
                    || childIt.value().parent != id)
                continue;
            const QVector3D childHead = modelMatrix(context, childIt.key()).column(3).toVector3D();
            length = double((childHead - head).length());
            break;
        }
        if (length < 0.0001)
            length = 0.25;

        QVariantMap bone;
        bone.insert(QStringLiteral("id"), fbxBoneId(id));
        bone.insert(QStringLiteral("nodeId"), fbxNodeId(id));
        bone.insert(QStringLiteral("name"), it.value().name);
        bone.insert(QStringLiteral("parentId"), parentBone != 0 ? fbxBoneId(parentBone) : QString());
        bone.insert(QStringLiteral("head"), QVariantList{
                        double(head.x()), double(head.y()), double(head.z())});
        bone.insert(QStringLiteral("quat"), QVariantList{
                        double(worldRotation.scalar()), double(worldRotation.x()),
                        double(worldRotation.y()), double(worldRotation.z())});
        bone.insert(QStringLiteral("length"), length);
        bone.insert(QStringLiteral("limit"), 75);
        bones.push_back(bone);
    }
    return bones;
}

} // namespace

namespace FbxBinary {

QVariantMap readFile(const QString &path)
{
    QVariantMap result;
    result.insert(QStringLiteral("binary"), false);
    result.insert(QStringLiteral("valid"), false);
    result.insert(QStringLiteral("version"), 0);
    result.insert(QStringLiteral("parts"), QVariantList());

    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("无法打开 FBX 文件：%1").arg(file.errorString()));
        return result;
    }
    const QByteArray data = file.readAll();
    const QByteArray magic = QByteArray::fromHex("4b617964617261204642582042696e6172792020001a00");
    if (!data.startsWith(magic)) {
        result.insert(QStringLiteral("error"), QStringLiteral("不是二进制 FBX"));
        return result;
    }
    result.insert(QStringLiteral("binary"), true);
    if (data.size() < magic.size() + 4) {
        result.insert(QStringLiteral("error"), QStringLiteral("FBX 文件头不完整"));
        return result;
    }
    Cursor cursor(data);
    cursor.pos = magic.size();
    ParseContext context;
    context.version = int(cursor.u32());
    result.insert(QStringLiteral("version"), context.version);
    if (!cursor.ok || context.version < 6000 || context.version > 8000) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("不支持的 FBX 版本：%1").arg(context.version));
        return result;
    }
    context.wordSize = context.version >= 7500 ? 8 : 4;

    QVector<Node> roots;
    const int nodeHeaderSize = context.wordSize * 3 + 1;
    while (cursor.pos + nodeHeaderSize <= data.size()) {
        Node node;
        if (!parseNode(cursor, context, node)) {
            if (!cursor.ok)
                break;
            continue;
        }
        roots.push_back(node);
    }
    if (!cursor.ok || roots.isEmpty()) {
        result.insert(QStringLiteral("error"), QStringLiteral("无法解析二进制 FBX 节点"));
        return result;
    }

    parseObjects(roots, context);
    QString error;
    const QVariantList parts = geometryParts(roots, context, error);
    const QVariantList nodes = modelNodes(context);
    const QVariantList bones = modelBones(context);
    if (parts.isEmpty() && bones.isEmpty()) {
        result.insert(QStringLiteral("error"), error);
        return result;
    }
    result.insert(QStringLiteral("valid"), true);
    result.insert(QStringLiteral("parts"), parts);
    result.insert(QStringLiteral("nodes"), nodes);
    result.insert(QStringLiteral("bones"), bones);
    result.insert(QStringLiteral("error"), QString());
    return result;
}

} // namespace FbxBinary
