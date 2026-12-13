/**
 * @file DocumentTabBar.qml
 * @brief Single document-style tab rendered inside a document tab bar.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QuickKit 1.0
import QuickTheme 1.0

Item {
    id: root

    /** @brief Resource path of the tab icon; an empty value hides the icon. */
    required property string icon

    /** @brief Display text of the tab. */
    required property string text

    /** @brief Whether this item represents the active page. */
    property bool isCurrent: false

    /** @brief Whether the tab exposes a close action in the view. */
    property bool isClosable: false

    /** @brief Emitted when the user activates the tab. */
    signal clicked()

    /** @brief Emitted when the user activates the close action. */
    signal closeClicked()

    /** @brief Natural width defined by the document tab prototype. */
    implicitWidth: __private.minimumWidth

    /** @brief Natural height defined by the document tab prototype. */
    implicitHeight: __private.barHeight

    /**
     * @brief Activates the tab or requests closing when the tap hits the close button.
     * @param[in] position Tap position in the tab item coordinate space.
     */
    function handleTap(position : point) : void {
        __private.handleTap(position)
    }

    /** @brief Shows a hand cursor over the whole tab and tracks close-button hover. */
    HoverHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.Stylus
        cursorShape: Qt.PointingHandCursor

        onHoveredChanged: __private.updateCloseHover(hovered, point.position)
        onPointChanged: __private.updateCloseHover(hovered, point.position)
    }

    TapHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.Stylus | PointerDevice.TouchScreen
        acceptedButtons: Qt.LeftButton

        onTapped: __private.handleTap(point.position)
    }

    Rectangle {
        id: tabBackground

        anchors.fill: parent
        color: __private.backgroundColor
    }

    Rectangle {
        id: rightSeparator

        anchors {
            right: parent.right
            top: parent.top
            bottom: parent.bottom
        }

        width: __private.separatorWidth
        color: __private.separatorColor
    }

    ColumnLayout {
        id: tabLayout

        anchors.fill: parent
        spacing: 0

        Rectangle {
            id: topIndicator

            Layout.fillWidth: true
            Layout.preferredHeight: __private.indicatorHeight
            visible: root.isCurrent
            color: __private.indicatorColor
        }

        RowLayout {
            id: contentLayout

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: __private.horizontalPadding
            Layout.rightMargin: __private.horizontalPadding

            spacing: __private.contentSpacing

            Image {
                visible: root.isClosable && root.icon.length > 0
                source: root.icon

                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: __private.iconSize
                Layout.preferredHeight: __private.iconSize
                Layout.maximumWidth: __private.iconSize
                Layout.maximumHeight: __private.iconSize

                fillMode: Image.PreserveAspectFit

                layer.enabled: true
                layer.smooth: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: __private.textColor
                }
            }

            Rectangle {
                visible: !root.isClosable

                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: __private.pinSize
                Layout.preferredHeight: __private.pinSize
                Layout.maximumWidth: __private.pinSize
                Layout.maximumHeight: __private.pinSize

                radius: __private.pinSize / 2
                color: __private.pinColor
            }

            Text {
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                text: root.text
                color: __private.textColor

                font {
                    family: QuickTheme.token("fontFamily")
                    pixelSize: __private.titlePixelSize
                    weight: __private.titleFontWeight
                }

                horizontalAlignment: Text.AlignLeft
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                maximumLineCount: 1
            }

            Rectangle {
                id: closeButton

                visible: root.isClosable

                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: __private.closeSize
                Layout.preferredHeight: __private.closeSize
                Layout.maximumWidth: __private.closeSize
                Layout.maximumHeight: __private.closeSize

                radius: __private.closeRadius
                color: __private.closeBackgroundColor

                Image {
                    anchors {
                        fill: parent
                        margins: __private.closeIconMargin
                    }

                    source: "qrc:/QuickKit/image/close.svg"
                    fillMode: Image.PreserveAspectFit

                    layer.enabled: true
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: __private.closeForegroundColor
                    }
                }
            }
        }
    }

    QtObject {
        id: __private

        /** @brief Tracks hover from pointer devices for the optional close button. */
        property bool isCloseHovered: false

        /** @brief Minimum width of a document tab in design units. */
        readonly property real minimumWidth: QuickKitDef.dp(128)

        /** @brief Height of a document tab in design units. */
        readonly property real barHeight: QuickKitDef.dp(39)

        /** @brief Horizontal padding between content and tab edges in design units. */
        readonly property real horizontalPadding: QuickKitDef.dp(10)

        /** @brief Spacing between icon, title, pin and close button in design units. */
        readonly property real contentSpacing: QuickKitDef.dp(7)

        /** @brief Width and height of a tab icon in design units. */
        readonly property real iconSize: QuickKitDef.dp(17)

        /** @brief Width and height of the pin shown for a non-closable tab. */
        readonly property real pinSize: QuickKitDef.dp(5)

        /** @brief Width and height of the close button in design units. */
        readonly property real closeSize: QuickKitDef.dp(19)

        /** @brief Distance between the close button edge and its icon in design units. */
        readonly property real closeIconMargin: QuickKitDef.dp(1)

        /** @brief Corner radius of the close button in design units. */
        readonly property real closeRadius: QuickKitDef.dp(4)

        /** @brief Thickness of the active indicator at the tab top. */
        readonly property real indicatorHeight: QuickKitDef.dp(2)

        /** @brief Thickness of the separator at the tab right edge. */
        readonly property real separatorWidth: QuickKitDef.dp(1)

        /** @brief Scaled title font size resolved from the prototype. */
        readonly property real titlePixelSize: QuickKitDef.sp(13)

        /** @brief Title font weight inherited from the prototype body text. */
        readonly property int titleFontWeight: QuickTheme.token("typography.bodyMedium.weight")

        /** @brief Background color selected by the current tab state. */
        readonly property color backgroundColor: root.isCurrent ? QuickTheme.token("color.surface")
                                                               : "transparent"

        /** @brief Text color selected by the current tab state. */
        readonly property color textColor: root.isCurrent ? QuickTheme.token("color.onSurface")
                                                          : QuickTheme.token("horizontalTab.normalText",
                                                                             QuickTheme.token("color.onSurfaceVariant"))

        /** @brief Color of the active indicator at the tab top. */
        readonly property color indicatorColor: QuickTheme.token("color.primary")

        /** @brief Color of the separator at the tab right edge. */
        readonly property color separatorColor: QuickTheme.token("color.outlineVariant")

        /** @brief Color of the pin shown for a non-closable tab. */
        readonly property color pinColor: QuickTheme.token("color.primary")

        /** @brief Close button background color selected by the hover state. */
        readonly property color closeBackgroundColor: __private.isCloseHovered
                                                     ? QuickTheme.token("horizontalTab.closeHoverBackground",
                                                                        "transparent")
                                                     : "transparent"

        /** @brief Close icon color selected by the hover state. */
        readonly property color closeForegroundColor: __private.isCloseHovered ? QuickTheme.token("color.onSurface")
                                                                               : __private.textColor

        /**
         * @brief Updates whether the pointer is hovering over the optional close button.
         * @param[in] isHovered Whether the pointer hovers over the whole tab.
         * @param[in] position Pointer position in the tab item coordinate space.
         */
        function updateCloseHover(isHovered : bool, position : point) : void {
            if (!isHovered || !root.isClosable || !closeButton.visible) {
                isCloseHovered = false

                return
            }

            const origin = closeButton.mapToItem(root, 0, 0)

            isCloseHovered = position.x >= origin.x && position.x <= origin.x + closeButton.width
                             && position.y >= origin.y && position.y <= origin.y + closeButton.height
        }

        /**
         * @brief Implements tab activation and close-request routing.
         * @param[in] position Tap position in the tab item coordinate space.
         */
        function handleTap(position) : void {
            if (!root.isClosable || !closeButton.visible) {
                root.clicked()

                return
            }

            const origin = closeButton.mapToItem(root, 0, 0)

            if (position.x >= origin.x && position.x <= origin.x + closeButton.width
                && position.y >= origin.y && position.y <= origin.y + closeButton.height) {
                root.closeClicked()

                return
            }

            root.clicked()
        }
    }
}
