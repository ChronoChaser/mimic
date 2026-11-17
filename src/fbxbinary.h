#pragma once

#include <QString>
#include <QVariantMap>

// Binary FBX 6.x/7.x reader for the geometry subset used by Mimic's mesh
// importer. The parser intentionally has no Autodesk SDK dependency.
namespace FbxBinary {

// Returns { binary, valid, version, parts, error }. parts are maps with
// `name`, `positions` (triples) and `indices` (FBX polygon indices, with the
// last index of each polygon encoded as a negative value).
QVariantMap readFile(const QString &path);

} // namespace FbxBinary
