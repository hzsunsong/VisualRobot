/**
 * @file themefileloader.h
 * @brief Reads theme files from Qt resources or the local file system.
 */

#ifndef QUICKTHEME_THEMEFILELOADER_H
#define QUICKTHEME_THEMEFILELOADER_H

#include <QByteArray>
#include <QString>

#include "QuickTheme/theme_types.h"

namespace QuickTheme
{
    /** @brief Loads .theme files without interpreting their content. */
    class ThemeFileLoader
    {
    public:
        /** @brief Reads one .theme file and returns its bytes. */
        ThemeResult<QByteArray> load(const QString &source) const;
    };
}

#endif // QUICKTHEME_THEMEFILELOADER_H
