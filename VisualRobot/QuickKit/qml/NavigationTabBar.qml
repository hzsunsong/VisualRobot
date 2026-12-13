/**
 * @file NavigationTabBar.qml
 * @brief Single navigation item rendered inside NavigationTabView.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QuickKit 1.0
import QuickTheme 1.0

Item {
    id: root

    /** @brief Resource path of the tab icon. */
    required property string icon

    /** @brief Display text of the tab. */
    required property string text

    /** @brief Whether this item represents the active page. */
    property bool isCurrent: false

    /**
     * @brief Edge that owns the navigation tab bar.
     * @note 0 is Left, 1 is Top, 2 is Right and 3 is Bottom before TabView is introduced.
     */
    property int tabPosition: 0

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

        x: __private.isLeftIndicator ? -root.x
                                     : (__private.isRightIndicator ? root.parent.width - width - root.x
                                                                   : (root.parent.width - width) / 2)

        y: __private.isTopIndicator ? -root.y
                                    : (__private.isBottomIndicator ? root.parent.height - height - root.y
                                                                   : __private.indicatorInset)

        width: __private.isHorizontalIndicator ? parent.width - 2 * __private.indicatorInset
                                               : __private.indicatorWidth

        height: __private.isHorizontalIndicator ? __private.indicatorWidth
                                                : parent.height - 2 * __private.indicatorInset

        color: __private.indicatorColor
        opacity: root.isCurrent ? 1 : 0
        radius: __private.indicatorWidth / 2
    }

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: __private.buttonPaddingHorizontal
            rightMargin: __private.buttonPaddingHorizontal
        }

        spacing: __private.iconTextSpacing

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

            layer.enabled: true
            layer.smooth: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: __private.iconColor
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            text: root.text
            color: __private.textColor

            font {
                family: QuickTheme.token("fontFamily")
                pixelSize: __private.fontPixelSize
                weight: __private.fontWeight
            }

            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            maximumLineCount: 1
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
        readonly property real buttonPaddingVertical: QuickKitDef.dp(7)

        /** @brief Spacing between the icon and the label in design units. */
        readonly property real iconTextSpacing: QuickKitDef.dp(5)

        /** @brief Preferred icon edge length in design units. */
        readonly property real iconSize: QuickKitDef.dp(21)

        /** @brief Width or thickness of the selection indicator in design units. */
        readonly property real indicatorWidth: QuickKitDef.dp(2)

        /** @brief Distance from the indicator to the outer tab edges in design units. */
        readonly property real indicatorInset: QuickKitDef.dp(14)

        /** @brief Scaled font size in pixels resolved from the theme. */
        readonly property real fontPixelSize: QuickKitDef.sp(QuickTheme.token("typography.labelMedium.size"))

        /** @brief Font weight inherited from the prototype body text. */
        readonly property int fontWeight: QuickTheme.token("typography.bodyMedium.weight")

        /** @brief Whether the tab bar is placed on the left or right edge. */
        readonly property bool isVerticalBar: root.tabPosition === 0 || root.tabPosition === 2

        /** @brief Whether the indicator is placed on the page-facing edge of a left bar. */
        readonly property bool isLeftIndicator: root.tabPosition === 0

        /** @brief Whether the indicator is placed on the page-facing edge of a right bar. */
        readonly property bool isRightIndicator: root.tabPosition === 2

        /** @brief Whether the indicator is placed on the page-facing edge of a top bar. */
        readonly property bool isTopIndicator: root.tabPosition === 1

        /** @brief Whether the indicator is placed on the page-facing edge of a bottom bar. */
        readonly property bool isBottomIndicator: root.tabPosition === 3

        /** @brief Whether the indicator is a horizontal line for a top or bottom bar. */
        readonly property bool isHorizontalIndicator: root.tabPosition === 1 || root.tabPosition === 3

        /** @brief Text color for the normal state. */
        readonly property color normalTextColor: QuickTheme.token("verticalTab.normalText",
                                                                  QuickTheme.token("color.onSurfaceVariant"))

        /** @brief Text color for the hovered state. */
        readonly property color hoveredTextColor: QuickTheme.token("color.onSurface")

        /** @brief Text color for the selected state. */
        readonly property color selectedTextColor: QuickTheme.token("color.primary")

        /** @brief Background color for the normal state. */
        readonly property color normalBackgroundColor: QuickTheme.token("verticalTab.normalBackground",
                                                                       "transparent")

        /** @brief Background color for the hovered state. */
        readonly property color hoveredBackgroundColor: QuickTheme.token("verticalTab.hoveredBackground",
                                                                        QuickTheme.token("color.surfaceContainer"))

        /** @brief Background color for the selected state. */
        readonly property color selectedBackgroundColor: QuickTheme.token("color.secondaryContainer")

        /** @brief Color of the selection indicator. */
        readonly property color indicatorColor: QuickTheme.token("color.primary")

        /** @brief Background color selected by the current interaction state. */
        readonly property color backgroundColor: root.isCurrent ? selectedBackgroundColor
                                                                : (__private.isHovered ? hoveredBackgroundColor
                                                                                       : normalBackgroundColor)

        /** @brief Text color selected by the current interaction state. */
        readonly property color textColor: root.isCurrent ? selectedTextColor
                                                          : (__private.isHovered ? hoveredTextColor
                                                                                 : normalTextColor)

        /** @brief Icon color follows the text color because the prototype icons use currentColor. */
        readonly property color iconColor: __private.textColor
    }
}
