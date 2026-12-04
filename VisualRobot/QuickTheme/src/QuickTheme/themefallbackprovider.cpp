/**
 * @file themefallbackprovider.cpp
 * @brief Hardcoded safety theme implementation.
 */

#include <QVariantList>

#include "QuickTheme/themefallbackprovider.h"
#include "QuickTheme/tokenpath.h"
#include "QuickTheme/tokenschema.h"

namespace QuickTheme
{
    FallbackThemeProvider::FallbackThemeProvider()
    {
        const auto schema{TokenSchema{}};
        const auto primitivePaths{schema.requiredPaths(TokenLayer::Primitive)};
        for (const auto &path : primitivePaths) {
            m_primitive = withValue(m_primitive, TokenPath::parts(path), 0, primitiveValue(path));
        }

        const auto semanticPaths{schema.requiredPaths(TokenLayer::Semantic)};
        for (const auto &path : semanticPaths) {
            m_semantic = withValue(m_semantic, TokenPath::parts(path), 0, semanticValue(path));
        }

        m_theme.name = QStringLiteral("Fallback");
        m_theme.primitive = m_primitive;
        m_theme.semantic = m_semantic;
        m_table = TokenTable{m_theme};
    }

    const ResolvedTheme &FallbackThemeProvider::theme() const
    {
        return m_theme;
    }

    QVariant FallbackThemeProvider::defaultValue(const QString &path) const
    {
        const auto found{m_table.find(path)};
        return found.has_value() ? *found : QVariant{QString{}};
    }

    QVariantMap FallbackThemeProvider::withValue(const QVariantMap &source,
                                                  const QStringList &segments,
                                                  int index,
                                                  const QVariant &value) const
    {
        auto result{source};
        if (segments.isEmpty() || index < 0 || index >= segments.size()) return result;

        const auto key{segments.at(index)};
        if (index == segments.size() - 1) {
            result.insert(key, value);
            return result;
        }

        const auto child{withValue(result.value(key).toMap(), segments, index + 1, value)};
        result.insert(key, QVariant::fromValue(child));
        return result;
    }

    QVariant FallbackThemeProvider::primitiveValue(const QString &path) const
    {
        if (path.startsWith(QStringLiteral("color."))) {
            if (path.endsWith(QStringLiteral("transparent"))) {
                return QVariant{QStringLiteral("#00000000")};
            }
            if (path.contains(QStringLiteral("neutral.1000")) || path.contains(QStringLiteral("shadow"))) {
                return QVariant{QStringLiteral("#000000")};
            }
            return QVariant{QStringLiteral("#FFFFFF")};
        }

        if (path.startsWith(QStringLiteral("spacing."))) return QVariant{8.0};
        if (path.startsWith(QStringLiteral("radius."))) return QVariant{4.0};
        if (path.startsWith(QStringLiteral("duration."))) return QVariant{200.0};
        if (path.startsWith(QStringLiteral("fontSize."))) return QVariant{14.0};
        if (path.startsWith(QStringLiteral("fontWeight."))) return QVariant{400.0};

        if (path.startsWith(QStringLiteral("elevation.level"))) {
            const auto level{path.mid(QStringLiteral("elevation.level").size()).toInt()};
            return QVariant{static_cast<double>(level)};
        }

        return QVariant{0.0};
    }

    QVariant FallbackThemeProvider::semanticValue(const QString &path) const
    {
        if (path.startsWith(QStringLiteral("color."))) {
            if (path.contains(QStringLiteral("shadow")) || path.contains(QStringLiteral("scrim"))) {
                return QVariant{QStringLiteral("#000000")};
            }
            if (path.startsWith(QStringLiteral("color.on"))) {
                return QVariant{QStringLiteral("#FFFFFF")};
            }
            if (path.contains(QStringLiteral("Container"))) {
                return QVariant{QStringLiteral("#3A3A3A")};
            }
            if (path.contains(QStringLiteral("surface"))) {
                return QVariant{QStringLiteral("#1E1E1E")};
            }
            if (path.contains(QStringLiteral("outline"))) {
                return QVariant{QStringLiteral("#5F6368")};
            }
            return QVariant{QStringLiteral("#8AB4F8")};
        }

        if (QStringLiteral("fontFamily") == path) {
            return QVariant{QStringLiteral("Microsoft YaHei, Segoe UI, sans-serif")};
        }
        if (QStringLiteral("fontFamilyMono") == path) {
            return QVariant{QStringLiteral("Consolas, monospace")};
        }

        if (path.startsWith(QStringLiteral("typography."))) {
            if (path.endsWith(QStringLiteral(".weight"))) return QVariant{400.0};
            if (path.endsWith(QStringLiteral(".letterSpacing"))) return QVariant{0.0};
            if (path.endsWith(QStringLiteral(".lineHeight"))) return QVariant{20.0};
            return QVariant{14.0};
        }

        if (path.startsWith(QStringLiteral("motion.easing."))) {
            return QVariant::fromValue(QVariantList{0.2, 0.0, 0.0, 1.0});
        }

        if (path.startsWith(QStringLiteral("state."))) return QVariant{0.12};
        if (path.startsWith(QStringLiteral("shape."))) return QVariant{4.0};
        if (path.startsWith(QStringLiteral("spacing."))) return QVariant{8.0};
        if (path.startsWith(QStringLiteral("duration."))) return QVariant{200.0};

        if (path.startsWith(QStringLiteral("elevation.level"))) {
            const auto level{path.mid(QStringLiteral("elevation.level").size()).toInt()};
            return QVariant{static_cast<double>(level)};
        }

        return QVariant{0.0};
    }
}
