#pragma once

#include <QImage>

namespace TextureImage {
QString resolve(const QString &reference, const QString &scenePath = { });
QString relative(const QString &reference, const QString &scenePath);
QImage read(const QString &reference, QString *error = nullptr, QString *format = nullptr);
}
