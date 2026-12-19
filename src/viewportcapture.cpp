#include "viewportcapture.h"

#include <QBuffer>
#include <QImage>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRectF>
#include <QSize>

ViewportCapture::ViewportCapture(QObject *parent)
    : QObject(parent)
{
}

QVariantMap ViewportCapture::grabPng(QObject *windowObject, QObject *itemObject) const
{
    QVariantMap result;
    auto *item = qobject_cast<QQuickItem *>(itemObject);
    auto *window = qobject_cast<QQuickWindow *>(windowObject);
    if (!window && item)
        window = item->window();

    if (!window || !item) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("Viewport capture requires a window and a Quick item."));
        return result;
    }
    if (!item->isVisible() || item->width() <= 0 || item->height() <= 0) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("The main viewport is not visible."));
        return result;
    }

    // The grab is synchronous and renders the current QML state, including
    // items whose visibility was just changed by the caller.
    const QImage windowImage = window->grabWindow();
    if (windowImage.isNull()) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("The rendered window image is empty."));
        return result;
    }

    const QRectF sceneRect = item->mapRectToScene(
        QRectF(0, 0, item->width(), item->height()));
    const qreal scaleX = windowImage.width() / qreal(qMax(1, window->width()));
    const qreal scaleY = windowImage.height() / qreal(qMax(1, window->height()));
    QRect crop(QPoint(qRound(sceneRect.x() * scaleX), qRound(sceneRect.y() * scaleY)),
               QSize(qRound(sceneRect.width() * scaleX), qRound(sceneRect.height() * scaleY)));
    crop = crop.intersected(windowImage.rect());
    if (crop.isEmpty()) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("The viewport is outside the rendered window."));
        return result;
    }

    const QImage image = windowImage.copy(crop);
    QByteArray bytes;
    QBuffer buffer(&bytes);
    if (!buffer.open(QIODevice::WriteOnly) || !image.save(&buffer, "PNG")) {
        result.insert(QStringLiteral("error"),
                      QStringLiteral("Could not encode the viewport image as PNG."));
        return result;
    }

    result.insert(QStringLiteral("base64"), QString::fromLatin1(bytes.toBase64()));
    result.insert(QStringLiteral("width"), crop.width());
    result.insert(QStringLiteral("height"), crop.height());
    return result;
}
