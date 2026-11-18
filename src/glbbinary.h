#pragma once

#include <QString>
#include <QVariantList>
#include <QVariantMap>

namespace GlbBinary {

// Read a binary glTF 2.0 container into editor import parts. Embedded images
// are materialised into the application cache so the normal QML texture
// pipeline can display them.
QVariantMap readFile(const QString &path);

// Write parts (render positions/indices/normals/UVs + simple materials) as a
// self-contained GLB. Geometry transforms are expected to be baked already.
bool writeFile(const QString &path, const QVariantList &parts, QString &error);

} // namespace GlbBinary
