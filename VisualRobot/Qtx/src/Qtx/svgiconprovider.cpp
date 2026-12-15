/**
 * @file svgiconprovider.cpp
 * @brief Qt Quick image provider implementation for semantic SVG icons.
 */

#include <memory>
#include <new>

#include <QQmlEngine>

#include "Qtx/svgiconprovider.h"

Qtx::SvgIconProvider::SvgIconProvider()
    : QQuickImageProvider{QQuickImageProvider::Image}
{
}

QImage Qtx::SvgIconProvider::requestImage(const QString &id,
                                          QSize *size,
                                          const QSize &requestedSize)
{
    return m_service.render(id, requestedSize, size);
}

void Qtx::installSvgIconProvider(QQmlEngine &engine)
{
    static const auto providerId{QStringLiteral("themedicon")};
    if (engine.imageProvider(providerId)) return;

    auto provider{std::unique_ptr<Qtx::SvgIconProvider>{new(std::nothrow) Qtx::SvgIconProvider}};
    if (!provider) return;

    engine.addImageProvider(providerId, provider.release());
}
