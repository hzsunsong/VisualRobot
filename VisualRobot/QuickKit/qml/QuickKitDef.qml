/**
 * @file QuickKitDef.qml
 * @brief Global definition singleton for the QuickKit module.
 */

pragma Singleton
import QtQuick

QtObject {
    id: root

    /** @brief Global scale factors used by reusable controls. */
    property QtObject scale: QtObject {
        /** @brief Horizontal scale factor used for widths and horizontal spacing. */
        property real x: 1.0

        /** @brief Vertical scale factor used for heights and vertical spacing. */
        property real y: 1.0

        /** @brief Depth scale factor used for three-dimensional sizes. */
        property real z: 1.0
    }
}
