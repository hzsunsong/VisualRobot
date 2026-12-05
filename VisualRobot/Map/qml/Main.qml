/**
 * @file Main.qml
 * @brief Map page entry confirming that the plugin has been created.
 */

import QtQuick
import QtQuick.Controls
import QuickKit 1.0
import QuickTheme 1.0

Item {
    id: root

    /** @brief Translated message confirming that the map plugin page loaded. */
    readonly property string readyMessage: qsTr("Map plugin has been created.")

    Text {
        id: readyText

        anchors.centerIn: parent

        text: root.readyMessage
        font.pixelSize: QuickKitDef.sp(18)
        color: QuickTheme.token("color.onSurface")
    }
}
