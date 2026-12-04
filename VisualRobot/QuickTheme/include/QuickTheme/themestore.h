/**
 * @file themestore.h
 * @brief In-memory registry of successfully loaded themes.
 */

#ifndef QUICKTHEME_THEMESTORE_H
#define QUICKTHEME_THEMESTORE_H

#include <QHash>
#include <QString>
#include <QStringList>
#include <optional>

#include "QuickTheme/theme_types.h"

namespace QuickTheme
{
    /** @brief Stores themes by unique name and supports explicit overwrite. */
    class ThemeStore
    {
    public:
        /** @brief Inserts a theme; duplicate names require overwrite = true. */
        ThemeResult<void> insert(const ResolvedTheme &theme, bool overwrite);

        /** @brief Finds a theme by name. */
        std::optional<ResolvedTheme> find(const QString &name) const;

        /** @brief Returns all registered theme names. */
        QStringList names() const;

    private:
        QHash<QString, ResolvedTheme> m_themes;
    };
}

#endif // QUICKTHEME_THEMESTORE_H
