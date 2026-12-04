/**
 * @file tokenpath.cpp
 * @brief Dot-separated token path helper implementation.
 */

#include "QuickTheme/tokenpath.h"

namespace QuickTheme
{
    std::optional<QVariant> TokenPath::valueAt(const QVariantMap &root, const QString &path)
    {
        const auto pathParts{parts(path)};
        if (pathParts.isEmpty()) return {};

        auto current{QVariant{root}};
        for (const auto &part : pathParts) {
            const auto currentMap{current.toMap()};
            if (!currentMap.contains(part)) return {};
            current = currentMap.value(part);
        }

        return current;
    }

    bool TokenPath::isAlias(const QVariant &value)
    {
        if (QVariant::String != value.type()) return false;

        const auto text{value.toString()};
        return text.startsWith(QLatin1Char('{')) && text.endsWith(QLatin1Char('}'));
    }

    QStringList TokenPath::parts(const QString &path)
    {
        if (path.isEmpty()) return {};

        auto result{QStringList{}};
        const auto segments{path.split(QLatin1Char('.'), Qt::SkipEmptyParts)};

        for (const auto &segment : segments) {
            result << segment.trimmed();
        }

        return result;
    }
}
