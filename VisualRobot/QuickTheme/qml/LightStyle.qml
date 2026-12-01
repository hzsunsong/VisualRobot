/**
 * @file LightStyle.qml
 * @brief Semantic token set for the built-in light theme.
 */

import QtQuick

QtObject {
    id: root

    /** @brief Base values from which semantic tokens are derived. */
    readonly property QtObject base: ThemeBase {}

    /** @brief Theme name used for registration and selection. */
    property string name: "light"

    /**
     * @brief Semantic color set referenced by controls by default.
     */
    property QtObject palette: QtObject {
        property color windowBackground: base.color.neutral25
        property color windowForeground: base.color.neutral900
        property color surface: base.color.neutral0
        property color surfaceVariant: base.color.neutral100
        property color surfaceForeground: base.color.neutral900
        property color surfaceSecondaryForeground: base.color.neutral500
        property color controlBackground: base.color.neutral0
        property color controlBackgroundHovered: base.color.neutralHover
        property color controlBackgroundPressed: base.color.neutralPressed
        property color controlForeground: base.color.neutral900
        property color controlBorder: base.color.neutral250
        property color controlBorderFocused: base.color.primary500
        property color accent: base.color.primary500
        property color accentHovered: base.color.primary600
        property color accentPressed: base.color.primary700
        property color accentForeground: base.color.neutral0
        property color disabledBackground: base.color.neutral150
        property color disabledForeground: base.color.neutral400
        property color placeholderForeground: base.color.neutral400
        property color focusRing: base.color.focusLight
        property color selectionBackground: base.color.selectionLightBackground
        property color selectionForeground: base.color.selectionLightForeground
        property color divider: base.color.neutral200
        property color negative: base.color.dangerLight
        property color warning: base.color.warningLight
        property color positive: base.color.successLight
        property color info: base.color.infoLight
    }

    /**
     * @brief Font roles that replace hard-coded font sizes in controls.
     */
    property QtObject font: QtObject {
        property string family: base.font.family

        property QtObject size: QtObject {
            property real caption: base.font.caption
            property real body: base.font.body
            property real subtitle: base.font.subtitle
            property real title: base.font.title
            property real headline: base.font.headline
        }

        property QtObject weight: QtObject {
            property int regular: Font.Normal
            property int medium: Font.Medium
            property int bold: Font.Bold
        }

        property real lineHeight: base.font.lineHeight
    }

    /**
     * @brief Metric roles that centralize control layout values.
     */
    property QtObject metric: QtObject {
        property real spacing: base.spacing.sm
        property real margin: base.spacing.md
        property real padding: base.spacing.md
        property real radius: base.radius.md
        property real borderWidth: base.shape.borderWidth
        property real separatorWidth: base.shape.separatorWidth
        property real controlHeight: base.shape.controlHeight
        property real iconSize: base.shape.iconSize
    }

    /**
     * @brief Effect roles that centralize shadow, opacity, and animation values.
     */
    property QtObject effect: QtObject {
        property color shadowColor: base.color.shadowLight
        property real shadowRadius: base.effect.shadowRadiusLight
        property real shadowOffsetX: 0.0
        property real shadowOffsetY: base.effect.shadowOffsetY
        property real disabledOpacity: base.effect.disabledLight
        property int durationFast: base.effect.durationFast
        property int durationNormal: base.effect.durationNormal
    }

    /**
     * @brief Component-level overrides; uncovered styles come from semantic tokens.
     */
    property var componentOverrides: ({})
}
