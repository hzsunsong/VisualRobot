/**
 * @file tokenresolver.h
 * @brief Expands token aliases into literal values.
 */

#ifndef QUICKTHEME_TOKENRESOLVER_H
#define QUICKTHEME_TOKENRESOLVER_H

#include <QSet>
#include <QString>
#include <QVariant>
#include <QVariantList>
#include <QVariantMap>

#include "QuickTheme/theme_types.h"

namespace QuickTheme
{
    /** @brief Resolves {layer.path} references with strict one-way layer rules. */
    class TokenResolver
    {
    public:
        explicit TokenResolver(const TokenScope &scope);

        /** @brief Resolves a complete raw theme. */
        ThemeResult<ResolvedTheme> resolve(const RawTheme &raw) const;

        /** @brief Resolves one alias using the resolver scope. */
        ThemeResult<QVariant> resolveAlias(const QString &alias, TokenLayer currentLayer) const;

    private:
        ThemeResult<QVariant> resolveAlias(const QString &alias,
                                           TokenLayer currentLayer,
                                           const QSet<QString> &visiting) const;
        ThemeResult<QVariantMap> resolveMap(const QVariantMap &source,
                                            TokenLayer layer,
                                            const QString &path,
                                            const QSet<QString> &visiting) const;
        ThemeResult<QVariantList> resolveList(const QVariantList &source,
                                              TokenLayer layer,
                                              const QString &path,
                                              const QSet<QString> &visiting) const;
        ThemeResult<QVariant> resolveValue(const QVariant &value,
                                           TokenLayer layer,
                                           const QString &path,
                                           const QSet<QString> &visiting) const;

        const QVariantMap &scopeMap(TokenLayer layer) const;
        bool allowsReference(TokenLayer from, TokenLayer to) const;

        TokenScope m_scope;
    };
}

#endif // QUICKTHEME_TOKENRESOLVER_H
