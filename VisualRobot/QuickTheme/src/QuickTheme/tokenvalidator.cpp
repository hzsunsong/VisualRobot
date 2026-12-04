/**
 * @file tokenvalidator.cpp
 * @brief Theme validation implementation.
 */

#include <QColor>
#include <QMap>
#include <QStringList>
#include <QtCore/qmath.h>

#include "QuickTheme/tokenpath.h"
#include "QuickTheme/tokenvalidator.h"

namespace QuickTheme
{
    TokenValidator::TokenValidator()
    {
    }

    ValidationReport TokenValidator::validateRaw(const RawTheme &raw) const
    {
        if (raw.name.isEmpty()) {
            auto report{ValidationReport{}};
            report.errors << ThemeError{QString{}, QStringLiteral("name"), QStringLiteral("Theme name is empty.")};
            return report;
        }

        const auto primitiveReport{validatePrimitive(raw.primitive)};
        const auto semanticReport{validateSemanticRaw(raw.semantic)};
        const auto componentReport{validateComponentRaw(raw.component)};

        return combine(combine(primitiveReport, semanticReport), componentReport);
    }

    ValidationReport TokenValidator::validateResolved(const ResolvedTheme &theme) const
    {
        const auto primitiveReport{validateResolvedLayer(theme.primitive, TokenLayer::Primitive)};
        const auto semanticReport{validateResolvedLayer(theme.semantic, TokenLayer::Semantic)};
        const auto componentReport{validateResolvedLayer(theme.component, TokenLayer::Component)};
        const auto contrastReport{checkContrast(theme.semantic)};

        return combine(combine(combine(primitiveReport, semanticReport), componentReport), contrastReport);
    }

    ValidationReport TokenValidator::validatePrimitive(const QVariantMap &primitive) const
    {
        auto report{ValidationReport{}};
        const auto addError{[&report](const QString &path, const QString &message) {
            report.errors << ThemeError{QString{}, path, message};
        }};
        const auto addWarning{[&report](const QString &path, const QString &message) {
            report.warnings << ThemeError{QString{}, path, message};
        }};

        const auto required{m_schema.requiredPaths(TokenLayer::Primitive)};
        for (const auto &path : required) {
            if (!TokenPath::valueAt(primitive, path).has_value()) {
                addError(path, QStringLiteral("Required primitive token is missing."));
            }
        }

        const auto leaves{flattenLeaves(primitive)};
        auto iterator{QHashIterator<QString, QVariant>{leaves}};
        while (iterator.hasNext()) {
            iterator.next();
            const auto path{iterator.key()};
            const auto value{iterator.value()};
            const auto expected{m_schema.expectedType(TokenLayer::Primitive, path)};

            if (!expected.has_value()) {
                addWarning(path, QStringLiteral("Unknown primitive token is kept but not validated."));
                continue;
            }

            if (TokenPath::isAlias(value)) {
                addError(path, QStringLiteral("Primitive tokens must be literal values."));
                continue;
            }

            if (!typeMatches(*expected, value)) {
                addError(path, QStringLiteral("Primitive token has an invalid literal type."));
            }
        }

        return report;
    }

    ValidationReport TokenValidator::validateSemanticRaw(const QVariantMap &semantic) const
    {
        auto report{ValidationReport{}};
        const auto addError{[&report](const QString &path, const QString &message) {
            report.errors << ThemeError{QString{}, path, message};
        }};
        const auto addWarning{[&report](const QString &path, const QString &message) {
            report.warnings << ThemeError{QString{}, path, message};
        }};

        const auto required{m_schema.requiredPaths(TokenLayer::Semantic)};
        for (const auto &path : required) {
            if (!TokenPath::valueAt(semantic, path).has_value()) {
                addError(path, QStringLiteral("Required semantic token is missing."));
            }
        }

        const auto leaves{flattenLeaves(semantic)};
        auto iterator{QHashIterator<QString, QVariant>{leaves}};
        while (iterator.hasNext()) {
            iterator.next();
            const auto path{iterator.key()};
            const auto value{iterator.value()};
            const auto expected{m_schema.expectedType(TokenLayer::Semantic, path)};

            if (!expected.has_value()) {
                addWarning(path, QStringLiteral("Unknown semantic token is kept but not validated."));
                continue;
            }

            if (TokenPath::isAlias(value)) {
                const auto aliasResult{TokenAlias::parse(value.toString())};
                if (!aliasResult.ok) {
                    addError(path, aliasResult.error.message);
                    continue;
                }
                if (!aliasDirectionAllowed(TokenLayer::Semantic, aliasResult.value.layer)) {
                    addError(path, QStringLiteral("Semantic tokens may only reference primitive tokens."));
                }
                continue;
            }

            if (!typeMatches(*expected, value)) {
                addError(path, QStringLiteral("Semantic token has an invalid literal type."));
            }
        }

        return report;
    }

    ValidationReport TokenValidator::validateComponentRaw(const QVariantMap &component) const
    {
        auto report{ValidationReport{}};
        const auto leaves{flattenLeaves(component)};
        auto iterator{QHashIterator<QString, QVariant>{leaves}};

        while (iterator.hasNext()) {
            iterator.next();
            const auto path{iterator.key()};
            const auto value{iterator.value()};

            if (!TokenPath::isAlias(value)) {
                report.errors << ThemeError{QString{}, path, QStringLiteral("Component tokens must reference semantic or primitive tokens.")};
                continue;
            }

            const auto aliasResult{TokenAlias::parse(value.toString())};
            if (!aliasResult.ok) {
                report.errors << ThemeError{QString{}, path, aliasResult.error.message};
                continue;
            }

            if (!aliasDirectionAllowed(TokenLayer::Component, aliasResult.value.layer)) {
                report.errors << ThemeError{QString{}, path, QStringLiteral("Illegal component alias reference direction.")};
            }
        }

        return report;
    }

