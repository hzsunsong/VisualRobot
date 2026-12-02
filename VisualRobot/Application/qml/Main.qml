/**
 * @file Main.qml
 * @brief Tabbed host loading the Home and Remote Control UI plugin components.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QuickKit 1.0
import QuickTheme 1.0

ApplicationWindow {
    id: root

    width: __private.defaultWidth
    height: __private.defaultHeight

    title: qsTr("Visual Robot")

    color: __private.windowBackground
    visibility: Window.Maximized

    onWidthChanged: {
        __private.updateScaleFactors()
    }

    onHeightChanged: {
        __private.updateScaleFactors()
    }

    Component.onCompleted: {
        __private.updateScaleFactors()
    }

    VerticalTabView {
        id: tabView

        anchors.fill: parent

        Component.onCompleted: {
            __private.loadApplicationPlugins()
        }
    }

    QtObject {
        id: __private

        /** @brief Reference width used to derive the horizontal scale factor. */
        readonly property int defaultWidth: 1440

        /** @brief Reference height used to derive the vertical scale factor. */
        readonly property int defaultHeight: 810

        /** @brief Horizontal scale factor derived from the current window width. */
        readonly property real horizontalScale: root.width / defaultWidth

        /** @brief Vertical scale factor derived from the current window height. */
        readonly property real verticalScale: root.height / defaultHeight

        /** @brief Background color of the application window. */
        readonly property color windowBackground: QuickTheme.styleToken("applicationWindow.background",
                                                                        "palette.windowBackground",
                                                                        "#FAFAFA")

        /**
         * @brief Applies window size based scale factors to QuickKit definitions.
         */
        function updateScaleFactors() : void {
            QuickKitDef.scale.x = horizontalScale
            QuickKitDef.scale.y = verticalScale
        }

        /** @brief Loads application plugin pages into the navigation view. */
        function loadApplicationPlugins() : void {
            const applicationPlugins = $app.applicationPlugins()

            for (let i = 0; i < applicationPlugins.length; ++i) {
                const applicationPlugin = applicationPlugins[i]

                if (null === applicationPlugin) continue

                const icon = applicationPlugin["icon"]
                const name = applicationPlugin["name"]
                const qmlComponent = applicationPlugin["qmlComponent"]
                tabView.append(icon, name, qmlComponent)
            }
        }
    }
}
