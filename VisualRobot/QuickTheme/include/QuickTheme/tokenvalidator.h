/**
 * @file tokenvalidator.h
 * @brief Structural, type, alias and contrast validation for themes.
 */

#ifndef QUICKTHEME_TOKENVALIDATOR_H
#define QUICKTHEME_TOKENVALIDATOR_H

#include <QHash>
#include <QVariant>

#include "QuickTheme/theme_types.h"
#include "QuickTheme/tokenschema.h"

namespace QuickTheme
{
    /** @brief Validates themes before and after alias resolution. */
    class TokenValidator
    {
    public:
        TokenValidator();

        /** @brief Validates raw structure, required paths, types and alias directions. */
        ValidationReport validateRaw(const RawTheme &raw) const;

        /** @brief Validates resolved literal values and emits contrast warnings. */
        ValidationReport validateResolved(const ResolvedTheme &theme) const;

    private:
        ValidationReport validatePrimitive(const QVariantMap &primitive) const;
        ValidationReport validateSemanticRaw(const QVariantMap &semantic) const;
        ValidationReport validateComponentRaw(const QVariantMap &component) const;
        ValidationReport validateResolvedLayer(const QVariantMap &layer, TokenLayer tokenLayer) const;
        ValidationReport checkContrast(const QVariantMap &semantic) const;

        QHash<QString, QVariant> flattenLeaves(const QVariantMap &map) const;
        QHash<QString, QVariant> collectLeaves(const QVariantMap &source, const QString &prefix) const;
        bool typeMatches(TokenType expected, const QVariant &value) const;
        bool aliasDirectionAllowed(TokenLayer from, TokenLayer to) const;
        static ValidationReport combine(const ValidationReport &left, const ValidationReport &right);
        static double luminance(const QColor &color);

        TokenSchema m_schema;
    };
}

#endif // QUICKTHEME_TOKENVALIDATOR_H
