import QtQuick
import QuickTheme 1.0

Item {
    id: root

    Rectangle {
        anchors.fill: root
        color: QuickTheme.styleToken("myItemControls.background",
                                    "palette.surface",
                                    "#FFFFFF")
    }
}
