/**
 * @file VerticalTabBar.qml
 * @brief Single navigation item rendered inside VerticalTabView.
 */

import QtQuick
import QtQuick.Layouts
import QuickTheme 1.0

Item {
    id: root

    /** @brief Resource path of the tab icon. */
    required property string icon

    /** @brief Display text of the tab. */
    required property string text

    /** @brief Whether this item represents the active page. */
    property bool isCurrent: false

    /** @brief Places the selection indicator on the right edge of the rail. */
    property bool isIndicatorOnRight: false

    /** @brief Distance from the tab button to the outer rail border. */
    property real indicatorOffset: 0

    /** @brief Emitted when the user activates the tab. */
    signal clicked()

    Rectangle {
        id: background

        anchors.fill: parent
        color: __private.backgroundColor
        radius: __private.buttonRadius
    }

    Rectangle {
        id: indicator

        x: root.isIndicatorOnRight ? parent.width + root.indicatorOffset - implicitWidth : -root.indicatorOffset
        y: __private.indicatorInset

        implicitWidth: __private.indicatorWidth
        implicitHeight: Math.max(0, parent.height - 2 * __private.indicatorInset)

        color: __private.indicatorColor
        opacity: root.isCurrent ? 1 : 0
        radius: implicitWidth / 2
    }

    ColumnLayout {
        anchors {
            fill: parent
            leftMargin: __private.buttonPaddingHorizontal
            rightMargin: __private.buttonPaddingHorizontal
            topMargin: __private.buttonPaddingVertical
            bottomMargin: __private.buttonPaddingVertical
        }

        spacing: __private.iconTextSpacing

        /** @brief Prevents scaled content from painting over adjacent rail entries. */
        clip: true

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        Image {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: __private.iconSize
            Layout.preferredHeight: __private.iconSize
            Layout.maximumWidth: __private.iconSize
            Layout.maximumHeight: __private.iconSize
            source: root.icon

            sourceSize {
                width: __private.iconSize
                height: __private.iconSize
            }

            fillMode: Image.PreserveAspectFit
            opacity: __private.iconOpacity
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            text: root.text
            color: __private.textColor

            font {
                family: __private.fontFamily
                pixelSize: __private.fontPixelSize
                weight: __private.fontWeight
            }

            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            maximumLineCount: 1
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }

    /** @brief Tracks hover-capable devices only, so touch does not leave a sticky hover state. */
    HoverHandler {
        id: hoverHandler

        acceptedDevices: PointerDevice.Mouse | PointerDevice.Stylus
        cursorShape: Qt.PointingHandCursor

        onHoveredChanged: __private.isHovered = hoverHandler.hovered
    }

    /** @brief Handles activation from mouse, stylus and touch input. */
    TapHandler {
        id: tapHandler

        acceptedDevices: PointerDevice.Mouse | PointerDevice.Stylus | PointerDevice.TouchScreen
        acceptedButtons: Qt.LeftButton

        onTapped: root.clicked()
    }

    QtObject {
        id: __private

        /** @brief Tracks hover from pointer devices that can leave a hover state. */
        property bool isHovered: false

        /** @brief Corner radius of the tab background in design units. */
        readonly property real buttonRadius: QuickKitDef.dp(7)

        /** @brief Horizontal padding inside the tab button in design units. */
        readonly property real buttonPaddingHorizontal: QuickKitDef.dp(2)

        /** @brief Vertical padding inside the tab button in design units. */
        readonly property real buttonPaddingVertical: QuickKitDef.dp(6)

        /** @brief Spacing between the icon and the label in design units. */
        readonly property real iconTextSpacing: QuickKitDef.dp(4)

        /** @brief Preferred icon edge length in design units. */
        readonly property real iconSize: QuickKitDef.dp(21)

        /** @brief Width of the selection indicator in design units. */
        readonly property real indicatorWidth: QuickKitDef.dp(2)

        /** @brief Distance from the indicator to the nearest rail edge in design units. */
        readonly property real indicatorInset: QuickKitDef.dp(14)

        /** @brief Font family resolved from the theme. */
        readonly property string fontFamily: QuickTheme.styleToken("verticalTabBar.font.family",
                                                                   "font.family",
                                                                   "")

        /** @brief Scaled font size in pixels resolved from the theme. */
        readonly property real fontPixelSize: QuickKitDef.sp(QuickTheme.styleToken("verticalTabBar.font.pixelSize",
                                                                                   "font.size.body",
                                                                                   9))

        /** @brief Font weight resolved from the theme. */
        readonly property int fontWeight: QuickTheme.styleToken("verticalTabBar.font.weight",
                                                                "font.weight.demiBold",
                                                                Font.DemiBold)

        /** @brief Text color for the normal state. */
        readonly property color normalTextColor: QuickTheme.styleToken("verticalTabBar.normal.text",
                                                                       "palette.placeholderForeground",
                                                                       "#8A8A8A")

        /** @brief Text color for the hovered state. */
        readonly property color hoveredTextColor: QuickTheme.styleToken("verticalTabBar.hovered.text",
                                                                        "palette.surfaceForeground",
                                                                        "#FFFFFF")

        /** @brief Text color for the selected state. */
        readonly property color selectedTextColor: QuickTheme.styleToken("verticalTabBar.selected.text",
                                                                         "palette.accent",
                                                                         "#2F5F8F")

        /** @brief Background color for the normal state. */
        readonly property color normalBackgroundColor: QuickTheme.styleToken("verticalTabBar.normal.background",
                                                                             "base.color.transparent",
                                                                             "transparent")

        /** @brief Background color for the hovered state. */
        readonly property color hoveredBackgroundColor: QuickTheme.styleToken("verticalTabBar.hovered.background",
                                                                              "palette.controlBackgroundHovered",
                                                                              "#1A1A1A")

        /** @brief Background color for the selected state. */
        readonly property color selectedBackgroundColor: QuickTheme.styleToken("verticalTabBar.selected.background",
                                                                               "palette.selectionBackground",
                                                                               "#1F2F5F8F")

        /** @brief Color of the selection indicator. */
        readonly property color indicatorColor: QuickTheme.styleToken("verticalTabBar.selected.indicator",
                                                                      "palette.accent",
                                                                      "#2F5F8F")

        /** @brief Background color selected by the current interaction state. */
        readonly property color backgroundColor: root.isCurrent ? selectedBackgroundColor
                                                                : (__private.isHovered ? hoveredBackgroundColor
                                                                                       : normalBackgroundColor)

        /** @brief Text color selected by the current interaction state. */
        readonly property color textColor: root.isCurrent ? selectedTextColor
                                                          : (__private.isHovered ? hoveredTextColor
                                                                                 : normalTextColor)

        /** @brief Icon opacity selected by the current interaction state. */
        readonly property real iconOpacity: root.isCurrent ? 1.0 : (__private.isHovered ? 0.9 : 0.75)
    }
}
