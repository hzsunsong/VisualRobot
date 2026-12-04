/**
 * @file theme_types.cpp
 * @brief Parsing helpers for shared QuickTheme value types.
 */

#include "QuickTheme/theme_types.h"

namespace QuickTheme
{
    ThemeResult<TokenAlias> TokenAlias::parse(const QString &text)
    {
        if (!text.startsWith(QLatin1Char('{')) || !text.endsWith(QLatin1Char('}'))) {
            return ThemeResult<TokenAlias>::failure(
                ThemeError{QString{}, text, QStringLiteral("Token alias must be wrapped in braces.")});
        }

        const auto body{text.mid(1, text.size() - 2)};
        const auto separatorIndex{body.indexOf(QLatin1Char('.'))};
        if (separatorIndex <= 0 || separatorIndex == body.size() - 1) {
            return ThemeResult<TokenAlias>::failure(
                ThemeError{QString{}, text, QStringLiteral("Token alias must use the {layer.path} form.")});
        }

        const auto layerName{body.left(separatorIndex)};
        const auto aliasPath{body.mid(separatorIndex + 1)};
        auto layer{TokenLayer::Primitive};

        if (QStringLiteral("primitive") == layerName) {
            layer = TokenLayer::Primitive;
        } else if (QStringLiteral("semantic") == layerName) {
            layer = TokenLayer::Semantic;
        } else if (QStringLiteral("component") == layerName) {
            layer = TokenLayer::Component;
        } else {
            return ThemeResult<TokenAlias>::failure(
                ThemeError{QString{}, text, QStringLiteral("Unknown token alias layer.")});
        }

        auto alias{TokenAlias{}};
        alias.layer = layer;
        alias.path = aliasPath;

        return ThemeResult<TokenAlias>::success(alias);
    }
}
