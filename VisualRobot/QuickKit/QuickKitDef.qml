pragma Singleton
import QtQuick

/**
 * @brief QuickKit 模块的全局定义单例。
 *
 * 当前仅提供单例入口，后续可在其中集中声明 QuickKit 模块共享的属性与方法。
 */
QtObject {
    /**
     * @brief 全局缩放因子。
     */
    property QtObject scale: QtObject {
        property real x: 1.0
        property real y: 1.0
        property real z: 1.0
    }
}
