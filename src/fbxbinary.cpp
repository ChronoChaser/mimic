#include "fbxbinary.h"

#include <QFile>
#include <QHash>
#include <QMatrix4x4>
#include <QtEndian>
#include <QVector3D>

#include <zlib.h>

#include <cstring>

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
    QVector3D translation;
    QVector3D rotation;
    QVector3D scale = QVector3D(1, 1, 1);
    qint64 parent = 0;
};

struct ParseContext {
    int version = 0;
    int wordSize = 4;
    QHash<qint64, ModelInfo> models;
    QHash<qint64, qint64> geometryToModel;
    QHash<qint64, QMatrix4x4> modelMatrices;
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

QMatrix4x4 localMatrix(const ModelInfo &model)
{
    QMatrix4x4 matrix;
    matrix.translate(model.translation);
    matrix.rotate(model.rotation.x(), 1, 0, 0);
    matrix.rotate(model.rotation.y(), 0, 1, 0);
    matrix.rotate(model.rotation.z(), 0, 0, 1);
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
            if (object.name != QStringLiteral("Model") || object.properties.size() < 2)
                continue;
            // FBX 7.x stores an id + "Model::name" + type; FBX 6.x stores
            // just name + type and embeds geometry directly in the model.
            if (object.properties[0].typeId() == QMetaType::QString)
                continue;
            const qint64 id = object.properties[0].toLongLong();
            ModelInfo info = readModelInfo(object);
            context.models.insert(id, info);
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
            const qint64 child = connection.properties[1].toLongLong();
            const qint64 parent = connection.properties[2].toLongLong();
            if (context.models.contains(child) && (parent == 0 || context.models.contains(parent))) {
                ModelInfo &model = context.models[child];
                model.parent = parent;
            } else if (context.models.contains(parent)) {
                context.geometryToModel.insert(child, parent);
            }
        }
    }
}

QVariantList geometryParts(const QVector<Node> &roots, ParseContext &context, QString &error)
{
    QVariantList parts;
    int partNumber = 0;

    auto appendPart = [&](const Node &geometry, const QMatrix4x4 &transform,
                          const QString &rawName) {
        const Node *verticesNode = childNamed(geometry, QStringLiteral("Vertices"));
        const Node *indicesNode = childNamed(geometry, QStringLiteral("PolygonVertexIndex"));
        if (!verticesNode || !indicesNode)
            return false;
        QVariantList vertices;
        QVariantList indices;
        if (!numericArrayProperty(*verticesNode, vertices)
                || !numericArrayProperty(*indicesNode, indices))
            return false;
        if (vertices.size() < 3 || vertices.size() % 3 != 0 || indices.size() < 3)
            return false;

        QVariantList positions;
        positions.reserve(vertices.size());
        for (int i = 0; i + 2 < vertices.size(); i += 3) {
            const QVector3D v = transform.map(QVector3D(float(vertices[i].toDouble()),
                                                        float(vertices[i + 1].toDouble()),
                                                        float(vertices[i + 2].toDouble())));
            positions.push_back(double(v.x()));
            positions.push_back(double(v.y()));
            positions.push_back(double(v.z()));
        }
        ++partNumber;
        QVariantMap part;
        part.insert(QStringLiteral("name"),
                    sanitizedName(rawName, QStringLiteral("FBX Mesh %1").arg(partNumber)));
        part.insert(QStringLiteral("positions"), positions);
        part.insert(QStringLiteral("indices"), indices);
        parts.push_back(part);
        return true;
    };

    for (const Node &root : roots) {
        if (root.name != QStringLiteral("Objects"))
            continue;
        for (const Node &object : root.children) {
            // FBX 7.x: separate Geometry objects connected to a Model.
            if (object.name == QStringLiteral("Geometry") && object.properties.size() >= 3
                    && object.properties[2].toString() == QStringLiteral("Mesh")) {
                QString name = object.properties[1].toString();
                if (name.startsWith(QStringLiteral("Geometry::")))
                    name = name.mid(10);
                QMatrix4x4 transform;
                if (context.geometryToModel.contains(object.properties[0].toLongLong())) {
                    const qint64 modelId = context.geometryToModel.value(object.properties[0].toLongLong());
                    transform = modelMatrix(context, modelId);
                    if (context.models.contains(modelId))
                        name = context.models[modelId].name;
                }
                appendPart(object, transform, name);
            }
            // FBX 6.x: geometry arrays live directly under a Model.
            if (object.name == QStringLiteral("Model")) {
                const Node *verticesNode = childNamed(object, QStringLiteral("Vertices"));
                const Node *indicesNode = childNamed(object, QStringLiteral("PolygonVertexIndex"));
                if (!verticesNode || !indicesNode)
                    continue;
                const ModelInfo info = readModelInfo(object);
                appendPart(object, localMatrix(info), info.name);
            }
        }
    }
    if (parts.isEmpty())
        error = QStringLiteral("FBX 中没有可导入的网格");
    return parts;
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
    if (parts.isEmpty()) {
        result.insert(QStringLiteral("error"), error);
        return result;
    }
    result.insert(QStringLiteral("valid"), true);
    result.insert(QStringLiteral("parts"), parts);
    result.insert(QStringLiteral("error"), QString());
    return result;
}

} // namespace FbxBinary
