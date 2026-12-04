/**
 * @file themefileloader.cpp
 * @brief Theme file loading implementation.
 */

#include <QDir>
#include <QFile>

#include "QuickTheme/themefileloader.h"

namespace QuickTheme
{
    ThemeResult<QByteArray> ThemeFileLoader::load(const QString &source) const
    {
        const auto path{source.startsWith(QStringLiteral(":/")) ? source : QDir::cleanPath(source)};
        if (!path.endsWith(QStringLiteral(".theme"), Qt::CaseInsensitive)) {
            return ThemeResult<QByteArray>::failure(
                ThemeError{source, QString{}, QStringLiteral("Theme source must use the .theme extension.")});
        }

        auto file{QFile{path}};
        if (!file.open(QIODevice::ReadOnly)) {
            return ThemeResult<QByteArray>::failure(
                ThemeError{source, QString{}, QStringLiteral("Cannot open theme file.")});
        }

        const auto bytes{file.readAll()};
        if (bytes.isEmpty()) {
            return ThemeResult<QByteArray>::failure(
                ThemeError{source, QString{}, QStringLiteral("Theme file is empty.")});
        }

        return ThemeResult<QByteArray>::success(bytes);
    }
}
