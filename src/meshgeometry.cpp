#include "meshgeometry.h"

#include <QDebug>

MeshGeometry::MeshGeometry(QQuick3DObject *parent)
    : QQuick3DGeometry(parent)
{
}

void MeshGeometry::reset(const QVector3D &min, const QVector3D &max, const QString &topology)
{
    clear();
    setBounds(min, max);
    const QString nextTopology = topology;
    const bool topologyChangedNow = nextTopology != m_topology;
    m_topology = nextTopology;
    if (topologyChangedNow)
        emit topologyChanged();
}

void MeshGeometry::finishUpdate()
{
    update();
    emit geometryInfoChanged();
}

void MeshGeometry::setTriangleData(const QByteArray &vertexData,
                                   const QByteArray &indexData,
                                   const QVector3D &boundsMin,
                                   const QVector3D &boundsMax)
{
    // Reject malformed buffers rather than letting the renderer read garbage.
    if (vertexData.isEmpty() || indexData.isEmpty()
        || vertexData.size() % (6 * int(sizeof(float))) != 0
        || indexData.size() % int(sizeof(quint32)) != 0) {
        clearGeometry();
        return;
    }

    const int vertexCount = vertexData.size() / (6 * int(sizeof(float)));
    const int indexCount = indexData.size() / int(sizeof(quint32));

    reset(boundsMin, boundsMax, QStringLiteral("triangles"));
    setStride(6 * int(sizeof(float)));
    addAttribute(QQuick3DGeometry::Attribute::PositionSemantic, 0,
                 QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::NormalSemantic, 3 * int(sizeof(float)),
                 QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::IndexSemantic, 0,
                 QQuick3DGeometry::Attribute::U32Type);
    setPrimitiveType(QQuick3DGeometry::PrimitiveType::Triangles);
    setVertexData(vertexData);
    setIndexData(indexData);

    m_vertexCount = vertexCount;
    m_indexCount = indexCount;
    finishUpdate();
}

void MeshGeometry::setTexturedTriangleData(const QByteArray &vertexData,
                                            const QByteArray &indexData,
                                            const QVector3D &boundsMin,
                                            const QVector3D &boundsMax)
{
    if (vertexData.isEmpty() || indexData.isEmpty()
        || vertexData.size() % (8 * int(sizeof(float))) != 0
        || indexData.size() % int(sizeof(quint32)) != 0) {
        clearGeometry();
        return;
    }

    const int vertexCount = vertexData.size() / (8 * int(sizeof(float)));
    const int indexCount = indexData.size() / int(sizeof(quint32));

    reset(boundsMin, boundsMax, QStringLiteral("triangles"));
    setStride(8 * int(sizeof(float)));
    addAttribute(QQuick3DGeometry::Attribute::PositionSemantic, 0,
                 QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::NormalSemantic, 3 * int(sizeof(float)),
                 QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::TexCoord0Semantic, 6 * int(sizeof(float)),
                 QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::IndexSemantic, 0,
                 QQuick3DGeometry::Attribute::U32Type);
    setPrimitiveType(QQuick3DGeometry::PrimitiveType::Triangles);
    setVertexData(vertexData);
    setIndexData(indexData);

    m_vertexCount = vertexCount;
    m_indexCount = indexCount;
    finishUpdate();
}

void MeshGeometry::setLineData(const QByteArray &vertexData,
                               const QByteArray &indexData,
                               const QVector3D &boundsMin,
                               const QVector3D &boundsMax)
{
    if (vertexData.isEmpty() || indexData.isEmpty()
        || vertexData.size() % (7 * int(sizeof(float))) != 0
        || indexData.size() % int(sizeof(quint32)) != 0) {
        clearGeometry();
        return;
    }

    const int vertexCount = vertexData.size() / (7 * int(sizeof(float)));
    const int indexCount = indexData.size() / int(sizeof(quint32));

    reset(boundsMin, boundsMax, QStringLiteral("lines"));
    setStride(7 * int(sizeof(float)));
    addAttribute(QQuick3DGeometry::Attribute::PositionSemantic, 0,
                 QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::ColorSemantic, 3 * int(sizeof(float)),
                 QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::IndexSemantic, 0,
                 QQuick3DGeometry::Attribute::U32Type);
    setPrimitiveType(QQuick3DGeometry::PrimitiveType::Lines);
    setVertexData(vertexData);
    setIndexData(indexData);

    m_vertexCount = vertexCount;
    m_indexCount = indexCount;
    finishUpdate();
}

void MeshGeometry::clearGeometry()
{
    clear();
    m_vertexCount = 0;
    m_indexCount = 0;
    update();
    emit geometryInfoChanged();
}
