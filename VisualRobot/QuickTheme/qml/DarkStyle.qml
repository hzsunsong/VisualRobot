/**
 * @file DarkStyle.qml
 * @brief Semantic token set for the built-in dark theme.
 *
 * Theme-specific color families (hue, status, selection) are declared in this
 * file so that adding a new theme never grows the shared ThemeBase; the base
 * only keeps theme-agnostic ramps such as the neutral scale.
 */

import QtQuick

QtObject {
    id: root

    /** @brief Base values from which semantic tokens are derived. */
    readonly property QtObject base: ThemeBase {}

    /** @brief Theme name used for registration and selection. */
    property string name: "dark"

    /**
     * @brief Accent color family ramp for this theme.
     */
    property QtObject hue: QtObject {
        /** @brief Accent color at 300 percent intensity, tuned for dark surfaces. */
        property color c300: "#6AA1FF"

        /** @brief Accent color at 500 percent intensity, tuned for dark surfaces. */
        property color c500: "#4C8DFF"

        /** @brief Accent color at 600 percent intensity, tuned for dark surfaces. */
        property color c600: "#3677DB"
    }

    /**
     * @brief Status color family for this theme.
     */
    property QtObject status: QtObject {
        /** @brief Color used for positive states. */
        property color success: "#66BB6A"

        /** @brief Color used for warning states. */
        property color warning: "#FFCA28"

        /** @brief Color used for negative states. */
        property color danger: "#EF5350"

        /** @brief Color used for informational states. */
        property color info: "#42A5F5"
    }

    /**
     * @brief Selection color family for this theme.
     */
    property QtObject selection: QtObject {
        /** @brief Background color of selected items. */
        property color background: "#355085"

        /** @brief Foreground color of selected items. */
        property color foreground: root.base.color.neutral0
    }

    /**
     * @brief Semantic color set referenced by controls by default.
     */
    property QtObject palette: QtObject {
        /** @brief Application window background color. */
        property color windowBackground: root.base.color.neutral950

        /** @brief Application window foreground color. */
        property color windowForeground: root.base.color.neutral50

        /** @brief Primary surface color. */
        property color surface: root.base.color.neutral850

        /** @brief Alternative surface color. */
        property color surfaceVariant: root.base.color.neutral750

        /** @brief Foreground color used on primary surfaces. */
        property color surfaceForeground: root.base.color.neutral50

        /** @brief Secondary foreground color used on surfaces. */
        property color surfaceSecondaryForeground: root.base.color.neutral300

        /** @brief Background color of controls. */
        property color controlBackground: root.base.color.neutral850

        /** @brief Control background color on hover. */
        property color controlBackgroundHovered: root.base.color.neutral750

        /** @brief Control background color when pressed. */
        property color controlBackgroundPressed: root.base.color.neutral700

        /** @brief Foreground color of controls. */
        property color controlForeground: root.base.color.neutral50

        /** @brief Default border color of controls. */
        property color controlBorder: root.base.color.neutral600

        /** @brief Border color of focused controls. */
        property color controlBorderFocused: root.hue.c500

        /** @brief Primary accent color. */
        property color accent: root.hue.c500

        /** @brief Accent color on hover. */
        property color accentHovered: root.hue.c300

        /** @brief Accent color when pressed. */
        property color accentPressed: root.hue.c600

        /** @brief Foreground color placed on accent surfaces. */
        property color accentForeground: root.base.color.neutral0

        /** @brief Background color of disabled controls. */
        property color disabledBackground: root.base.color.neutral780

        /** @brief Foreground color of disabled controls. */
        property color disabledForeground: root.base.color.neutral450

        /** @brief Foreground color of placeholder text. */
        property color placeholderForeground: root.base.color.neutral450

        /** @brief Color of the focus ring. */
        property color focusRing: root.hue.c300

        /** @brief Background color of selected items. */
        property color selectionBackground: root.selection.background

        /** @brief Foreground color of selected items. */
        property color selectionForeground: root.selection.foreground

        /** @brief Color of divider lines. */
        property color divider: root.base.color.neutral600

        /** @brief Color used for negative states. */
        property color negative: root.status.danger

        /** @brief Color used for warning states. */
        property color warning: root.status.warning

        /** @brief Color used for positive states. */
        property color positive: root.status.success

        /** @brief Color used for informational states. */
        property color info: root.status.info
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
        property color shadowColor: "#66000000"

        /** @brief Shadow radius. */
        property real shadowRadius: 6.0

        /** @brief Horizontal shadow offset. */
        property real shadowOffsetX: 0.0

        /** @brief Vertical shadow offset. */
        property real shadowOffsetY: root.base.effect.shadowOffsetY

        /** @brief Opacity used for disabled elements. */
        property real disabledOpacity: 0.4

        /** @brief Duration of fast animations. */
        property int durationFast: root.base.effect.durationFast

        /** @brief Duration of normal animations. */
        property int durationNormal: root.base.effect.durationNormal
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
                pixelSize: 11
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
