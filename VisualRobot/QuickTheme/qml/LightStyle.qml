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
        /** @brief Application window background color. */
        property color windowBackground: root.base.color.neutral25

        /** @brief Application window foreground color. */
        property color windowForeground: root.base.color.neutral900

        /** @brief Primary surface color. */
        property color surface: root.base.color.neutral0

        /** @brief Alternative surface color. */
        property color surfaceVariant: root.base.color.neutral100

        /** @brief Foreground color used on primary surfaces. */
        property color surfaceForeground: root.base.color.neutral900

        /** @brief Secondary foreground color used on surfaces. */
        property color surfaceSecondaryForeground: root.base.color.neutral500

        /** @brief Background color of controls. */
        property color controlBackground: root.base.color.neutral0

        /** @brief Control background color on hover. */
        property color controlBackgroundHovered: root.base.color.neutralHover

        /** @brief Control background color when pressed. */
        property color controlBackgroundPressed: root.base.color.neutralPressed

        /** @brief Foreground color of controls. */
        property color controlForeground: root.base.color.neutral900

        /** @brief Default border color of controls. */
        property color controlBorder: root.base.color.neutral250

        /** @brief Border color of focused controls. */
        property color controlBorderFocused: root.base.color.primary500

        /** @brief Primary accent color. */
        property color accent: root.base.color.primary500

        /** @brief Accent color on hover. */
        property color accentHovered: root.base.color.primary600

        /** @brief Accent color when pressed. */
        property color accentPressed: root.base.color.primary700

        /** @brief Foreground color placed on accent surfaces. */
        property color accentForeground: root.base.color.neutral0

        /** @brief Background color of disabled controls. */
        property color disabledBackground: root.base.color.neutral150

        /** @brief Foreground color of disabled controls. */
        property color disabledForeground: root.base.color.neutral400

        /** @brief Foreground color of placeholder text. */
        property color placeholderForeground: root.base.color.neutral400

        /** @brief Color of the focus ring. */
        property color focusRing: root.base.color.focusLight

        /** @brief Background color of selected items. */
        property color selectionBackground: root.base.color.selectionLightBackground

        /** @brief Foreground color of selected items. */
        property color selectionForeground: root.base.color.selectionLightForeground

        /** @brief Color of divider lines. */
        property color divider: root.base.color.neutral200

        /** @brief Color used for negative states. */
        property color negative: root.base.color.dangerLight

        /** @brief Color used for warning states. */
        property color warning: root.base.color.warningLight

        /** @brief Color used for positive states. */
        property color positive: root.base.color.successLight

        /** @brief Color used for informational states. */
        property color info: root.base.color.infoLight
    }

    /**
     * @brief Font roles that replace hard-coded font sizes in controls.
     */
    property QtObject font: QtObject {
        /** @brief Default font family. */
        property string family: root.base.font.family

        /**
         * @brief Font size roles.
         */
        property QtObject size: QtObject {
            /** @brief Caption font size. */
            property real caption: root.base.font.caption

            /** @brief Body font size. */
            property real body: root.base.font.body

            /** @brief Subtitle font size. */
            property real subtitle: root.base.font.subtitle

            /** @brief Title font size. */
            property real title: root.base.font.title

            /** @brief Headline font size. */
            property real headline: root.base.font.headline
        }

        /**
         * @brief Font weight roles.
         */
        property QtObject weight: QtObject {
            /** @brief Regular font weight. */
            property int regular: Font.Normal

            /** @brief Medium font weight. */
            property int medium: Font.Medium

            /** @brief Semi-bold font weight. */
            property int demiBold: Font.DemiBold

            /** @brief Bold font weight. */
            property int bold: Font.Bold
        }

        /** @brief Line-height multiplier. */
        property real lineHeight: root.base.font.lineHeight
    }

    /**
     * @brief Metric roles that centralize control layout values.
     */
    property QtObject metric: QtObject {
        /** @brief Default spacing between items. */
        property real spacing: root.base.spacing.sm

        /** @brief Default outer margin. */
        property real margin: root.base.spacing.md

        /** @brief Default inner padding. */
        property real padding: root.base.spacing.md

        /** @brief Default corner radius. */
        property real radius: root.base.radius.md

        /** @brief Default border width. */
        property real borderWidth: root.base.shape.borderWidth

        /** @brief Default separator width. */
        property real separatorWidth: root.base.shape.separatorWidth

        /** @brief Default control height. */
        property real controlHeight: root.base.shape.controlHeight

        /** @brief Default icon edge length. */
        property real iconSize: root.base.shape.iconSize
    }

    /**
     * @brief Effect roles that centralize shadow, opacity, and animation values.
     */
    property QtObject effect: QtObject {
        /** @brief Shadow color. */
        property color shadowColor: root.base.color.shadowLight

        /** @brief Shadow radius. */
        property real shadowRadius: root.base.effect.shadowRadiusLight

        /** @brief Horizontal shadow offset. */
        property real shadowOffsetX: 0.0

        /** @brief Vertical shadow offset. */
        property real shadowOffsetY: root.base.effect.shadowOffsetY

        /** @brief Opacity used for disabled elements. */
        property real disabledOpacity: root.base.effect.disabledLight

        /** @brief Duration of fast animations. */
        property int durationFast: root.base.effect.durationFast

        /** @brief Duration of normal animations. */
        property int durationNormal: root.base.effect.durationNormal
    }

    /**
     * @brief Component-level overrides; uncovered styles come from semantic tokens.
     */
    property var componentOverrides: ({})
}
