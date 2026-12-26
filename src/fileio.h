#pragma once

#include <QtQml/qqmlregistration.h>

#include <QObject>
#include <QUrl>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Tiny filesystem bridge. QML owns all project (de)serialisation; this class
// only handles UTF-8 file IO and exposes errors to the UI.
class FileIo : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit FileIo(QObject *parent = nullptr);

    Q_INVOKABLE QString readText(const QUrl &url) const;
    Q_INVOKABLE bool writeText(const QUrl &url, const QString &contents) const;
    Q_INVOKABLE QString toLocalPath(const QUrl &url) const;
    Q_INVOKABLE QUrl fromLocalPath(const QString &path) const;
    Q_INVOKABLE QString fileName(const QUrl &url) const;
    Q_INVOKABLE QVariantMap imageInfo(const QUrl &url) const;
    Q_INVOKABLE bool fileExists(const QUrl &url) const;
    Q_INVOKABLE QVariantMap readBinaryFbx(const QUrl &url) const;
    Q_INVOKABLE QVariantMap readBinaryGlb(const QUrl &url) const;
    Q_INVOKABLE bool writeBinaryGlb(const QUrl &url, const QVariantList &parts) const;
    Q_PROPERTY(QStringList recentProjects READ recentFiles NOTIFY recentFilesChanged FINAL)
    Q_PROPERTY(bool recentEnabled READ recentEnabled WRITE setRecentEnabled NOTIFY recentFilesChanged FINAL)
    Q_PROPERTY(int recentLimit READ recentLimit WRITE setRecentLimit NOTIFY recentFilesChanged FINAL)
    bool recentEnabled() const;
    void setRecentEnabled(bool enabled);
    int recentLimit() const;
    void setRecentLimit(int limit);
    Q_INVOKABLE QStringList recentFiles() const;
    Q_INVOKABLE void addRecentFile(const QString &path);
    Q_INVOKABLE void clearRecentFiles();
    Q_INVOKABLE QVariantMap loadPanelLayout() const;
    Q_INVOKABLE void savePanelLayout(const QVariantMap &layout) const;
    Q_INVOKABLE QString mcpOutputDirectory() const;
    Q_INVOKABLE bool isMcpTexture(const QString &reference) const;
    Q_INVOKABLE QString resolveMcpOutputPath(const QString &fileName) const;

    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged FINAL)
    QString lastError() const { return m_lastError; }

Q_SIGNALS:
    void lastErrorChanged();
    void recentFilesChanged();

private:
    void setError(const QString &error) const;

    mutable QString m_lastError;
};
