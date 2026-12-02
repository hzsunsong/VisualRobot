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
    visible: true

    onWidthChanged: {
        __private.updateScaleFactor()
    }

    onHeightChanged: {
        __private.updateScaleFactor()
    }

    Component.onCompleted: {
        __private.updateScaleFactor()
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

        /** @brief Reference width used to derive the uniform UI scale factor. */
        readonly property int defaultWidth: 1366

        /** @brief Reference height used to derive the uniform UI scale factor. */
        readonly property int defaultHeight: 768

        /** @brief Scale factor derived from the current window width. */
        readonly property real widthScale: root.width / defaultWidth

        /** @brief Scale factor derived from the current window height. */
        readonly property real heightScale: root.height / defaultHeight

        /** @brief Uniform scale factor that keeps layout and fonts in sync. */
        readonly property real uiScale: Math.min(widthScale, heightScale)

        /** @brief Background color of the application window. */
        readonly property color windowBackground: QuickTheme.styleToken("applicationWindow.background",
                                                                        "palette.windowBackground",
                                                                        "#FAFAFA")

        /**
         * @brief Applies the uniform scale factor to QuickKit definitions.
         */
        function updateScaleFactor() : void {
            QuickKitDef.uiScale = uiScale
        }

        /** @brief Loads application plugin pages into the navigation view. */
        function loadApplicationPlugins() : void {
            const applicationPlugins = $app.applicationPlugins()
            let loadedPluginCount = 0

            console.log("Loading application plugins:", applicationPlugins.length)

            for (let i = 0; i < applicationPlugins.length; ++i) {
                const applicationPlugin = applicationPlugins[i]

                if (null === applicationPlugin) {
                    console.warn("Skipping null application plugin at index:", i)

                    continue
                }

                const icon = applicationPlugin["icon"]
                const name = applicationPlugin["name"]
                const qmlComponent = applicationPlugin["qmlComponent"]
                tabView.append(icon, name, qmlComponent)
                ++loadedPluginCount

                console.log("Loaded application plugin:", name, "icon:", icon)
            }

            console.log("Loaded application plugins:", loadedPluginCount)
        }
    }
}
