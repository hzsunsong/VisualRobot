/**
 * @file tokentable.h
 * @brief Flattened token lookup table with layer precedence.
 */

#ifndef QUICKTHEME_TOKENTABLE_H
#define QUICKTHEME_TOKENTABLE_H

#include <QHash>
#include <QMap>
#include <QString>
#include <QVariant>
#include <QVariantMap>
#include <optional>

#include "QuickTheme/theme_types.h"

namespace QuickTheme
{
    /** @brief Flattens a resolved theme into one lookup surface. */
    class TokenTable
    {
    public:
        TokenTable();
        explicit TokenTable(const ResolvedTheme &theme);

        /** @brief Finds a token by dot-separated path. */
        std::optional<QVariant> find(const QString &path) const;

        /** @brief Returns the layer that supplied the token. */
        std::optional<TokenLayer> sourceLayer(const QString &path) const;

    private:
        void flatten(const QVariantMap &map, const QString &prefix, TokenLayer layer);

        QHash<QString, QVariant> m_values;
        QHash<QString, TokenLayer> m_sources;
    };
}

#endif // QUICKTHEME_TOKENTABLE_H
