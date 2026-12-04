/**
 * @file theme_types.h
 * @brief Shared value types and result wrappers used by the QuickTheme module.
 */

#ifndef QUICKTHEME_THEME_TYPES_H
#define QUICKTHEME_THEME_TYPES_H

#include <QString>
#include <QVariantMap>
#include <QVector>

namespace QuickTheme
{
    /** @brief Diagnostic carrying the responsible source and token path. */
    struct ThemeError
    {
        QString source;
        QString path;
        QString message;
    };

    /** @brief Result wrapper carrying either a value or a diagnostic error. */
    template <typename T>
    struct ThemeResult
    {
        bool ok;
        T value;
        ThemeError error;

        /** @brief Creates a successful result. */
        static ThemeResult success(const T &payload)
        {
            auto result{ThemeResult{}};
            result.ok = true;
            result.value = payload;
            return result;
        }

        /** @brief Creates a failed result. */
        static ThemeResult failure(const ThemeError &diagnostic)
        {
            auto result{ThemeResult{}};
            result.ok = false;
            result.error = diagnostic;
            return result;
        }
    };

    /** @brief Result specialization for operations that do not return a value. */
    template <>
    struct ThemeResult<void>
    {
        bool ok;
        ThemeError error;

        /** @brief Creates a successful result. */
        static ThemeResult success()
        {
            auto result{ThemeResult{}};
            result.ok = true;
            return result;
        }

        /** @brief Creates a failed result. */
        static ThemeResult failure(const ThemeError &diagnostic)
        {
            auto result{ThemeResult{}};
            result.ok = false;
            result.error = diagnostic;
            return result;
        }
    };

    /** @brief Aggregated validation diagnostics; warnings never block loading. */
    struct ValidationReport
    {
        QVector<ThemeError> errors;
        QVector<ThemeError> warnings;

        /** @brief Returns true when no blocking error exists. */
        bool valid() const
        {
            return errors.isEmpty();
        }
    };

    /** @brief Token hierarchy levels ordered from raw values to component overrides. */
    enum class TokenLayer
    {
        Primitive,
        Semantic,
        Component
    };

    /** @brief Expected literal type of a token. */
    enum class TokenType
    {
        Color,
        Number,
        String,
        NumberArray
    };

    /** @brief Raw theme data before alias resolution. */
    struct RawTheme
    {
        QString name;
        QVariantMap primitive;
        QVariantMap semantic;
        QVariantMap component;
    };

    /** @brief Theme data after all aliases have been expanded to literal values. */
    struct ResolvedTheme
    {
        QString name;
        QVariantMap primitive;
        QVariantMap semantic;
        QVariantMap component;
    };

    /** @brief Immutable token maps used while resolving aliases. */
    struct TokenScope
    {
        QVariantMap primitive;
        QVariantMap semantic;
        QVariantMap component;
    };

    /** @brief Parsed representation of a {layer.path} alias. */
    struct TokenAlias
    {
        TokenLayer layer;
        QString path;

        /** @brief Parses an alias such as {primitive.color.blue.500}. */
        static ThemeResult<TokenAlias> parse(const QString &text);
    };
}

#endif // QUICKTHEME_THEME_TYPES_H
