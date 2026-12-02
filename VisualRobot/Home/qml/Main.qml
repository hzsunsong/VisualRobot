/**
 * @file Main.qml
 * @brief Robot list selection and forwarding of device-open requests.
 */

import QtQuick
import QtQuick.Controls
import QuickKit 1.0
import QuickTheme 1.0

Item {
    id: root

    /** @brief Translated display label for the first robot group. */
    readonly property string agvRobotName: qsTr("Agv Robot")

    /** @brief Translated display label for the second robot group. */
    readonly property string humanoidRobotName: qsTr("Humanoid Robot")

    /**
     * @brief Plugin registration key passed to C++; it must match the registered plugin id.
     * @note Do not translate this key because translation would break plugin lookup.
     */
    readonly property string agvRobotPluginId: "AgvRobotPlugin"

    /**
     * @brief Plugin registration key passed to C++; it must match the registered plugin id.
     * @note Do not translate this key because translation would break plugin lookup.
     */
    readonly property string humanoidRobotPluginId: "HumanoidRobotPlugin"

    /**
     * @brief Notifies listeners after a clicked entry attempts to open its device.
     * @param[in] robotName Translated display label; multiple entries may share the same value.
     */
    signal robotClicked(string robotName)

    ListView {
        id: robotListView

        anchors {
            fill: parent
            margins: QuickKitDef.dp(12)
        }

        /** @brief Keep a zero-based ID in each entry so repeated display labels remain distinguishable. */
        model: [
            { "id": 0, "name": root.agvRobotName },
            { "id": 1, "name": root.agvRobotName },
            { "id": 2, "name": root.agvRobotName },
            { "id": 3, "name": root.humanoidRobotName },
            { "id": 4, "name": root.humanoidRobotName },
            { "id": 5, "name": root.humanoidRobotName }
        ]

        clip: true
        currentIndex: -1

        delegate: ItemDelegate {
            id: robotDelegate

            implicitWidth: robotListView.width
            text: modelData.name
            highlighted: ListView.isCurrentItem

            palette {
                windowText: robotDelegate.highlighted ? __private.selectedForeground : __private.foreground
            }

            background: Rectangle {
                color: robotDelegate.highlighted ? __private.selectedBackground : __private.background
            }

            /** @brief Attempts to open the device, then updates selection and emits robotClicked. */
            onClicked: {
                const robotId = modelData.id
                const robotName = modelData.name

                if (!__private.openDevice(__private.devicePluginId(robotName), robotId)) {
                    console.error("Failed to open device:", robotName, robotId)
                }

                robotListView.currentIndex = index
                root.robotClicked(robotName)
            }
        }
    }

    QtObject {
        id: __private

        /** @brief Foreground color of a normal entry. */
        readonly property color foreground: QuickTheme.styleToken("itemDelegate.foreground",
                                                                  "palette.surfaceForeground",
                                                                  "#242424")

        /** @brief Foreground color of the selected entry. */
        readonly property color selectedForeground: QuickTheme.styleToken("itemDelegate.selectedForeground",
                                                                          "palette.selectionForeground",
                                                                          "#1F3F7A")

        /** @brief Background color of a normal entry. */
        readonly property color background: QuickTheme.styleToken("itemDelegate.background",
                                                                  "palette.surface",
                                                                  "#FFFFFF")

        /** @brief Background color of the selected entry. */
        readonly property color selectedBackground: QuickTheme.styleToken("itemDelegate.selectedBackground",
                                                                          "palette.selectionBackground",
                                                                          "#D9E7FF")

        /**
         * @brief Maps a robot display label to its configured plugin id.
         * @param[in] robotName Display label of the selected entry.
         * @return The corresponding plugin id, or an empty string for an unknown label.
         */
        function devicePluginId(robotName : string) : string {
            if (root.agvRobotName === robotName) return root.agvRobotPluginId
            else if (root.humanoidRobotName === robotName) return root.humanoidRobotPluginId

            return ""
        }

        /**
         * @brief Forwards a device-open request to the application context object.
         * @param[in] devicePluginId Plugin registration key.
         * @param[in] deviceId Identifier stored in the list entry.
         * @return The result reported by the application context object.
         */
        function openDevice(devicePluginId : string, deviceId : int) : bool {
            return $app.openDevice(devicePluginId, deviceId)
        }
    }
}
