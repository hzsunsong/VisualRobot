/**
 * @file svgiconprovider.h
 * @brief Qt Quick image provider that renders semantic SVG icons.
 */

#ifndef QTX_SVGICONPROVIDER_H
#define QTX_SVGICONPROVIDER_H

#include <QImage>
#include <QQuickImageProvider>
#include <QSize>
#include <QString>

#include "qtx_export.h"
#include "Qtx/svgiconservice.h"

class QQmlEngine;

namespace Qtx
{
    /**
     * @brief Serves themed SVG images through the image://themedicon/ scheme.
     */
    class SvgIconProvider : public QQuickImageProvider
    {
    public:
        /** @brief Creates the provider backed by a semantic SVG service. */
        SvgIconProvider();

        /**
         * @brief Renders the requested SVG icon.
         * @param[in] id Encoded path followed by optional role/color query items.
         * @param[out] size Optional output receiving the actual raster size.
         * @param[in] requestedSize Size requested by Qt Quick in device pixels.
         * @return Rendered image, or a null image when rendering fails.
         */
        QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    private:
        SvgIconService m_service;
    };

    /**
     * @brief Registers the themed SVG provider on a QML engine.
     * @param[in] engine Engine that will resolve image://themedicon/ URLs.
     * @note Repeated calls with the same engine are ignored.
     */
    QTX_EXPORT void installSvgIconProvider(QQmlEngine &engine);
}

#endif // QTX_SVGICONPROVIDER_H
