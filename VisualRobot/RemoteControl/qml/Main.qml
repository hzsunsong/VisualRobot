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

    ColumnLayout {
        anchors.centerIn: parent

        RowLayout {
            Item {
                Layout.fillWidth: true
            }

            Button {
                text: qsTr("Forward")

                palette {
                    button: __private.buttonBackground
                    buttonText: __private.buttonForeground
                }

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

                palette {
                    button: __private.buttonBackground
                    buttonText: __private.buttonForeground
                }

                onClicked: {
                    infoText.text = text
                }
            }

            Button {
                text: qsTr("Stop")

                palette {
                    button: __private.buttonBackground
                    buttonText: __private.buttonForeground
                }

                onClicked: {
                    infoText.text = text
                }
            }

            Button {
                text: qsTr("Turn Right")

                palette {
                    button: __private.buttonBackground
                    buttonText: __private.buttonForeground
                }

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

                palette {
                    button: __private.buttonBackground
                    buttonText: __private.buttonForeground
                }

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
                Layout.alignment: Qt.AlignRight
                text: qsTr("Current operation:")
                color: __private.textForeground
                horizontalAlignment: Text.AlignRight
            }

            Text {
                id: infoText

                text: qsTr("Null")
                color: __private.textForeground
            }
        }
    }

    QtObject {
        id: __private

        /** @brief Background color of direction buttons. */
        readonly property color buttonBackground: QuickTheme.styleToken("button.background",
                                                                        "palette.controlBackground",
                                                                        "#FFFFFF")

        /** @brief Foreground color of direction buttons. */
        readonly property color buttonForeground: QuickTheme.styleToken("button.foreground",
                                                                        "palette.controlForeground",
                                                                        "#242424")

        /** @brief Foreground color of status text. */
        readonly property color textForeground: QuickTheme.styleToken("text.foreground",
                                                                      "palette.surfaceForeground",
                                                                      "#242424")
    }
}
