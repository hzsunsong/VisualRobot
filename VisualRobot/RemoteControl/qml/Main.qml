/**
 * @file Main.qml
 * @brief Direction buttons that update the displayed operation without sending device commands.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QuickTheme 1.0

Item {
    id: root

    /** @brief Theme-aware colors used by the direction buttons and status text. */
    readonly property color buttonBackground: QuickTheme.styleToken("button.background",
                                                                   "palette.controlBackground",
                                                                   "#FFFFFF")
    readonly property color buttonForeground: QuickTheme.styleToken("button.foreground",
                                                                   "palette.controlForeground",
                                                                   "#242424")
    readonly property color textForeground: QuickTheme.styleToken("text.foreground",
                                                                 "palette.surfaceForeground",
                                                                 "#242424")

    /**
     * @brief Displays the last clicked direction locally; these controls do not invoke the device API.
     */
    ColumnLayout {
        anchors.centerIn: parent

        RowLayout {
            Item {
                Layout.fillWidth: true
            }

            Button {
                text: qsTr("Forward")

                palette.button: root.buttonBackground
                palette.buttonText: root.buttonForeground

                onClicked: {
                    infoText.text = text
                }
            }

            Item {
                Layout.fillWidth: true
            }
        }

        RowLayout {
            Button {
                text: qsTr("Turn Left")

                palette.button: root.buttonBackground
                palette.buttonText: root.buttonForeground

                onClicked: {
                    infoText.text = text
                }
            }

            Button {
                text: qsTr("Stop")

                palette.button: root.buttonBackground
                palette.buttonText: root.buttonForeground

                onClicked: {
                    infoText.text = text
                }
            }

            Button {
                text: qsTr("Turn Right")

                palette.button: root.buttonBackground
                palette.buttonText: root.buttonForeground

                onClicked: {
                    infoText.text = text
                }
            }
        }

        RowLayout {
            Item {
                Layout.fillWidth: true
            }

            Button {
                text: qsTr("Backward")

                palette.button: root.buttonBackground
                palette.buttonText: root.buttonForeground

                onClicked: {
                    infoText.text = text
                }
            }

            Item {
                Layout.fillWidth: true
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter

            Text {
                text: qsTr("Current operation:")
                color: root.textForeground
                horizontalAlignment: Text.AlignRight
                Layout.alignment: Qt.AlignRight
            }

            Text {
                id: infoText
                text: qsTr("Null")
                color: root.textForeground
            }
        }
    }
}
