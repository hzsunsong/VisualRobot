/**
 * @file themefallbackprovider.h
 * @brief Hardcoded safety theme and final default token values.
 */

#ifndef QUICKTHEME_THEMEFALLBACKPROVIDER_H
#define QUICKTHEME_THEMEFALLBACKPROVIDER_H

#include <QStringList>
#include <QVariant>
#include <QVariantMap>

#include "QuickTheme/theme_types.h"
#include "QuickTheme/tokentable.h"

namespace QuickTheme
{
    /** @brief Supplies a complete minimal theme without relying on any theme file. */
    class FallbackThemeProvider
    {
    public:
        FallbackThemeProvider();

        /** @brief Returns the hardcoded safety theme. */
        const ResolvedTheme &theme() const;

        /** @brief Returns the final value for a token path that cannot be resolved. */
        QVariant defaultValue(const QString &path) const;

    private:
        QVariantMap withValue(const QVariantMap &source,
                              const QStringList &segments,
                              int index,
                              const QVariant &value) const;
        QVariant primitiveValue(const QString &path) const;
        QVariant semanticValue(const QString &path) const;

        QVariantMap m_primitive;
        QVariantMap m_semantic;
        ResolvedTheme m_theme;
        TokenTable m_table;
    };
}

#endif // QUICKTHEME_THEMEFALLBACKPROVIDER_H
