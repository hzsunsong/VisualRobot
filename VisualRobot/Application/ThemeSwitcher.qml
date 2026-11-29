import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QuickTheme 1.0

/**
 * @brief 用于验证 QuickTheme 主题切换和自定义主题覆盖的示例控件。
 */
RowLayout {
    id: root

    property color panelBackground: QuickTheme.styleToken("themeSwitcher.background",
                                                         "palette.surfaceVariant",
                                                         "#F0F0F0")
    property color panelForeground: QuickTheme.styleToken("themeSwitcher.foreground",
                                                         "palette.surfaceForeground",
                                                         "#242424")
    property color panelBorder: QuickTheme.styleToken("themeSwitcher.border",
                                                     "palette.controlBorder",
                                                     "#D6D6D6")

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        color: root.panelBackground
        radius: QuickTheme.styleToken("themeSwitcher.radius", "metric.radius", 4)
        border.color: root.panelBorder
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: QuickTheme.styleToken("themeSwitcher.spacing",
                                           "metric.spacing",
                                           6)

            Label {
                Layout.fillWidth: true
                text: qsTr("Current theme: %1").arg(QuickTheme.styleName)
                color: root.panelForeground
                font.pointSize: QuickTheme.styleToken("themeSwitcher.fontSize",
                                                      "font.size.body",
                                                      9)
            }

            Button {
                text: qsTr("Light")
                onClicked: QuickTheme.setStyle("light")
            }

            Button {
                text: qsTr("Dark")
                onClicked: QuickTheme.setStyle("dark")
            }

            Button {
                text: qsTr("Custom")
                onClicked: QuickTheme.setStyle(customTheme, QuickTheme.darkStyle)
            }
        }
    }

    /**
     * @brief 局部自定义主题，只覆盖当前示例控件需要的 token。
     */
    QtObject {
        id: customTheme

        property string name: "custom"

        property QtObject palette: QtObject {
            property color surfaceVariant: "#F3E8FF"
            property color surfaceForeground: "#3B0764"
            property color controlBorder: "#C084FC"
        }

        property QtObject componentOverrides: QtObject {
            property QtObject themeSwitcher: QtObject {
                property color background: "#EDE9FE"
            }
        }
    }
}
