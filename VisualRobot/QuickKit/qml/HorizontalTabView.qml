/**
 * @file HorizontalTabView.qml
 * @brief Horizontal work tab bar with a shared stacked page container.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QuickKit 1.0
import QuickTheme 1.0

Item {
    id: root

    /** @brief Index of the active page, or -1 when no page is selected. */
    readonly property int currentIndex: stackPage.currentIndex

    /** @brief Total number of tab rows in the model. */
    readonly property int count: stackPage.count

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

    Rectangle {
        id: tabBarBackground

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
        }

        implicitHeight: __private.barHeight
        color: __private.barBackgroundColor

        ListView {
            id: listView

            anchors.fill: parent
            clip: true
            orientation: ListView.Horizontal
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            interactive: true

            model: stackPage.model
            currentIndex: stackPage.currentIndex

            delegate: HorizontalTabBar {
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

        Rectangle {
            id: tabBarBorder

            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }

            implicitHeight: __private.borderWidth
            color: __private.barBorderColor
        }
    }

    StackPage {
        id: stackPage

        anchors {
            left: parent.left
            right: parent.right
            top: tabBarBackground.bottom
            bottom: parent.bottom
        }
    }

    QtObject {
        id: __private

        /** @brief Height of the horizontal tab bar in design units. */
        readonly property real barHeight: QuickKitDef.dp(39)

        /** @brief Thickness of the border below the tab bar in design units. */
        readonly property real borderWidth: QuickKitDef.dp(1)

        /** @brief Background color of the horizontal tab bar. */
        readonly property color barBackgroundColor: QuickTheme.token("horizontalTab.barBackground",
                                                                    QuickTheme.token("color.surfaceContainerLow"))

        /** @brief Color of the border below the horizontal tab bar. */
        readonly property color barBorderColor: QuickTheme.token("color.outline")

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
                console.warn("Failed to close horizontal tab; invalid index:", index)

                return
            }

            if (root.homeTabIndex >= 0 && index === root.homeTabIndex) {
                console.warn("Failed to close horizontal tab; home tab cannot be closed:", index)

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
    }
}
