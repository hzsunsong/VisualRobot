/**
 * @file themeparser.h
 * @brief Converts JSON bytes into the raw three-layer theme structure.
 */

#ifndef QUICKTHEME_THEMEPARSER_H
#define QUICKTHEME_THEMEPARSER_H

#include <QByteArray>
#include <QJsonDocument>
#include <QString>

#include "QuickTheme/theme_types.h"

namespace QuickTheme
{
    /** @brief Parses .theme JSON documents and validates their root structure. */
    class ThemeJsonParser
    {
    public:
        /** @brief Parses one theme document. */
        ThemeResult<RawTheme> parse(const QByteArray &bytes, const QString &source) const;

    private:
        /** @brief Wraps QJsonParseError so callers only receive a return value. */
        ThemeResult<QJsonDocument> parseDocument(const QByteArray &bytes) const;
    };
}

#endif // QUICKTHEME_THEMEPARSER_H
