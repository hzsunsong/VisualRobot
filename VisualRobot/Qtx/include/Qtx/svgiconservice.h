/**
 * @file svgiconservice.h
 * @brief Runtime SVG rendering service with semantic color placeholders.
 */

#ifndef QTX_SVGICONSERVICE_H
#define QTX_SVGICONSERVICE_H

#include <QtGlobal>
#include <QCache>
#include <QImage>
#include <QMap>
#include <QMutex>
#include <QSize>
#include <QString>

class QSvgRenderer;

namespace Qtx
{
    /**
     * @brief Loads SVG sources, resolves semantic color roles, and caches rendered images.
     * @details The service is theme-agnostic. Color values are supplied by the caller as
     *          role/value pairs, which keeps theme lookup in the QML layer.
     */
    class SvgIconService
    {
        Q_DISABLE_COPY_MOVE(SvgIconService)

    public:
        /** @brief Creates the service with a bounded image cache. */
        SvgIconService();

        /**
         * @brief Renders one themed SVG icon.
         * @param[in] id Provider request id in "<path>?role=color&..." form.
         * @param[in] requestedSize Size requested by Qt Quick, already in device pixels.
         * @param[out] size Optional output receiving the actual raster size.
         * @return Rendered image, or a null image when the request cannot be rendered.
         */
        QImage render(const QString &id,
                      const QSize &requestedSize,
                      QSize *size = nullptr) const;

    private:
        struct Request
        {
            QString path;
            QMap<QString, QString> colors;
        };

        static Request parseRequest(const QString &id);
        static QString normalizePath(QString path);
        static QByteArray loadSvg(const QString &path);
        static QByteArray applyColors(const QByteArray &svg,
                                      const QMap<QString, QString> &colors);
        static QSize resolvedSize(const QSize &requestedSize,
                                  const QSvgRenderer &renderer);
        static QString cacheKey(const Request &request,
                                const QSize &requestedSize,
                                qreal devicePixelRatio);
        static qreal currentDevicePixelRatio();

        QImage renderUncached(const Request &request,
                              const QSize &requestedSize,
                              QSize *size) const;

        mutable QMutex m_mutex;
        mutable QCache<QString, QImage> m_cache;
    };
}

#endif // QTX_SVGICONSERVICE_H
