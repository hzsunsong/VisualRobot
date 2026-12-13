/**
 * @file NavigationTabView.qml
 * @brief Navigation tab view with a tab bar placed on any window edge.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QuickTheme 1.0

Item {
    id: root

    /** @brief Index of the active page, or -1 when no page is selected. */
    readonly property int currentIndex: stackPage.currentIndex

    /** @brief Total number of tab rows, including separators. */
    readonly property int count: stackPage.count

    /** @brief Edge that owns the navigation tab bar. */
    property int tabPosition: TabView.Position.Left

    /** @brief Adds a page tab to the end of the model. */
    function append(icon : string, text : string, page : Component) : void {
        __private.append(icon, text, page)
    }

    /** @brief Adds a separator to the end of the model. */
    function appendSeparator() : void {
        __private.appendSeparator()
    }

    /** @brief Clears all tab rows and pages. */
    function clear() : void {
        __private.clear()
    }

    /**
     * @brief Returns the page component associated with a tab.
     * @param[in] index Zero-based tab index.
     * @return The page component, or null when the tab is missing or a separator.
     */
    function get(index : int) : Component {
        return __private.get(index)
    }

    /**
     * @brief Inserts a page tab at the given model index.
     * @param[in] index Zero-based insertion index.
     * @param[in] icon Resource path of the tab icon.
     * @param[in] text Display text of the tab.
     * @param[in] page Component rendered when the tab is active.
     */
    function insert(index : int, icon : string, text : string, page : Component) : void {
        __private.insert(index, icon, text, page)
    }

    /**
     * @brief Inserts a separator at the given model index.
     * @param[in] index Zero-based insertion index.
     */
    function insertSeparator(index : int) : void {
        __private.insertSeparator(index)
    }

    /**
     * @brief Reorders a range of tabs and their pages.
     * @param[in] from Source index of the range.
     * @param[in] to Destination index of the range.
     * @param[in] n Number of tabs to move.
     */
    function move(from : int, to : int, n : int) : void {
        __private.move(from, to, n)
    }

    /**
     * @brief Removes a range of tabs and their pages.
     * @param[in] index First index to remove.
     * @param[in] n Number of tabs to remove.
     */
    function remove(index : int, n : int) : void {
        __private.remove(index, n)
    }

    /**
     * @brief Activates a page tab by index.
     * @param[in] index Zero-based tab index.
     */
    function setCurrentIndex(index : int) : void {
        __private.setCurrentIndex(index)
    }

    /**
     * @brief Updates the display text of an existing tab.
     * @param[in] index Zero-based tab index.
     * @param[in] text New display text.
     */
    function setText(index : int, text : string) : void {
        __private.setText(index, text)
    }

    onTabPositionChanged: {
        __private.updateLayout()
    }

    Component.onCompleted: {
        __private.updateLayout()
    }

    StackPage {
        id: stackPage
    }

    Rectangle {
        id: tabBarPanel

        color: __private.barBackgroundColor

        implicitWidth: __private.barWidth
        implicitHeight: __private.barHeight

        Rectangle {
            id: tabBarBorder

            implicitWidth: __private.borderWidth
            implicitHeight: __private.borderWidth
            color: __private.barBorderColor
        }
    }

    ListView {
        id: listView

        implicitWidth: __private.barWidth
        implicitHeight: __private.barHeight

        clip: true
        interactive: false
        orientation: __private.isVerticalBar ? ListView.Vertical : ListView.Horizontal

        model: stackPage.model

        delegate: Item {
            id: navigationItemDelegate

            required property int index
            required property bool isSeparator
            required property string icon
            required property string text

            implicitWidth: navigationItemDelegate.isSeparator ? __private.separatorLength : __private.barWidth
            implicitHeight: navigationItemDelegate.isSeparator ? __private.separatorLength : __private.barHeight

            Rectangle {
                anchors {
                    left: __private.isVerticalBar ? navigationItemDelegate.left : parent.left
                    right: __private.isVerticalBar ? navigationItemDelegate.right : parent.right
                    top: __private.isVerticalBar ? parent.top : navigationItemDelegate.top
                    bottom: __private.isVerticalBar ? parent.bottom : navigationItemDelegate.bottom
                    leftMargin: __private.isVerticalBar ? __private.separatorMargin : 0
                    rightMargin: __private.isVerticalBar ? __private.separatorMargin : 0
                    topMargin: __private.isVerticalBar ? 0 : __private.separatorMargin
                    bottomMargin: __private.isVerticalBar ? 0 : __private.separatorMargin
                }

                implicitWidth: __private.isVerticalBar ? __private.separatorWidth : __private.separatorLength
                implicitHeight: __private.isVerticalBar ? __private.separatorLength : __private.separatorWidth
                visible: navigationItemDelegate.isSeparator
                color: __private.separatorColor
            }

            NavigationTabBar {
                anchors {
                    left: navigationItemDelegate.left
                    right: navigationItemDelegate.right
                    top: navigationItemDelegate.top
                    bottom: navigationItemDelegate.bottom
                    leftMargin: __private.isVerticalBar ? __private.barPadding : 0
                    rightMargin: __private.isVerticalBar ? __private.barPadding : 0
                    topMargin: __private.isVerticalBar ? 0 : __private.barPadding
                    bottomMargin: __private.isVerticalBar ? 0 : __private.barPadding
                }

                visible: !navigationItemDelegate.isSeparator

                icon: navigationItemDelegate.icon
                text: navigationItemDelegate.text
                isCurrent: !navigationItemDelegate.isSeparator
                           && (stackPage.currentIndex === navigationItemDelegate.index)
                tabPosition: root.tabPosition

                onClicked: __private.setCurrentIndex(navigationItemDelegate.index)
            }
        }
    }

    QtObject {
        id: __private

        /** @brief Width of a left or right navigation tab bar in design units. */
        readonly property real barWidth: QuickKitDef.dp(66)

        /** @brief Height of a top or bottom navigation tab bar in design units. */
        readonly property real barHeight: QuickKitDef.dp(58)

        /** @brief Padding between tab items and the page-facing tab bar edge. */
        readonly property real barPadding: QuickKitDef.dp(7)

        /** @brief Padding applied to the start of the tab item list in design units. */
        readonly property real listPaddingStart: QuickKitDef.dp(10)

        /** @brief Padding applied to the end of the tab item list in design units. */
        readonly property real listPaddingEnd: QuickKitDef.dp(8)

        /** @brief Length reserved for a separator item in design units. */
        readonly property real separatorLength: QuickKitDef.dp(17)

        /** @brief Thickness of a separator line in design units. */
        readonly property real separatorWidth: QuickKitDef.dp(1)

        /** @brief Margin between a separator line and the tab bar edges in design units. */
        readonly property real separatorMargin: QuickKitDef.dp(12)

        /** @brief Width of the border between the tab bar and page area. */
        readonly property real borderWidth: QuickKitDef.dp(1)

        /** @brief Whether the tab bar is placed on the left or right edge. */
        readonly property bool isVerticalBar: root.tabPosition === TabView.Position.Left
                                              || root.tabPosition === TabView.Position.Right

        /** @brief Whether the tab bar is placed on the left edge. */
        readonly property bool isLeft: root.tabPosition === TabView.Position.Left

        /** @brief Whether the tab bar is placed on the top edge. */
        readonly property bool isTop: root.tabPosition === TabView.Position.Top

        /** @brief Whether the tab bar is placed on the right edge. */
        readonly property bool isRight: root.tabPosition === TabView.Position.Right

        /** @brief Whether the tab bar is placed on the bottom edge. */
        readonly property bool isBottom: root.tabPosition === TabView.Position.Bottom

        /** @brief Background color of the navigation tab bar. */
        readonly property color barBackgroundColor: QuickTheme.token("verticalTab.railBackground",
                                                                    QuickTheme.token("color.surfaceContainerLow"))

        /** @brief Color of the border between the tab bar and page area. */
        readonly property color barBorderColor: QuickTheme.token("color.outline")

        /** @brief Color of separator lines. */
        readonly property color separatorColor: QuickTheme.token("color.outlineVariant")

        /** @brief Implements appending a page tab. */
        function append(icon : string, text : string, page : Component) : void {
            stackPage.append(icon, text, page, false)
        }

        /** @brief Implements appending a separator. */
        function appendSeparator() : void {
            stackPage.appendSeparator()
        }

        /** @brief Implements clearing all tab rows and pages. */
        function clear() : void {
            stackPage.clear()
        }

        /**
         * @brief Implements lookup of the page component associated with a tab.
         * @param[in] index Zero-based tab index.
         * @return The page component, or null when the tab is missing or a separator.
         */
        function get(index : int) : Component {
            return stackPage.get(index)
        }

        /** @brief Implements inserting a page tab. */
        function insert(index : int, icon : string, text : string, page : Component) : void {
            stackPage.insert(index, icon, text, page, false)
        }

        /** @brief Implements inserting a separator. */
        function insertSeparator(index : int) : void {
            stackPage.insertSeparator(index)
        }

        /** @brief Implements reordering a range of tabs and their pages. */
        function move(from : int, to : int, n : int) : void {
            stackPage.move(from, to, n)
        }

        /** @brief Implements removing a range of tabs and their pages. */
        function remove(index : int, n : int) : void {
            stackPage.remove(index, n)
        }

        /** @brief Implements activating a page tab. */
        function setCurrentIndex(index : int) : void {
            stackPage.setCurrentIndex(index)
        }

        /** @brief Implements updating the display text of a tab. */
        function setText(index : int, text : string) : void {
            stackPage.setText(index, text)
        }

        /**
         * @brief Applies tab bar, border and page anchors for the configured edge.
         */
        function updateLayout() : void {
            tabBarPanel.anchors.left = undefined
            tabBarPanel.anchors.right = undefined
            tabBarPanel.anchors.top = undefined
            tabBarPanel.anchors.bottom = undefined

            tabBarBorder.anchors.left = undefined
            tabBarBorder.anchors.right = undefined
            tabBarBorder.anchors.top = undefined
            tabBarBorder.anchors.bottom = undefined

            listView.anchors.left = undefined
            listView.anchors.right = undefined
            listView.anchors.top = undefined
            listView.anchors.bottom = undefined
            listView.anchors.leftMargin = 0
            listView.anchors.rightMargin = 0
            listView.anchors.topMargin = 0
            listView.anchors.bottomMargin = 0

            stackPage.anchors.left = undefined
            stackPage.anchors.right = undefined
            stackPage.anchors.top = undefined
            stackPage.anchors.bottom = undefined
            stackPage.anchors.leftMargin = 0
            stackPage.anchors.rightMargin = 0
            stackPage.anchors.topMargin = 0
            stackPage.anchors.bottomMargin = 0

            if (__private.isLeft) {
                tabBarPanel.anchors.left = root.left
                tabBarPanel.anchors.top = root.top
                tabBarPanel.anchors.bottom = root.bottom

                tabBarBorder.anchors.top = tabBarPanel.top
                tabBarBorder.anchors.bottom = tabBarPanel.bottom
                tabBarBorder.anchors.right = tabBarPanel.right

                listView.anchors.left = tabBarPanel.left
                listView.anchors.top = tabBarPanel.top
                listView.anchors.bottom = tabBarPanel.bottom
                listView.anchors.topMargin = __private.listPaddingStart
                listView.anchors.bottomMargin = __private.listPaddingEnd

                stackPage.anchors.top = root.top
                stackPage.anchors.bottom = root.bottom
                stackPage.anchors.left = tabBarPanel.right
                stackPage.anchors.right = root.right
            }
            else if (__private.isTop) {
                tabBarPanel.anchors.left = root.left
                tabBarPanel.anchors.right = root.right
                tabBarPanel.anchors.top = root.top

                tabBarBorder.anchors.left = tabBarPanel.left
                tabBarBorder.anchors.right = tabBarPanel.right
                tabBarBorder.anchors.bottom = tabBarPanel.bottom

                listView.anchors.left = tabBarPanel.left
                listView.anchors.right = tabBarPanel.right
                listView.anchors.top = tabBarPanel.top
                listView.anchors.leftMargin = __private.listPaddingStart
                listView.anchors.rightMargin = __private.listPaddingEnd

                stackPage.anchors.left = root.left
                stackPage.anchors.right = root.right
                stackPage.anchors.top = tabBarPanel.bottom
                stackPage.anchors.bottom = root.bottom
            }
            else if (__private.isRight) {
                tabBarPanel.anchors.right = root.right
                tabBarPanel.anchors.top = root.top
                tabBarPanel.anchors.bottom = root.bottom

                tabBarBorder.anchors.top = tabBarPanel.top
                tabBarBorder.anchors.bottom = tabBarPanel.bottom
                tabBarBorder.anchors.left = tabBarPanel.left

                listView.anchors.right = tabBarPanel.right
                listView.anchors.top = tabBarPanel.top
                listView.anchors.bottom = tabBarPanel.bottom
                listView.anchors.topMargin = __private.listPaddingStart
                listView.anchors.bottomMargin = __private.listPaddingEnd

                stackPage.anchors.top = root.top
                stackPage.anchors.bottom = root.bottom
                stackPage.anchors.left = root.left
                stackPage.anchors.right = tabBarPanel.left
            }
            else if (__private.isBottom) {
                tabBarPanel.anchors.left = root.left
                tabBarPanel.anchors.right = root.right
                tabBarPanel.anchors.bottom = root.bottom

                tabBarBorder.anchors.left = tabBarPanel.left
                tabBarBorder.anchors.right = tabBarPanel.right
                tabBarBorder.anchors.top = tabBarPanel.top

                listView.anchors.left = tabBarPanel.left
                listView.anchors.right = tabBarPanel.right
                listView.anchors.bottom = tabBarPanel.bottom
                listView.anchors.leftMargin = __private.listPaddingStart
                listView.anchors.rightMargin = __private.listPaddingEnd

                stackPage.anchors.left = root.left
                stackPage.anchors.right = root.right
                stackPage.anchors.top = root.top
                stackPage.anchors.bottom = tabBarPanel.top
            }
            else {
                console.assert(false)
            }
        }
    }
}
