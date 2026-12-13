/**
 * @file DocumentTabView.qml
 * @brief Document-style tab view with a tab bar placed on any window edge.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QuickTheme 1.0

Item {
    id: root

    /** @brief Index of the active page, or -1 when no page is selected. */
    readonly property int currentIndex: stackPage.currentIndex

    /** @brief Total number of tab rows in the model. */
    readonly property int count: stackPage.count

    /** @brief Edge that owns the document tab bar. */
    property int tabPosition: TabView.Position.Top

    /** @brief Whether pages added without an explicit close state expose a close action. */
    property bool defaultIsClosable: true

    /** @brief Zero-based index of the home tab, or -1 when no tab is pinned as home. */
    property int homeTabIndex: 0

    /** @brief Emitted after a user-requested tab has been removed from the view. */
    signal tabClosed(int index)

    /**
     * @brief Adds a page tab to the end of the model.
     * @param[in] icon Resource path of the tab icon.
     * @param[in] text Display text of the tab.
     * @param[in] page Component rendered when the tab is active.
     * @note The page uses defaultIsClosable unless callers update it with setClosable();
     *       the tab at homeTabIndex remains non-closable.
     */
    function append(icon : string, text : string, page : Component) : void {
        __private.append(icon, text, page)
    }

    /**
     * @brief Clears all tabs and pages.
     */
    function clear() : void {
        __private.clear()
    }

    /**
     * @brief Returns the page component associated with a tab.
     * @param[in] index Zero-based tab index.
     * @return The page component, or null when the tab is missing.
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
     * @note The page uses defaultIsClosable unless callers update it with setClosable();
     *       the tab at homeTabIndex remains non-closable.
     */
    function insert(index : int, icon : string, text : string, page : Component) : void {
        __private.insert(index, icon, text, page)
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
     * @brief Updates whether a tab exposes a close action.
     * @param[in] index Zero-based tab index.
     * @param[in] isClosable Whether the close action is available.
     */
    function setClosable(index : int, isClosable : bool) : void {
        __private.setClosable(index, isClosable)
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

    Rectangle {
        id: tabBarBackground

        color: __private.barBackgroundColor

        implicitWidth: __private.barThickness
        implicitHeight: __private.barThickness

        ListView {
            id: listView

            anchors.fill: parent
            clip: true
            orientation: __private.isHorizontal ? ListView.Horizontal : ListView.Vertical
            flickableDirection: __private.isHorizontal ? Flickable.HorizontalFlick : Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            interactive: true

            model: stackPage.model
            currentIndex: stackPage.currentIndex

            delegate: DocumentTabBar {
                id: tabBarDelegate

                required property int index
                required property var model

                icon: tabBarDelegate.model.icon
                text: tabBarDelegate.model.text
                isCurrent: stackPage.currentIndex === tabBarDelegate.index
                isClosable: !!tabBarDelegate.model.isClosable && tabBarDelegate.index !== root.homeTabIndex

                onClicked: __private.setCurrentIndex(tabBarDelegate.index)
                onCloseClicked: __private.closeTab(tabBarDelegate.index)
            }
        }
    }

    Rectangle {
        id: tabBarBorder

        implicitWidth: __private.borderWidth
        implicitHeight: __private.borderWidth
        color: __private.barBorderColor
    }

    StackPage {
        id: stackPage
    }

    QtObject {
        id: __private

        /** @brief Thickness of a top or bottom document tab bar in design units. */
        readonly property real horizontalBarThickness: QuickKitDef.dp(39)

        /** @brief Thickness of a left or right document tab bar in design units. */
        readonly property real verticalBarThickness: QuickKitDef.dp(128)

        /** @brief Thickness of the document tab bar for the configured edge. */
        readonly property real barThickness: __private.isHorizontal ? __private.horizontalBarThickness
                                                                     : __private.verticalBarThickness

        /** @brief Thickness of the border between the tab bar and page area. */
        readonly property real borderWidth: QuickKitDef.dp(1)

        /** @brief Background color of the document tab bar. */
        readonly property color barBackgroundColor: QuickTheme.token("horizontalTab.barBackground",
                                                                    QuickTheme.token("color.surfaceContainerLow"))

        /** @brief Color of the border between the tab bar and page area. */
        readonly property color barBorderColor: QuickTheme.token("color.outline")

        /** @brief Whether the tab bar is placed on the top or bottom edge. */
        readonly property bool isHorizontal: root.tabPosition === TabView.Position.Top
                                             || root.tabPosition === TabView.Position.Bottom

        /** @brief Whether the tab bar is placed on the left edge. */
        readonly property bool isLeft: root.tabPosition === TabView.Position.Left

        /** @brief Whether the tab bar is placed on the top edge. */
        readonly property bool isTop: root.tabPosition === TabView.Position.Top

        /** @brief Whether the tab bar is placed on the right edge. */
        readonly property bool isRight: root.tabPosition === TabView.Position.Right

        /** @brief Whether the tab bar is placed on the bottom edge. */
        readonly property bool isBottom: root.tabPosition === TabView.Position.Bottom

        /**
         * @brief Implements appending a page tab.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function append(icon : string, text : string, page : Component) : void {
            stackPage.append(icon, text, page, root.defaultIsClosable)
        }

        /**
         * @brief Implements clearing all tabs and pages.
         */
        function clear() : void {
            stackPage.clear()
        }

        /**
         * @brief Implements lookup of the page component associated with a tab.
         * @param[in] index Zero-based tab index.
         * @return The page component, or null when the tab is missing.
         */
        function get(index : int) : Component {
            return stackPage.get(index)
        }

        /**
         * @brief Implements inserting a page tab.
         * @param[in] index Zero-based insertion index.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insert(index : int, icon : string, text : string, page : Component) : void {
            stackPage.insert(index, icon, text, page, root.defaultIsClosable)
        }

        /**
         * @brief Implements reordering a range of tabs and their pages.
         * @param[in] from Source index of the range.
         * @param[in] to Destination index of the range.
         * @param[in] n Number of tabs to move.
         */
        function move(from : int, to : int, n : int) : void {
            stackPage.move(from, to, n)
        }

        /**
         * @brief Implements removing a user-requested tab and notifying observers.
         * @param[in] index Zero-based tab index to remove.
         */
        function closeTab(index : int) : void {
            if (index < 0 || index >= stackPage.count) {
                console.warn("Failed to close document tab; invalid index:", index)

                return
            }

            if (root.homeTabIndex >= 0 && index === root.homeTabIndex) {
                console.warn("Failed to close document tab; home tab cannot be closed:", index)

                return
            }

            stackPage.remove(index, 1)

            root.tabClosed(index)
        }

        /**
         * @brief Implements removing a range of tabs and their pages.
         * @param[in] index First index to remove.
         * @param[in] n Number of tabs to remove.
         */
        function remove(index : int, n : int) : void {
            stackPage.remove(index, n)
        }

        /**
         * @brief Implements activating a page tab.
         * @param[in] index Zero-based tab index.
         */
        function setCurrentIndex(index : int) : void {
            stackPage.setCurrentIndex(index)
        }

        /**
         * @brief Implements updating whether a tab can be closed.
         * @param[in] index Zero-based tab index.
         * @param[in] isClosable Whether the close action is available.
         */
        function setClosable(index : int, isClosable : bool) : void {
            stackPage.setClosable(index, isClosable)
        }

        /**
         * @brief Implements updating the display text of a tab.
         * @param[in] index Zero-based tab index.
         * @param[in] text New display text.
         */
        function setText(index : int, text : string) : void {
            stackPage.setText(index, text)
        }

        /**
         * @brief Applies tab bar, border and page anchors for the configured edge.
         */
        function updateLayout() : void {
            tabBarBackground.anchors.left = undefined
            tabBarBackground.anchors.right = undefined
            tabBarBackground.anchors.top = undefined
            tabBarBackground.anchors.bottom = undefined

            tabBarBorder.anchors.left = undefined
            tabBarBorder.anchors.right = undefined
            tabBarBorder.anchors.top = undefined
            tabBarBorder.anchors.bottom = undefined

            stackPage.anchors.left = undefined
            stackPage.anchors.right = undefined
            stackPage.anchors.top = undefined
            stackPage.anchors.bottom = undefined

            if (__private.isTop) {
                tabBarBackground.anchors.left = root.left
                tabBarBackground.anchors.right = root.right
                tabBarBackground.anchors.top = root.top

                tabBarBorder.anchors.left = tabBarBackground.left
                tabBarBorder.anchors.right = tabBarBackground.right
                tabBarBorder.anchors.top = tabBarBackground.bottom

                stackPage.anchors.left = root.left
                stackPage.anchors.right = root.right
                stackPage.anchors.top = tabBarBorder.bottom
                stackPage.anchors.bottom = root.bottom
            }
            else if (__private.isBottom) {
                tabBarBackground.anchors.left = root.left
                tabBarBackground.anchors.right = root.right
                tabBarBackground.anchors.bottom = root.bottom

                tabBarBorder.anchors.left = tabBarBackground.left
                tabBarBorder.anchors.right = tabBarBackground.right
                tabBarBorder.anchors.bottom = tabBarBackground.top

                stackPage.anchors.left = root.left
                stackPage.anchors.right = root.right
                stackPage.anchors.top = root.top
                stackPage.anchors.bottom = tabBarBorder.bottom
            }
            else if (__private.isLeft) {
                tabBarBackground.anchors.left = root.left
                tabBarBackground.anchors.top = root.top
                tabBarBackground.anchors.bottom = root.bottom

                tabBarBorder.anchors.top = tabBarBackground.top
                tabBarBorder.anchors.bottom = tabBarBackground.bottom
                tabBarBorder.anchors.right = tabBarBackground.right

                stackPage.anchors.top = root.top
                stackPage.anchors.bottom = root.bottom
                stackPage.anchors.left = tabBarBorder.right
                stackPage.anchors.right = root.right
            }
            else if (__private.isRight) {
                tabBarBackground.anchors.right = root.right
                tabBarBackground.anchors.top = root.top
                tabBarBackground.anchors.bottom = root.bottom

                tabBarBorder.anchors.top = tabBarBackground.top
                tabBarBorder.anchors.bottom = tabBarBackground.bottom
                tabBarBorder.anchors.left = tabBarBackground.left

                stackPage.anchors.top = root.top
                stackPage.anchors.bottom = root.bottom
                stackPage.anchors.left = root.left
                stackPage.anchors.right = tabBarBorder.left
            }
            else {
                console.assert(false)
            }
        }
    }
}
