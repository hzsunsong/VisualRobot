/**
 * @file svgiconservice.cpp
 * @brief Runtime SVG rendering service implementation.
 */

#include <new>

#include <QFile>
#include <QGuiApplication>
#include <QLoggingCategory>
#include <QMutexLocker>
#include <QPainter>
#include <QRegularExpression>
#include <QScreen>
#include <QSvgRenderer>
#include <QStringList>
#include <QUrl>
#include <QUrlQuery>

#include "Qtx/svgiconservice.h"

Q_LOGGING_CATEGORY(qtxSvgIconLog, "qtx.svgicon")

/** @brief Reports whether a query key is a valid semantic color role name. */
bool isRoleName(const QString &name)
{
    static const auto pattern{QRegularExpression{QStringLiteral("^[A-Za-z][A-Za-z0-9_]*$")}};
    return pattern.match(name).hasMatch();
}

Qtx::SvgIconService::SvgIconService()
    : m_cache{64 * 1024 * 1024}
{
}

QImage Qtx::SvgIconService::render(const QString &id,
                                   const QSize &requestedSize,
                                   QSize *size) const
{
    const auto request{parseRequest(id)};
    const auto pixelRatio{currentDevicePixelRatio()};
    const auto key{cacheKey(request, requestedSize, pixelRatio)};

    {
        const auto locker{QMutexLocker{&m_mutex}};
        if (const auto cached{m_cache.object(key)}) {
            if (size) *size = cached->size();
            return *cached;
        }
    }

    const auto image{renderUncached(request, requestedSize, size)};
    if (image.isNull()) return {};

    const auto locker{QMutexLocker{&m_mutex}};
    auto cached{new(std::nothrow) QImage{image}};
    if (cached) m_cache.insert(key, cached, static_cast<int>(image.sizeInBytes()));
    return image;
}

Qtx::SvgIconService::Request Qtx::SvgIconService::parseRequest(const QString &id)
{
    Request request;

    const auto queryStart{id.indexOf(QLatin1Char('?'))};
    const auto rawPath{queryStart < 0 ? id : id.left(queryStart)};
    request.path = normalizePath(QUrl::fromPercentEncoding(rawPath.toUtf8()));

    if (queryStart < 0) return request;

    const auto query{QUrlQuery{id.mid(queryStart + 1)}};
    const auto items{query.queryItems(QUrl::FullyDecoded)};
    for (const auto &item : items) {
        if (isRoleName(item.first) && !item.second.isEmpty()) {
            request.colors.insert(item.first, item.second);
        }
    }

    return request;
}

QString Qtx::SvgIconService::normalizePath(QString path)
{
    if (path.startsWith(QLatin1String("qrc:/"))) return path.mid(3);
    if (path.startsWith(QLatin1Char(':'))) return path;
    if (path.startsWith(QLatin1Char('/'))) return QLatin1Char(':') + path;
    if (QFile::exists(path)) return path;
    return QLatin1String(":/") + path;
}

QByteArray Qtx::SvgIconService::loadSvg(const QString &path)
{
    auto file{QFile{path}};
    if (!file.open(QIODevice::ReadOnly)) {
        qCWarning(qtxSvgIconLog) << "Cannot open SVG icon:" << path;
        return {};
    }

    return file.readAll();
}

QByteArray Qtx::SvgIconService::applyColors(const QByteArray &svg,
                                            const QMap<QString, QString> &colors)
{
    static const auto pattern{QRegularExpression{
        QStringLiteral("(\\b(?:fill|stroke|stop-color|flood-color))\\s*=\\s*([\"'])@([A-Za-z][A-Za-z0-9_]*)\\2")}};
    if (!pattern.isValid()) {
        qCWarning(qtxSvgIconLog) << "Invalid SVG color placeholder pattern:"
                                 << pattern.errorString();
        return svg;
    }

    const auto text{QString::fromUtf8(svg)};
    QString result;
    result.reserve(text.size());

    auto last{qsizetype{0}};
    auto iterator{pattern.globalMatch(text)};
    while (iterator.hasNext()) {
        const auto match{iterator.next()};
        result.append(text.mid(last, match.capturedStart() - last));

        const auto role{match.captured(3)};
        const auto color{colors.constFind(role)};
        if (colors.constEnd() != color) {
            result.append(match.captured(1));
            result.append(QStringLiteral("=\""));
            result.append(*color);
            result.append(QLatin1Char('"'));
        } else {
            qCWarning(qtxSvgIconLog) << "Unresolved SVG icon role:" << role;
            result.append(match.captured(0));
        }

        last = match.capturedEnd();
    }

    result.append(text.mid(last));
    return result.toUtf8();
}

QSize Qtx::SvgIconService::resolvedSize(const QSize &requestedSize,
                                        const QSvgRenderer &renderer)
{
    auto result{requestedSize};
    if (!result.isValid() || result.isEmpty()) result = renderer.defaultSize();
    return result.expandedTo(QSize{1, 1});
}

QString Qtx::SvgIconService::cacheKey(const Request &request,
                                      const QSize &requestedSize,
                                      qreal devicePixelRatio)
{
    QStringList colorParts;
    colorParts.reserve(request.colors.size());
    for (auto iterator{request.colors.constBegin()}; iterator != request.colors.constEnd(); ++iterator) {
        colorParts << iterator.key() + QLatin1Char('=') + iterator.value();
    }

    return QStringLiteral("%1|%2|%3x%4|%5").arg(request.path,
                                                 colorParts.join(QLatin1Char('&')),
                                                 QString::number(requestedSize.width()),
                                                 QString::number(requestedSize.height()),
                                                 QString::number(devicePixelRatio, 'f', 3));
}

qreal Qtx::SvgIconService::currentDevicePixelRatio()
{
    const auto screen{QGuiApplication::primaryScreen()};
    return screen ? screen->devicePixelRatio() : 1.0;
}

QImage Qtx::SvgIconService::renderUncached(const Request &request,
                                           const QSize &requestedSize,
                                           QSize *size) const
{
    const auto source{loadSvg(request.path)};
    if (source.isEmpty()) return {};

    const auto resolved{applyColors(source, request.colors)};
    auto renderer{QSvgRenderer{resolved}};
    if (!renderer.isValid()) {
        qCWarning(qtxSvgIconLog) << "Invalid themed SVG icon:" << request.path;
        return {};
    }
    renderer.setAspectRatioMode(Qt::KeepAspectRatio);

    const auto imageSize{resolvedSize(requestedSize, renderer)};
    auto image{QImage{imageSize, QImage::Format_ARGB32_Premultiplied}};
    image.fill(Qt::transparent);

    auto painter{QPainter{&image}};
    painter.setRenderHint(QPainter::Antialiasing, true);
    painter.setRenderHint(QPainter::SmoothPixmapTransform, true);
    renderer.render(&painter);
    painter.end();

    if (size) *size = imageSize;
    return image;
}
