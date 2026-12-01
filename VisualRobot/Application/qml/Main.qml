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

    width: 640
    height: 480
    minimumWidth: 200
    minimumHeight: 250

    title: qsTr("Visual Robot")

    color: __private.windowBackground
    visible: true

    VerticalTabView {
        id: tabView

        anchors.fill: parent

        Component.onCompleted: {
            __private.loadApplicationPlugins()
        }
    }

    QtObject {
        id: __private

        /** @brief Background color of the application window. */
        readonly property color windowBackground: QuickTheme.styleToken("applicationWindow.background",
                                                                        "palette.windowBackground",
                                                                        "#FAFAFA")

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
