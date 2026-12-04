/**
 * @file tokentable.cpp
 * @brief Flattened token lookup implementation.
 */

#include "QuickTheme/tokentable.h"

namespace QuickTheme
{
    TokenTable::TokenTable()
    {
    }

    TokenTable::TokenTable(const ResolvedTheme &theme)
    {
        flatten(theme.primitive, QString{}, TokenLayer::Primitive);
        flatten(theme.semantic, QString{}, TokenLayer::Semantic);
        flatten(theme.component, QString{}, TokenLayer::Component);
    }

    std::optional<QVariant> TokenTable::find(const QString &path) const
    {
        const auto found{m_values.constFind(path)};
        return m_values.constEnd() == found ? std::optional<QVariant>{} : std::optional<QVariant>{*found};
    }

    std::optional<TokenLayer> TokenTable::sourceLayer(const QString &path) const
    {
        const auto found{m_sources.constFind(path)};
        return m_sources.constEnd() == found ? std::optional<TokenLayer>{} : std::optional<TokenLayer>{*found};
    }

    void TokenTable::flatten(const QVariantMap &map, const QString &prefix, TokenLayer layer)
    {
        auto iterator{QMapIterator<QString, QVariant>{map}};
        while (iterator.hasNext()) {
            iterator.next();
            const auto path{prefix.isEmpty() ? iterator.key() : prefix + QLatin1Char('.') + iterator.key()};
            const auto value{iterator.value()};

            if (QVariant::Map == value.type()) {
                flatten(value.toMap(), path, layer);
                continue;
            }

            m_values.insert(path, value);
            m_sources.insert(path, layer);
        }
    }
}
