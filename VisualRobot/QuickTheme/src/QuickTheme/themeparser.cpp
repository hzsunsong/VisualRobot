/**
 * @file themeparser.cpp
 * @brief Theme JSON parsing implementation.
 */

#include <QJsonObject>
#include <QJsonParseError>
#include <QJsonValue>

#include "QuickTheme/themeparser.h"

namespace QuickTheme
{
    ThemeResult<RawTheme> ThemeJsonParser::parse(const QByteArray &bytes, const QString &source) const
    {
        const auto documentResult{parseDocument(bytes)};
        if (!documentResult.ok) {
            auto error{documentResult.error};
            error.source = source;
            return ThemeResult<RawTheme>::failure(error);
        }

        if (!documentResult.value.isObject()) {
            return ThemeResult<RawTheme>::failure(
                ThemeError{source, QString{}, QStringLiteral("Theme root must be a JSON object.")});
        }

        const auto root{documentResult.value.object()};
        const auto name{root.value(QStringLiteral("name")).toString()};
        if (name.isEmpty()) {
            return ThemeResult<RawTheme>::failure(
                ThemeError{source, QStringLiteral("name"), QStringLiteral("Theme name is required.")});
        }

        const auto tokensValue{root.value(QStringLiteral("tokens"))};
        if (!tokensValue.isObject()) {
            return ThemeResult<RawTheme>::failure(
                ThemeError{source, QStringLiteral("tokens"), QStringLiteral("Tokens object is required.")});
        }

        const auto tokens{tokensValue.toObject()};
        const auto primitiveValue{tokens.value(QStringLiteral("primitive"))};
        const auto semanticValue{tokens.value(QStringLiteral("semantic"))};
        const auto componentValue{tokens.value(QStringLiteral("component"))};

        if (!primitiveValue.isObject()) {
            return ThemeResult<RawTheme>::failure(
                ThemeError{source, QStringLiteral("tokens.primitive"), QStringLiteral("Primitive layer must be an object.")});
        }

        if (!semanticValue.isObject()) {
            return ThemeResult<RawTheme>::failure(
                ThemeError{source, QStringLiteral("tokens.semantic"), QStringLiteral("Semantic layer must be an object.")});
        }

        if (!componentValue.isUndefined() && !componentValue.isObject()) {
            return ThemeResult<RawTheme>::failure(
                ThemeError{source, QStringLiteral("tokens.component"), QStringLiteral("Component layer must be an object.")});
        }

        auto raw{RawTheme{}};
        raw.name = name;
        raw.primitive = primitiveValue.toObject().toVariantMap();
        raw.semantic = semanticValue.toObject().toVariantMap();
        raw.component = componentValue.toObject().toVariantMap();

        return ThemeResult<RawTheme>::success(raw);
    }

    ThemeResult<QJsonDocument> ThemeJsonParser::parseDocument(const QByteArray &bytes) const
    {
        auto parseError{QJsonParseError{}};
        const auto document{QJsonDocument::fromJson(bytes, &parseError)};

        if (QJsonParseError::NoError != parseError.error) {
            const auto message{QStringLiteral("%1 at offset %2")
                                   .arg(parseError.errorString())
                                   .arg(parseError.offset)};
            return ThemeResult<QJsonDocument>::failure(
                ThemeError{QString{}, QString{}, message});
        }

        return ThemeResult<QJsonDocument>::success(document);
    }
}
