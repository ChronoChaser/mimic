#pragma once

#include <QtQml/qqmlregistration.h>

#include <QObject>
#include <QVariantMap>

// Thin bridge that turns the main 3D viewport into a PNG for MCP tools.
// Scene/mesh logic stays in QML; this class only crops the rendered window
// and encodes the resulting image.
class ViewportCapture : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit ViewportCapture(QObject *parent = nullptr);

    // windowObject: the QQuickWindow that owns the viewport.
    // itemObject: the QML viewport item to crop out of the window render.
    // Returns { base64, width, height } on success or { error } on failure.
    Q_INVOKABLE QVariantMap grabPng(QObject *windowObject, QObject *itemObject) const;
    Q_INVOKABLE QString contactSheet(const QStringList &images, const QVariantList &frames) const;
};
