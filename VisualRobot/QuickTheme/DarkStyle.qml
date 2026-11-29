/**
 * @file DarkStyle.qml
 * @brief 内置深色主题的语义 token 集合。
 */

import QtQuick

QtObject {
    /** @brief 语义 token 从这里的基础值派生。 */
    readonly property QtObject base: ThemeBase {}

    property string name: "dark"

    /**
     * @brief 语义颜色集合，控件默认引用这里的值。
     */
    property QtObject palette: QtObject {
        property color windowBackground: base.color.neutral950
        property color windowForeground: base.color.neutral50
        property color surface: base.color.neutral850
        property color surfaceVariant: base.color.neutral750
        property color surfaceForeground: base.color.neutral50
        property color surfaceSecondaryForeground: base.color.neutral300
        property color controlBackground: base.color.neutral850
        property color controlBackgroundHovered: base.color.neutral750
        property color controlBackgroundPressed: base.color.neutral700
        property color controlForeground: base.color.neutral50
        property color controlBorder: base.color.neutral600
        property color controlBorderFocused: base.color.primaryDark500
        property color accent: base.color.primaryDark500
        property color accentHovered: base.color.primaryDark300
        property color accentPressed: base.color.primaryDark600
        property color accentForeground: base.color.neutral0
        property color disabledBackground: base.color.neutral780
        property color disabledForeground: base.color.neutral450
        property color placeholderForeground: base.color.neutral450
        property color focusRing: base.color.focusDark
        property color selectionBackground: base.color.selectionDarkBackground
        property color selectionForeground: base.color.neutral0
        property color divider: base.color.neutral600
        property color negative: base.color.dangerDark
        property color warning: base.color.warningDark
        property color positive: base.color.successDark
        property color info: base.color.infoDark
    }

    /**
     * @brief 字体分层集合，使用语义名称代替具体控件中的字号硬编码。
     */
    property QtObject font: QtObject {
        property string family: base.font.family

        property QtObject size: QtObject {
            property real caption: base.font.caption
            property real body: base.font.body
            property real subtitle: base.font.subtitle
            property real title: base.font.title
            property real headline: base.font.headline
        }

        property QtObject weight: QtObject {
            property int regular: Font.Normal
            property int medium: Font.Medium
            property int bold: Font.Bold
        }

        property real lineHeight: base.font.lineHeight
    }

    /**
     * @brief 尺寸分层集合，统一控件布局相关的数值。
     */
    property QtObject metric: QtObject {
        property real spacing: base.spacing.sm
        property real margin: base.spacing.md
        property real padding: base.spacing.md
        property real radius: base.radius.md
        property real borderWidth: base.shape.borderWidth
        property real separatorWidth: base.shape.separatorWidth
        property real controlHeight: base.shape.controlHeight
        property real iconSize: base.shape.iconSize
    }

    /**
     * @brief 视觉效果分层集合，统一阴影、透明度和动画时长。
     */
    property QtObject effect: QtObject {
        property color shadowColor: base.color.shadowDark
        property real shadowRadius: base.effect.shadowRadiusDark
        property real shadowOffsetX: 0.0
        property real shadowOffsetY: base.effect.shadowOffsetY
        property real disabledOpacity: base.effect.disabledDark
        property int durationFast: base.effect.durationFast
        property int durationNormal: base.effect.durationNormal
    }

    /**
     * @brief 组件级覆盖项，未覆盖的样式项由语义 token 提供。
     */
    property var componentOverrides: ({})
}
