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
        property color transparent: "transparent"

        property color primary50: "#EFF6FF"
        property color primary100: "#DBEAFE"
        property color primary500: "#2F6FEB"
        property color primary600: "#255BCA"
        property color primary700: "#1D4AA6"

        property color primaryDark300: "#6AA1FF"
        property color primaryDark500: "#4C8DFF"
        property color primaryDark600: "#3677DB"

        property color neutral0: "#FFFFFF"
        property color neutral25: "#FAFAFA"
        property color neutral50: "#F5F5F5"
        property color neutral100: "#F0F0F0"
        property color neutral150: "#EFEFEF"
        property color neutral200: "#E0E0E0"
        property color neutral250: "#D6D6D6"
        property color neutral300: "#C8C8C8"
        property color neutral400: "#9A9A9A"
        property color neutral450: "#8A8A8A"
        property color neutral500: "#666666"
        property color neutral600: "#4A4A4A"
        property color neutral700: "#414141"
        property color neutral750: "#363636"
        property color neutral780: "#333333"
        property color neutral850: "#2B2B2B"
        property color neutral900: "#242424"
        property color neutral950: "#1E1E1E"

        property color neutralHover: "#F5F7FA"
        property color neutralPressed: "#ECF0F5"

        property color focusLight: "#80A7E8"
        property color focusDark: "#6AA1FF"

        property color selectionLightBackground: "#D9E7FF"
        property color selectionLightForeground: "#1F3F7A"
        property color selectionDarkBackground: "#355085"

        property color successLight: "#2E7D32"
        property color successDark: "#66BB6A"
        property color warningLight: "#F9A825"
        property color warningDark: "#FFCA28"
        property color dangerLight: "#D32F2F"
        property color dangerDark: "#EF5350"
        property color infoLight: "#1976D2"
        property color infoDark: "#42A5F5"

        property color shadowLight: "#33000000"
        property color shadowDark: "#66000000"
    }

    /**
     * @brief Base font values mapped by semantic themes to roles such as body and title.
     */
    property QtObject font: QtObject {
        property string family: "Microsoft YaHei, Segoe UI, sans-serif"
        property real caption: 8.0
        property real body: 9.0
        property real subtitle: 10.5
        property real title: 12.0
        property real headline: 15.0
        property real lineHeight: 1.25
    }

    /**
     * @brief Spacing scale from which semantic themes derive margin, padding, and spacing tokens.
     */
    property QtObject spacing: QtObject {
        property real xs: 4.0
        property real sm: 6.0
        property real md: 8.0
        property real lg: 12.0
        property real xl: 16.0
    }

    /**
     * @brief Radius scale used by semantic themes.
     */
    property QtObject radius: QtObject {
        property real sm: 2.0
        property real md: 4.0
        property real lg: 8.0
    }

    /**
     * @brief Base values for borders and control sizes.
     */
    property QtObject shape: QtObject {
        property real borderWidth: 1.0
        property real separatorWidth: 1.0
        property real controlHeight: 28.0
        property real iconSize: 16.0
    }

    /**
     * @brief Base values for opacity and animation effects.
     */
    property QtObject effect: QtObject {
        property real disabledLight: 0.45
        property real disabledDark: 0.4
        property int durationFast: 100
        property int durationNormal: 200
        property real shadowRadiusLight: 4.0
        property real shadowRadiusDark: 6.0
        property real shadowOffsetY: 2.0
    }
}
