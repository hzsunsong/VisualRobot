/**
 * @file DarkStyle.qml
 * @brief Semantic token set for the built-in dark theme.
 */

import QtQuick

QtObject {
    id: root

    /** @brief Base values from which semantic tokens are derived. */
    readonly property QtObject base: ThemeBase {}

    /** @brief Theme name used for registration and selection. */
    property string name: "dark"

    /**
     * @brief Semantic color set referenced by controls by default.
     */
    property QtObject palette: QtObject {
        property color windowBackground: base.color.neutral950
        property color windowForeground: base.color.neutral50
        property color surface: base.color.neutral850
        property color surfaceVariant: base.color.neutral750
        property color surfaceForeground: base.color.neutral50
        property color surfaceSecondaryForeground: base.color.neutral300
        property color controlBackground: base.color.neutral850
        property color controlBackgroundHovered: base.color.neutral750
        property color controlBackgroundPressed: base.color.neutral700
        property color controlForeground: base.color.neutral50
        property color controlBorder: base.color.neutral600
        property color controlBorderFocused: base.color.primaryDark500
        property color accent: base.color.primaryDark500
        property color accentHovered: base.color.primaryDark300
        property color accentPressed: base.color.primaryDark600
        property color accentForeground: base.color.neutral0
        property color disabledBackground: base.color.neutral780
        property color disabledForeground: base.color.neutral450
        property color placeholderForeground: base.color.neutral450
        property color focusRing: base.color.focusDark
        property color selectionBackground: base.color.selectionDarkBackground
        property color selectionForeground: base.color.neutral0
        property color divider: base.color.neutral600
        property color negative: base.color.dangerDark
        property color warning: base.color.warningDark
        property color positive: base.color.successDark
        property color info: base.color.infoDark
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
        property color shadowColor: base.color.shadowDark
        property real shadowRadius: base.effect.shadowRadiusDark
        property real shadowOffsetX: 0.0
        property real shadowOffsetY: base.effect.shadowOffsetY
        property real disabledOpacity: base.effect.disabledDark
        property int durationFast: base.effect.durationFast
        property int durationNormal: base.effect.durationNormal
    }

    /**
     * @brief Component-level overrides; uncovered styles come from semantic tokens.
     */
    property var componentOverrides: ({
        verticalTabView: {
            background: "#0C131D",
            border: "#263646",
            separator: "#1F94A4B8"
        },

        verticalTabBar: {
            font: {
                pointSize: 11
            },

            normal: {
                text: "#65778A",
                background: "transparent"
            },

            hovered: {
                text: "#E7EDF4",
                background: "#09FFFFFF"
            },

            selected: {
                text: "#2F5F8F",
                background: "#1F2F5F8F",
                indicator: "#2F5F8F"
            }
        }
    })
}
