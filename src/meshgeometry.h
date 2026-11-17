#pragma once

#include <QtQml/qqmlregistration.h>

#include <QQuick3DGeometry>
#include <QVector3D>

// Minimal C++ uploader for editable Quick3D geometry.
//
// All topology, normals, deformation and modelling logic live in QML/JS.
// QML hands over packed buffers; this class only interleaves attributes and
// forwards them to the renderer.
class MeshGeometry : public QQuick3DGeometry
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString topology READ topology NOTIFY topologyChanged FINAL)
    Q_PROPERTY(int vertexCount READ vertexCount NOTIFY geometryInfoChanged FINAL)
    Q_PROPERTY(int indexCount READ indexCount NOTIFY geometryInfoChanged FINAL)

public:
    explicit MeshGeometry(QQuick3DObject *parent = nullptr);

    QString topology() const { return m_topology; }
    int vertexCount() const { return m_vertexCount; }
    int indexCount() const { return m_indexCount; }

    // Interleaved [x, y, z, nx, ny, nz] floats + Uint32 triangle indices.
    Q_INVOKABLE void setTriangleData(const QByteArray &vertexData,
                                     const QByteArray &indexData,
                                     const QVector3D &boundsMin,
                                     const QVector3D &boundsMax);

    // Interleaved [x, y, z, nx, ny, nz, u, v] floats + Uint32 indices.
    Q_INVOKABLE void setTexturedTriangleData(const QByteArray &vertexData,
                                             const QByteArray &indexData,
                                             const QVector3D &boundsMin,
                                             const QVector3D &boundsMax);

    // Interleaved [x, y, z, r, g, b, a] floats + Uint32 line indices.
    // Vertex colors are intentionally kept for gizmos and overlays.
    Q_INVOKABLE void setLineData(const QByteArray &vertexData,
                                 const QByteArray &indexData,
                                 const QVector3D &boundsMin,
                                 const QVector3D &boundsMax);

    Q_INVOKABLE void clearGeometry();

Q_SIGNALS:
    void topologyChanged();
    void geometryInfoChanged();

private:
    void reset(const QVector3D &min, const QVector3D &max, const QString &topology);
    void finishUpdate();

    QString m_topology = QStringLiteral("triangles");
    int m_vertexCount = 0;
    int m_indexCount = 0;
};
