/**
 * @file tokenresolver.cpp
 * @brief Token alias resolution implementation.
 */

#include <QMap>

#include "QuickTheme/tokenpath.h"
#include "QuickTheme/tokenresolver.h"

namespace QuickTheme
{
    TokenResolver::TokenResolver(const TokenScope &scope)
        : m_scope{scope}
    {
    }

    ThemeResult<ResolvedTheme> TokenResolver::resolve(const RawTheme &raw) const
    {
        auto resolved{ResolvedTheme{}};
        resolved.name = raw.name;
        resolved.primitive = raw.primitive;

        const auto semanticResult{resolveMap(raw.semantic, TokenLayer::Semantic, QStringLiteral("semantic"), {})};
        if (!semanticResult.ok) return ThemeResult<ResolvedTheme>::failure(semanticResult.error);
        resolved.semantic = semanticResult.value;

        const auto componentScope{TokenScope{raw.primitive, resolved.semantic, raw.component}};
        const auto componentResolver{TokenResolver{componentScope}};
        const auto componentResult{componentResolver.resolveMap(raw.component, TokenLayer::Component, QStringLiteral("component"), {})};
        if (!componentResult.ok) return ThemeResult<ResolvedTheme>::failure(componentResult.error);
        resolved.component = componentResult.value;

        return ThemeResult<ResolvedTheme>::success(resolved);
    }

    ThemeResult<QVariant> TokenResolver::resolveAlias(const QString &alias, TokenLayer currentLayer) const
    {
        return resolveAlias(alias, currentLayer, {});
    }

    ThemeResult<QVariant> TokenResolver::resolveAlias(const QString &alias,
                                                       TokenLayer currentLayer,
                                                       const QSet<QString> &visiting) const
    {
        const auto parsed{TokenAlias::parse(alias)};
        if (!parsed.ok) return ThemeResult<QVariant>::failure(parsed.error);

        if (!allowsReference(currentLayer, parsed.value.layer)) {
            return ThemeResult<QVariant>::failure(
                ThemeError{QString{}, alias, QStringLiteral("Illegal alias reference direction.")});
        }

        if (visiting.contains(alias)) {
            return ThemeResult<QVariant>::failure(
                ThemeError{QString{}, alias, QStringLiteral("Cyclic token alias detected.")});
        }

        const auto found{TokenPath::valueAt(scopeMap(parsed.value.layer), parsed.value.path)};
        if (!found.has_value()) {
            return ThemeResult<QVariant>::failure(
                ThemeError{QString{}, alias, QStringLiteral("Alias target does not exist.")});
        }

        if (!TokenPath::isAlias(*found)) {
            return ThemeResult<QVariant>::success(*found);
        }

        auto nextVisiting{visiting};
        nextVisiting.insert(alias);
        return resolveAlias(found->toString(), parsed.value.layer, nextVisiting);
    }

    ThemeResult<QVariantMap> TokenResolver::resolveMap(const QVariantMap &source,
                                                        TokenLayer layer,
                                                        const QString &path,
                                                        const QSet<QString> &visiting) const
    {
        auto resolved{QVariantMap{}};
        auto iterator{QMapIterator<QString, QVariant>{source}};

        while (iterator.hasNext()) {
            iterator.next();
            const auto childPath{path.isEmpty() ? iterator.key() : path + QLatin1Char('.') + iterator.key()};
            const auto valueResult{resolveValue(iterator.value(), layer, childPath, visiting)};
            if (!valueResult.ok) return ThemeResult<QVariantMap>::failure(valueResult.error);
            resolved.insert(iterator.key(), valueResult.value);
        }

        return ThemeResult<QVariantMap>::success(resolved);
    }

    ThemeResult<QVariantList> TokenResolver::resolveList(const QVariantList &source,
                                                          TokenLayer layer,
                                                          const QString &path,
                                                          const QSet<QString> &visiting) const
    {
        auto resolved{QVariantList{}};
        for (auto index{0}; index < source.size(); ++index) {
            const auto itemPath{QStringLiteral("%1[%2]").arg(path).arg(index)};
            const auto valueResult{resolveValue(source.at(index), layer, itemPath, visiting)};
            if (!valueResult.ok) return ThemeResult<QVariantList>::failure(valueResult.error);
            resolved << valueResult.value;
        }

        return ThemeResult<QVariantList>::success(resolved);
    }

    ThemeResult<QVariant> TokenResolver::resolveValue(const QVariant &value,
                                                       TokenLayer layer,
                                                       const QString &path,
                                                       const QSet<QString> &visiting) const
    {
        if (TokenPath::isAlias(value)) {
            const auto result{resolveAlias(value.toString(), layer, visiting)};
            if (!result.ok) {
                auto error{result.error};
                if (error.path.isEmpty()) error.path = path;
                return ThemeResult<QVariant>::failure(error);
            }
            return result;
        }

        if (QVariant::Map == value.type()) {
            const auto result{resolveMap(value.toMap(), layer, path, visiting)};
            if (!result.ok) return ThemeResult<QVariant>::failure(result.error);
            return ThemeResult<QVariant>::success(QVariant::fromValue(result.value));
        }

        if (QVariant::List == value.type()) {
            const auto result{resolveList(value.toList(), layer, path, visiting)};
            if (!result.ok) return ThemeResult<QVariant>::failure(result.error);
            return ThemeResult<QVariant>::success(QVariant::fromValue(result.value));
        }

        return ThemeResult<QVariant>::success(value);
    }

    const QVariantMap &TokenResolver::scopeMap(TokenLayer layer) const
    {
        if (TokenLayer::Component == layer) return m_scope.component;
        if (TokenLayer::Semantic == layer) return m_scope.semantic;
        return m_scope.primitive;
    }

    bool TokenResolver::allowsReference(TokenLayer from, TokenLayer to) const
    {
        if (TokenLayer::Primitive == from) return false;
        if (TokenLayer::Semantic == from) return TokenLayer::Primitive == to;
        return TokenLayer::Primitive == to || TokenLayer::Semantic == to;
    }
}
