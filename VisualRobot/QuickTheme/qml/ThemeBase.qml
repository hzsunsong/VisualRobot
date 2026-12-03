/**
 * @file ThemeBase.qml
 * @brief Shared base tokens from which semantic theme tokens are derived.
 *
 * This file only holds theme-agnostic values such as the neutral color ramp,
 * typography, and layout scales. Theme-specific color families (accent ramp,
 * status colors, selection colors) and theme-specific effect values live in
 * the individual style files, so adding a new theme never grows this file.
 */

import QtQuick

QtObject {
    id: root

    /**
     * @brief Shared color values that semantic themes map to specific purposes.
     */
    property QtObject color: QtObject {
        /** @brief Fully transparent color. */
        property color transparent: "transparent"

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
     * @brief Base values for animation effects shared by every theme.
     */
    property QtObject effect: QtObject {
        /** @brief Duration of fast animations. */
        property int durationFast: 100

        /** @brief Duration of normal animations. */
        property int durationNormal: 200

        /** @brief Vertical shadow offset. */
        property real shadowOffsetY: 2.0
    }
}
