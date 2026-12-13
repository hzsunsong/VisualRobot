/**
 * @file tokenschema.cpp
 * @brief Material Design 3 token contract implementation.
 */

#include "QuickTheme/tokenschema.h"

namespace QuickTheme
{
    TokenSchema::TokenSchema()
    {
        addPrimitivePalette();
        addPrimitiveScales();
        addSemanticColors();
        addSemanticTypography();
        addSemanticScales();
    }

    QStringList TokenSchema::requiredPaths(TokenLayer layer) const
    {
        const auto source{TokenLayer::Semantic == layer ? m_semanticTypes : m_primitiveTypes};
        auto paths{source.keys()};
        paths.sort();
        return paths;
    }

    std::optional<TokenType> TokenSchema::expectedType(TokenLayer layer, const QString &path) const
    {
        if (TokenLayer::Component == layer) return {};
        if (TokenLayer::Semantic == layer) {
            const auto found{m_semanticTypes.constFind(path)};
            return m_semanticTypes.constEnd() == found ? std::optional<TokenType>{} : std::optional<TokenType>{*found};
        }

        const auto found{m_primitiveTypes.constFind(path)};
        return m_primitiveTypes.constEnd() == found ? std::optional<TokenType>{} : std::optional<TokenType>{*found};
    }

    void TokenSchema::addPrimitivePalette()
    {
        addPrimitiveColor(QStringLiteral("color.transparent"));
        addPrimitiveColor(QStringLiteral("color.overlay.hover"));

        const auto neutrals{QStringList{QStringLiteral("0"), QStringLiteral("10"), QStringLiteral("25"),
                                        QStringLiteral("50"), QStringLiteral("100"), QStringLiteral("200"),
                                        QStringLiteral("300"), QStringLiteral("400"), QStringLiteral("500"),
                                        QStringLiteral("600"), QStringLiteral("700"), QStringLiteral("800"),
                                        QStringLiteral("900"), QStringLiteral("925"), QStringLiteral("950"),
                                        QStringLiteral("1000")}};
        for (const auto &tone : neutrals) {
            addPrimitiveColor(QStringLiteral("color.neutral.%1").arg(tone));
        }

        const auto families{QStringList{QStringLiteral("primary"), QStringLiteral("secondary"),
                                        QStringLiteral("tertiary"), QStringLiteral("error")}};
        const auto tones{QStringList{QStringLiteral("40"), QStringLiteral("90"),
                                     QStringLiteral("500"), QStringLiteral("600"), QStringLiteral("700")}};
        for (const auto &family : families) {
            for (const auto &tone : tones) {
                addPrimitiveColor(QStringLiteral("color.%1.%2").arg(family, tone));
            }
        }
    }

    void TokenSchema::addPrimitiveScales()
    {
        const auto spacings{QStringList{QStringLiteral("0"), QStringLiteral("1"), QStringLiteral("2"),
                                        QStringLiteral("3"), QStringLiteral("4"), QStringLiteral("5"),
                                        QStringLiteral("6"), QStringLiteral("8"), QStringLiteral("10"),
                                        QStringLiteral("12")}};
        for (const auto &step : spacings) {
            addPrimitiveNumber(QStringLiteral("spacing.%1").arg(step));
        }

        const auto radii{QStringList{QStringLiteral("none"), QStringLiteral("xs"), QStringLiteral("sm"),
                                     QStringLiteral("md"), QStringLiteral("lg"), QStringLiteral("xl"),
                                     QStringLiteral("full")}};
        for (const auto &radius : radii) {
            addPrimitiveNumber(QStringLiteral("radius.%1").arg(radius));
        }

        const auto durations{QStringList{QStringLiteral("short1"), QStringLiteral("short2"),
                                         QStringLiteral("short3"), QStringLiteral("short4"),
                                         QStringLiteral("medium1"), QStringLiteral("medium2"),
                                         QStringLiteral("medium3"), QStringLiteral("medium4"),
                                         QStringLiteral("long1"), QStringLiteral("long2"),
                                         QStringLiteral("long3"), QStringLiteral("long4"),
                                         QStringLiteral("extraLong1"), QStringLiteral("extraLong2"),
                                         QStringLiteral("extraLong3"), QStringLiteral("extraLong4")}};
        for (const auto &duration : durations) {
            addPrimitiveNumber(QStringLiteral("duration.%1").arg(duration));
        }

        const auto fontSizes{QStringList{QStringLiteral("11"), QStringLiteral("12"), QStringLiteral("14"),
                                         QStringLiteral("16"), QStringLiteral("18"), QStringLiteral("20"),
                                         QStringLiteral("22"), QStringLiteral("24"), QStringLiteral("28"),
                                         QStringLiteral("32"), QStringLiteral("36"), QStringLiteral("45"),
                                         QStringLiteral("57")}};
        for (const auto &size : fontSizes) {
            addPrimitiveNumber(QStringLiteral("fontSize.%1").arg(size));
        }

        const auto weights{QStringList{QStringLiteral("regular"), QStringLiteral("medium"), QStringLiteral("bold")}};
        for (const auto &weight : weights) {
            addPrimitiveNumber(QStringLiteral("fontWeight.%1").arg(weight));
        }

        for (auto level{0}; level <= 5; ++level) {
            addPrimitiveNumber(QStringLiteral("elevation.level%1").arg(level));
        }
    }

