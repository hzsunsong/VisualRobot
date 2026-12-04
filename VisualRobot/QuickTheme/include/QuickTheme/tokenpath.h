/**
 * @file tokenpath.h
 * @brief Dot-separated token path helpers.
 */

#ifndef QUICKTHEME_TOKENPATH_H
#define QUICKTHEME_TOKENPATH_H

#include <QString>
#include <QStringList>
#include <QVariant>
#include <QVariantMap>
#include <optional>

namespace QuickTheme
{
    /** @brief Pure helpers that read and classify token paths. */
    class TokenPath
    {
    public:
        /** @brief Reads a nested value by dot-separated path. */
        static std::optional<QVariant> valueAt(const QVariantMap &root, const QString &path);

        /** @brief Returns true when the value has the {layer.path} alias shape. */
        static bool isAlias(const QVariant &value);

        /** @brief Splits a dot-separated path into non-empty segments. */
        static QStringList parts(const QString &path);
    };
}

#endif // QUICKTHEME_TOKENPATH_H
