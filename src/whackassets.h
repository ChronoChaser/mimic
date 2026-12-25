#pragma once

#include <QObject>
#include <QTemporaryDir>
#include <QUrl>

// Normalize user-imported images to PNGs and give Quick3D stable local URLs.
// Opening a .whack document only decodes embedded images, never source paths.
class WhackAssets : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QString importImage(const QUrl &source);
    Q_INVOKABLE QString decode(const QString &png);
    Q_INVOKABLE QString encode(const QUrl &cached) const;

private:
    QString cache(const QByteArray &png);
    QTemporaryDir m_dir;
};
