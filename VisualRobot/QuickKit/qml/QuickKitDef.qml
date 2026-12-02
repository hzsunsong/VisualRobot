/**
 * @file QuickKitDef.qml
 * @brief Global definition singleton providing unified scaling values and helpers.
 */

pragma Singleton
import QtQuick

QtObject {
    id: root

    /** @brief Uniform scale factor applied to all layout dimensions. */
    property real uiScale: 1.0

    /** @brief Scale factor applied to font sizes; follows uiScale unless overridden. */
    property real fontScale: root.uiScale

    /**
     * @brief Converts a design-unit dimension to the current UI scale.
     * @param[in] value Dimension expressed in design units.
     * @return Scaled dimension in current UI units.
     */
    function dp(value : real) : real {
        return value * root.uiScale
    }

    /**
     * @brief Converts a design-unit font size to the current font scale.
     * @param[in] value Font size expressed in design units.
     * @return Scaled font size in current UI units.
     */
    function sp(value : real) : real {
        return value * root.fontScale
    }
}
