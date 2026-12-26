#pragma once

#include <QHash>
#include <QObject>
#include <QTemporaryDir>
#include <QUrl>

// Normalize user-imported images to PNGs and give Quick3D stable local URLs.
// Opening a .whack document only decodes embedded images, never source paths.
class TextureStore : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QString resolve(const QString &reference, const QString &scenePath) const;
    Q_INVOKABLE QString relative(const QString &reference, const QString &scenePath) const;
    Q_INVOKABLE QString importImage(const QString &source);
    Q_INVOKABLE QString preview(const QString &source);
    Q_INVOKABLE QString error() const { return m_error; }

    Q_INVOKABLE QString decode(const QString &png);
    Q_INVOKABLE QString encode(const QUrl &cached) const;

private:
    QString cache(const QByteArray &png);
    QTemporaryDir m_dir;
    QHash<QString, QString> m_previews;
    QString m_error;
};
