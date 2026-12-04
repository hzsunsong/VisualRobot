/**
 * @file tokenschema.h
 * @brief Contract describing the complete Material Design 3 token set.
 */

#ifndef QUICKTHEME_TOKENSCHEMA_H
#define QUICKTHEME_TOKENSCHEMA_H

#include <QHash>
#include <QString>
#include <QStringList>
#include <optional>

#include "QuickTheme/theme_types.h"

namespace QuickTheme
{
    /** @brief Single source of truth for required token paths and literal types. */
    class TokenSchema
    {
    public:
        TokenSchema();

        /** @brief Returns required paths for the requested layer. */
        QStringList requiredPaths(TokenLayer layer) const;

        /** @brief Returns the expected literal type for one path, if the path is known. */
        std::optional<TokenType> expectedType(TokenLayer layer, const QString &path) const;

    private:
        void addPrimitivePalette();
        void addPrimitiveScales();
        void addSemanticColors();
        void addSemanticTypography();
        void addSemanticScales();
        void addPrimitiveColor(const QString &path);
        void addPrimitiveNumber(const QString &path);
        void addSemanticColor(const QString &path);
        void addSemanticNumber(const QString &path);
        void addSemanticString(const QString &path);
        void addSemanticNumberArray(const QString &path);

        QHash<QString, TokenType> m_primitiveTypes;
        QHash<QString, TokenType> m_semanticTypes;
    };
}

#endif // QUICKTHEME_TOKENSCHEMA_H
