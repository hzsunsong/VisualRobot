/**
 * @file themestore.cpp
 * @brief Theme registry implementation.
 */

#include "QuickTheme/themestore.h"

namespace QuickTheme
{
    ThemeResult<void> ThemeStore::insert(const ResolvedTheme &theme, bool overwrite)
    {
        if (theme.name.isEmpty()) {
            return ThemeResult<void>::failure(
                ThemeError{QString{}, QStringLiteral("name"), QStringLiteral("Theme name is empty.")});
        }

        if (!overwrite && m_themes.contains(theme.name)) {
            return ThemeResult<void>::failure(
                ThemeError{QString{}, theme.name, QStringLiteral("Theme name already exists; pass overwrite = true to replace it.")});
        }

        m_themes.insert(theme.name, theme);
        return ThemeResult<void>::success();
    }

    std::optional<ResolvedTheme> ThemeStore::find(const QString &name) const
    {
        const auto found{m_themes.constFind(name)};
        return m_themes.constEnd() == found ? std::optional<ResolvedTheme>{} : std::optional<ResolvedTheme>{*found};
    }

    QStringList ThemeStore::names() const
    {
        auto result{m_themes.keys()};
        result.sort();
        return result;
    }
}