    ValidationReport TokenValidator::validateResolvedLayer(const QVariantMap &layer, TokenLayer tokenLayer) const
    {
        auto report{ValidationReport{}};
        const auto required{m_schema.requiredPaths(tokenLayer)};

        if (TokenLayer::Component != tokenLayer) {
            for (const auto &path : required) {
                if (!TokenPath::valueAt(layer, path).has_value()) {
                    report.errors << ThemeError{QString{}, path, QStringLiteral("Required token is missing after resolution.")};
                }
            }
        }

        const auto leaves{flattenLeaves(layer)};
        auto iterator{QHashIterator<QString, QVariant>{leaves}};
        while (iterator.hasNext()) {
            iterator.next();
            const auto path{iterator.key()};
            const auto value{iterator.value()};
            const auto expected{m_schema.expectedType(tokenLayer, path)};

            if (!expected.has_value()) continue;
            if (TokenPath::isAlias(value)) {
                report.errors << ThemeError{QString{}, path, QStringLiteral("Unresolved alias remains after resolution.")};
                continue;
            }
            if (!typeMatches(*expected, value)) {
                report.errors << ThemeError{QString{}, path, QStringLiteral("Resolved token has an invalid literal type.")};
            }
        }

        return report;
    }

    ValidationReport TokenValidator::checkContrast(const QVariantMap &semantic) const
    {
        auto report{ValidationReport{}};
        const auto pairs{QStringList{
            QStringLiteral("color.primary,color.onPrimary"),
            QStringLiteral("color.secondary,color.onSecondary"),
            QStringLiteral("color.tertiary,color.onTertiary"),
            QStringLiteral("color.error,color.onError"),
            QStringLiteral("color.surface,color.onSurface"),
            QStringLiteral("color.surfaceVariant,color.onSurfaceVariant"),
            QStringLiteral("color.inverseSurface,color.inverseOnSurface")}};

        for (const auto &pair : pairs) {
            const auto paths{pair.split(QLatin1Char(','))};
            const auto backgroundValue{TokenPath::valueAt(semantic, paths.value(0))};
            const auto foregroundValue{TokenPath::valueAt(semantic, paths.value(1))};
            if (!backgroundValue.has_value() || !foregroundValue.has_value()) continue;

            const auto background{QColor{backgroundValue->toString()}};
            const auto foreground{QColor{foregroundValue->toString()}};
            if (!background.isValid() || !foreground.isValid()) continue;

            const auto lighter{qMax(luminance(background), luminance(foreground))};
            const auto darker{qMin(luminance(background), luminance(foreground))};
            const auto ratio{(lighter + 0.05) / (darker + 0.05)};

            if (ratio < 4.5) {
                report.warnings << ThemeError{QString{}, paths.value(1),
                                             QStringLiteral("Contrast ratio below 4.5:1 for %1 and %2.")
                                                 .arg(paths.value(0), paths.value(1))};
            }
        }

        return report;
    }

    QHash<QString, QVariant> TokenValidator::flattenLeaves(const QVariantMap &map) const
    {
        return collectLeaves(map, QString{});
    }

    QHash<QString, QVariant> TokenValidator::collectLeaves(const QVariantMap &source, const QString &prefix) const
    {
        auto result{QHash<QString, QVariant>{}};
        auto iterator{QMapIterator<QString, QVariant>{source}};

        while (iterator.hasNext()) {
            iterator.next();
            const auto path{prefix.isEmpty() ? iterator.key() : prefix + QLatin1Char('.') + iterator.key()};
            const auto value{iterator.value()};

            if (QVariant::Map == value.type()) {
                const auto childLeaves{collectLeaves(value.toMap(), path)};
                auto childIterator{QHashIterator<QString, QVariant>{childLeaves}};

                while (childIterator.hasNext()) {
                    childIterator.next();
                    result.insert(childIterator.key(), childIterator.value());
                }
            } else {
                result.insert(path, value);
            }
        }

        return result;
    }

    bool TokenValidator::typeMatches(TokenType expected, const QVariant &value) const
    {
        if (TokenType::Color == expected) {
            const auto color{QColor{value.toString()}};
            return color.isValid();
        }

        if (TokenType::Number == expected) {
            return value.canConvert<double>();
        }

        if (TokenType::String == expected) {
            return QVariant::String == value.type();
        }

        if (TokenType::NumberArray == expected) {
            if (QVariant::List != value.type()) return false;
            const auto values{value.toList()};
            for (const auto &item : values) {
                if (!item.canConvert<double>()) return false;
            }
            return !values.isEmpty();
        }

        return false;
    }

    bool TokenValidator::aliasDirectionAllowed(TokenLayer from, TokenLayer to) const
    {
        if (TokenLayer::Primitive == from) return false;
        if (TokenLayer::Semantic == from) return TokenLayer::Primitive == to;
        return TokenLayer::Primitive == to || TokenLayer::Semantic == to;
    }

    ValidationReport TokenValidator::combine(const ValidationReport &left, const ValidationReport &right)
    {
        auto result{ValidationReport{}};
        result.errors = left.errors;
        result.errors << right.errors;
        result.warnings = left.warnings;
        result.warnings << right.warnings;
        return result;
    }

    double TokenValidator::luminance(const QColor &color)
    {
        const auto channel{[](double component) {
            const auto normalized{component / 255.0};
            return normalized <= 0.03928
                    ? normalized / 12.92
                    : qPow((normalized + 0.055) / 1.055, 2.4);
        }};

        return 0.2126 * channel(color.red()) + 0.7152 * channel(color.green()) + 0.0722 * channel(color.blue());
    }
}
