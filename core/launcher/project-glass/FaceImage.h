// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QBuffer>
#include <QImage>
#include <QPainter>

// A picture as an address for an Image, or "".
inline QString imageAddress(const QImage &image)
{
    if (image.isNull()) return {};
    QByteArray bytes;
    QBuffer buffer(&bytes);
    buffer.open(QIODevice::WriteOnly);
    image.save(&buffer, "PNG");
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(bytes.toBase64());
}
// The front of a skin's head with what it wears on it: 8 x 8.
inline QImage faceOf(const QImage &skin)
{
    if (skin.width() != 64 || skin.height() < 32) return {};
    QImage head = skin.copy(8, 8, 8, 8).convertToFormat(QImage::Format_ARGB32);
    QPainter(&head).drawImage(0, 0, skin.copy(40, 8, 8, 8));
    return head;
}
