/**
 * @file ThemeBase.qml
 * @brief Base design tokens from which semantic theme tokens are derived.
 */

import QtQuick

QtObject {
    id: root

    /**
     * @brief Raw color values that semantic themes map to specific purposes.
     */
    property QtObject color: QtObject {
        /** @brief Fully transparent color. */
        property color transparent: "transparent"

        /** @brief Primary color at 50 percent intensity. */
        property color primary50: "#EFF6FF"

        /** @brief Primary color at 100 percent intensity. */
        property color primary100: "#DBEAFE"

        /** @brief Primary color at 500 percent intensity. */
        property color primary500: "#2F6FEB"

        /** @brief Primary color at 600 percent intensity. */
        property color primary600: "#255BCA"

        /** @brief Primary color at 700 percent intensity. */
        property color primary700: "#1D4AA6"

        /** @brief Dark-theme primary color at 300 percent intensity. */
        property color primaryDark300: "#6AA1FF"

        /** @brief Dark-theme primary color at 500 percent intensity. */
        property color primaryDark500: "#4C8DFF"

        /** @brief Dark-theme primary color at 600 percent intensity. */
        property color primaryDark600: "#3677DB"

        /** @brief Neutral color at 0 percent intensity. */
        property color neutral0: "#FFFFFF"

        /** @brief Neutral color at 25 percent intensity. */
        property color neutral25: "#FAFAFA"

        /** @brief Neutral color at 50 percent intensity. */
        property color neutral50: "#F5F5F5"

        /** @brief Neutral color at 100 percent intensity. */
        property color neutral100: "#F0F0F0"

        /** @brief Neutral color at 150 percent intensity. */
        property color neutral150: "#EFEFEF"

        /** @brief Neutral color at 200 percent intensity. */
        property color neutral200: "#E0E0E0"

        /** @brief Neutral color at 250 percent intensity. */
        property color neutral250: "#D6D6D6"

        /** @brief Neutral color at 300 percent intensity. */
        property color neutral300: "#C8C8C8"

        /** @brief Neutral color at 400 percent intensity. */
        property color neutral400: "#9A9A9A"

        /** @brief Neutral color at 450 percent intensity. */
        property color neutral450: "#8A8A8A"

        /** @brief Neutral color at 500 percent intensity. */
        property color neutral500: "#666666"

        /** @brief Neutral color at 600 percent intensity. */
        property color neutral600: "#4A4A4A"

        /** @brief Neutral color at 700 percent intensity. */
        property color neutral700: "#414141"

        /** @brief Neutral color at 750 percent intensity. */
        property color neutral750: "#363636"

        /** @brief Neutral color at 780 percent intensity. */
        property color neutral780: "#333333"

        /** @brief Neutral color at 850 percent intensity. */
        property color neutral850: "#2B2B2B"

        /** @brief Neutral color at 900 percent intensity. */
        property color neutral900: "#242424"

        /** @brief Neutral color at 950 percent intensity. */
        property color neutral950: "#1E1E1E"

        /** @brief Neutral color used for hover states. */
        property color neutralHover: "#F5F7FA"

        /** @brief Neutral color used for pressed states. */
        property color neutralPressed: "#ECF0F5"

        /** @brief Focus ring color for light themes. */
        property color focusLight: "#80A7E8"

        /** @brief Focus ring color for dark themes. */
        property color focusDark: "#6AA1FF"

        /** @brief Selection background color for light themes. */
        property color selectionLightBackground: "#D9E7FF"

        /** @brief Selection foreground color for light themes. */
        property color selectionLightForeground: "#1F3F7A"

        /** @brief Selection background color for dark themes. */
        property color selectionDarkBackground: "#355085"

        /** @brief Success color for light themes. */
        property color successLight: "#2E7D32"

        /** @brief Success color for dark themes. */
        property color successDark: "#66BB6A"

        /** @brief Warning color for light themes. */
        property color warningLight: "#F9A825"

        /** @brief Warning color for dark themes. */
        property color warningDark: "#FFCA28"

        /** @brief Danger color for light themes. */
        property color dangerLight: "#D32F2F"

        /** @brief Danger color for dark themes. */
        property color dangerDark: "#EF5350"

        /** @brief Information color for light themes. */
        property color infoLight: "#1976D2"

        /** @brief Information color for dark themes. */
        property color infoDark: "#42A5F5"

        /** @brief Shadow color for light themes. */
        property color shadowLight: "#33000000"

        /** @brief Shadow color for dark themes. */
        property color shadowDark: "#66000000"
    }

    /**
     * @brief Base font values mapped by semantic themes to roles such as body and title.
     */
    property QtObject font: QtObject {
        /** @brief Default font family. */
        property string family: "Microsoft YaHei, Segoe UI, sans-serif"

        /** @brief Caption font size in design pixels. */
        property real caption: 8.0

        /** @brief Body font size in design pixels. */
        property real body: 9.0

        /** @brief Subtitle font size in design pixels. */
        property real subtitle: 10.5

        /** @brief Title font size in design pixels. */
        property real title: 12.0

        /** @brief Headline font size in design pixels. */
        property real headline: 15.0

        /** @brief Line-height multiplier. */
        property real lineHeight: 1.25
    }

    /**
     * @brief Spacing scale from which semantic themes derive margin, padding, and spacing tokens.
     */
    property QtObject spacing: QtObject {
        /** @brief Extra-small spacing value. */
        property real xs: 4.0

        /** @brief Small spacing value. */
        property real sm: 6.0

        /** @brief Medium spacing value. */
        property real md: 8.0

        /** @brief Large spacing value. */
        property real lg: 12.0

        /** @brief Extra-large spacing value. */
        property real xl: 16.0
    }

    /**
     * @brief Radius scale used by semantic themes.
     */
    property QtObject radius: QtObject {
        /** @brief Small corner radius. */
        property real sm: 2.0

        /** @brief Medium corner radius. */
        property real md: 4.0

        /** @brief Large corner radius. */
        property real lg: 8.0
    }

    /**
     * @brief Base values for borders and control sizes.
     */
    property QtObject shape: QtObject {
        /** @brief Base border width. */
        property real borderWidth: 1.0

        /** @brief Base separator width. */
        property real separatorWidth: 1.0

        /** @brief Base control height. */
        property real controlHeight: 28.0

        /** @brief Base icon edge length. */
        property real iconSize: 16.0
    }

    /**
     * @brief Base values for opacity and animation effects.
     */
    property QtObject effect: QtObject {
        /** @brief Disabled opacity for light themes. */
        property real disabledLight: 0.45

        /** @brief Disabled opacity for dark themes. */
        property real disabledDark: 0.4

        /** @brief Duration of fast animations. */
        property int durationFast: 100

        /** @brief Duration of normal animations. */
        property int durationNormal: 200

        /** @brief Shadow radius for light themes. */
        property real shadowRadiusLight: 4.0

        /** @brief Shadow radius for dark themes. */
        property real shadowRadiusDark: 6.0

        /** @brief Vertical shadow offset. */
        property real shadowOffsetY: 2.0
    }
}