    void TokenSchema::addSemanticColors()
    {
        const auto roles{QStringList{
            QStringLiteral("primary"), QStringLiteral("onPrimary"),
            QStringLiteral("primaryContainer"), QStringLiteral("onPrimaryContainer"),
            QStringLiteral("secondary"), QStringLiteral("onSecondary"),
            QStringLiteral("secondaryContainer"), QStringLiteral("onSecondaryContainer"),
            QStringLiteral("tertiary"), QStringLiteral("onTertiary"),
            QStringLiteral("tertiaryContainer"), QStringLiteral("onTertiaryContainer"),
            QStringLiteral("error"), QStringLiteral("onError"),
            QStringLiteral("errorContainer"), QStringLiteral("onErrorContainer"),
            QStringLiteral("surface"), QStringLiteral("onSurface"),
            QStringLiteral("surfaceVariant"), QStringLiteral("onSurfaceVariant"),
            QStringLiteral("surfaceContainerLowest"), QStringLiteral("surfaceContainerLow"),
            QStringLiteral("surfaceContainer"), QStringLiteral("surfaceContainerHigh"),
            QStringLiteral("surfaceContainerHighest"), QStringLiteral("surfaceDim"),
            QStringLiteral("surfaceBright"), QStringLiteral("outline"), QStringLiteral("outlineVariant"),
            QStringLiteral("inverseSurface"), QStringLiteral("inverseOnSurface"),
            QStringLiteral("inversePrimary"), QStringLiteral("shadow"), QStringLiteral("scrim")}};

        for (const auto &role : roles) {
            addSemanticColor(QStringLiteral("color.%1").arg(role));
        }
    }

    void TokenSchema::addSemanticTypography()
    {
        addSemanticString(QStringLiteral("fontFamily"));
        addSemanticString(QStringLiteral("fontFamilyMono"));

        const auto levels{QStringList{QStringLiteral("displayLarge"), QStringLiteral("displayMedium"),
                                      QStringLiteral("displaySmall"), QStringLiteral("headlineLarge"),
                                      QStringLiteral("headlineMedium"), QStringLiteral("headlineSmall"),
                                      QStringLiteral("titleLarge"), QStringLiteral("titleMedium"),
                                      QStringLiteral("titleSmall"), QStringLiteral("bodyLarge"),
                                      QStringLiteral("bodyMedium"), QStringLiteral("bodySmall"),
                                      QStringLiteral("labelLarge"), QStringLiteral("labelMedium"),
                                      QStringLiteral("labelSmall")}};

        for (const auto &level : levels) {
            addSemanticNumber(QStringLiteral("typography.%1.size").arg(level));
            addSemanticNumber(QStringLiteral("typography.%1.weight").arg(level));
            addSemanticNumber(QStringLiteral("typography.%1.lineHeight").arg(level));
            addSemanticNumber(QStringLiteral("typography.%1.letterSpacing").arg(level));
        }
    }

    void TokenSchema::addSemanticScales()
    {
        const auto shapes{QStringList{QStringLiteral("none"), QStringLiteral("extraSmall"), QStringLiteral("small"),
                                      QStringLiteral("medium"), QStringLiteral("large"),
                                      QStringLiteral("extraLarge"), QStringLiteral("full")}};
        for (const auto &shape : shapes) {
            addSemanticNumber(QStringLiteral("shape.%1").arg(shape));
        }

        const auto spacings{QStringList{QStringLiteral("xs"), QStringLiteral("sm"), QStringLiteral("md"),
                                        QStringLiteral("lg"), QStringLiteral("xl"), QStringLiteral("xxl")}};
        for (const auto &spacing : spacings) {
            addSemanticNumber(QStringLiteral("spacing.%1").arg(spacing));
        }

        const auto states{QStringList{QStringLiteral("hoverOpacity"), QStringLiteral("focusOpacity"),
                                      QStringLiteral("pressedOpacity"), QStringLiteral("draggedOpacity"),
                                      QStringLiteral("disabledOpacity")}};
        for (const auto &state : states) {
            addSemanticNumber(QStringLiteral("state.%1").arg(state));
        }

        const auto durations{QStringList{QStringLiteral("short1"), QStringLiteral("short2"),
                                         QStringLiteral("short3"), QStringLiteral("short4"),
                                         QStringLiteral("medium1"), QStringLiteral("medium2"),
                                         QStringLiteral("medium3"), QStringLiteral("medium4"),
                                         QStringLiteral("long1"), QStringLiteral("long2"),
                                         QStringLiteral("long3"), QStringLiteral("long4"),
                                         QStringLiteral("extraLong1"), QStringLiteral("extraLong2"),
                                         QStringLiteral("extraLong3"), QStringLiteral("extraLong4")}};
        for (const auto &duration : durations) {
            addSemanticNumber(QStringLiteral("motion.duration.%1").arg(duration));
        }

        const auto easings{QStringList{QStringLiteral("standard"), QStringLiteral("emphasized"),
                                       QStringLiteral("decelerate"), QStringLiteral("accelerate")}};
        for (const auto &easing : easings) {
            addSemanticNumberArray(QStringLiteral("motion.easing.%1").arg(easing));
        }

        for (auto level{0}; level <= 5; ++level) {
            addSemanticNumber(QStringLiteral("elevation.level%1").arg(level));
        }
    }

    void TokenSchema::addPrimitiveColor(const QString &path)
    {
        m_primitiveTypes.insert(path, TokenType::Color);
    }

    void TokenSchema::addPrimitiveNumber(const QString &path)
    {
        m_primitiveTypes.insert(path, TokenType::Number);
    }

    void TokenSchema::addSemanticColor(const QString &path)
    {
        m_semanticTypes.insert(path, TokenType::Color);
    }

    void TokenSchema::addSemanticNumber(const QString &path)
    {
        m_semanticTypes.insert(path, TokenType::Number);
    }

    void TokenSchema::addSemanticString(const QString &path)
    {
        m_semanticTypes.insert(path, TokenType::String);
    }

    void TokenSchema::addSemanticNumberArray(const QString &path)
    {
        m_semanticTypes.insert(path, TokenType::NumberArray);
    }
}
