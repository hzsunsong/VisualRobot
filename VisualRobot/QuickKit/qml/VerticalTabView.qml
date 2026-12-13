/**
 * @file VerticalTabView.qml
 * @brief Vertical navigation rail with a stacked page container.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QuickKit 1.0
import QuickTheme 1.0

Item {
    id: root

    /** @brief Side of the page container occupied by the navigation rail. */
    enum Alignment {
        Left,
        Right
    }

    /** @brief Rail position relative to the page container. */
    property int align: VerticalTabView.Alignment.Left

    /** @brief Index of the active page, or -1 when no page is selected. */
    readonly property int currentIndex: stackPage.currentIndex

    /** @brief Total number of rail items, including separators. */
    readonly property int count: stackPage.count

    /**
     * @brief Adds a page tab to the end of the rail.
     * @param[in] icon Resource path of the tab icon.
     * @param[in] text Display text of the tab.
     * @param[in] page Component rendered when the tab is active.
     */
    function append(icon : string, text : string, page : Component) : void {
        __private.append(icon, text, page)
    }

    /**
     * @brief Adds a separator to the end of the rail.
     */
    function appendSeparator() : void {
        __private.appendSeparator()
    }

    /**
     * @brief Clears all rail items and pages.
     */
    function clear() : void {
        __private.clear()
    }

    /**
     * @brief Returns the page component associated with an item.
     * @param[in] index Zero-based rail index.
     * @return The page component, or null when the item is missing or a separator.
     */
    function get(index : int) : Component {
        return __private.get(index)
    }

    /**
     * @brief Inserts a page tab at the given rail index.
     * @param[in] index Zero-based insertion index.
     * @param[in] icon Resource path of the tab icon.
     * @param[in] text Display text of the tab.
     * @param[in] page Component rendered when the tab is active.
     */
    function insert(index : int, icon : string, text : string, page : Component) : void {
        __private.insert(index, icon, text, page)
    }

    /**
     * @brief Inserts a separator at the given rail index.
     * @param[in] index Zero-based insertion index.
     */
    function insertSeparator(index : int) : void {
        __private.insertSeparator(index)
    }

    /**
     * @brief Reorders a range of rail items and their pages.
     * @param[in] from Source index of the range.
     * @param[in] to Destination index of the range.
     * @param[in] n Number of items to move.
     */
    function move(from : int, to : int, n : int) : void {
        __private.move(from, to, n)
    }

    /**
     * @brief Removes a range of rail items and their pages.
     * @param[in] index First index to remove.
     * @param[in] n Number of items to remove.
     */
    function remove(index : int, n : int) : void {
        __private.remove(index, n)
    }

    /**
     * @brief Activates a page tab by rail index.
     * @param[in] index Zero-based rail index.
     */
    function setCurrentIndex(index : int) : void {
        __private.setCurrentIndex(index)
    }

    /**
     * @brief Updates the display text of an existing rail item.
     * @param[in] index Zero-based rail index.
     * @param[in] text New display text.
     */
    function setText(index : int, text : string) : void {
        __private.setText(index, text)
    }

    Component.onCompleted: {
        __private.updateLayout()
    }

    onAlignChanged: {
        __private.updateLayout()
    }

    StackPage {
        id: stackPage
    }

    Rectangle {
        id: railPanel

        implicitWidth: __private.tabBarWidth
        color: __private.railBackgroundColor

        Rectangle {
            id: railBorder

            x: root.align === VerticalTabView.Alignment.Left ? parent.implicitWidth - implicitWidth : 0

            anchors {
                top: parent.top
                bottom: parent.bottom
            }

            implicitWidth: __private.borderWidth

            color: __private.railBorderColor
        }
    }

    ListView {
        id: listView

        /** @brief Scale-driven margins are bound here so resize updates are applied. */
        anchors {
            topMargin: __private.railPaddingTop
            bottomMargin: __private.railPaddingBottom
        }

        implicitWidth: __private.tabBarWidth
        clip: true
        interactive: false

        model: stackPage.model

        delegate: Item {
            id: railItemDelegate

            required property int index
            required property bool isSeparator
            required property string icon
            required property string text

            implicitWidth: listView.implicitWidth
            implicitHeight: railItemDelegate.isSeparator ? __private.separatorHeight : __private.tabBarHeight

            Rectangle {
                anchors {
                    left: railItemDelegate.left
                    right: railItemDelegate.right
                    leftMargin: __private.separatorMarginHorizontal
                    rightMargin: __private.separatorMarginHorizontal
                    verticalCenter: railItemDelegate.verticalCenter
                }

                implicitHeight: __private.separatorWidth
                visible: !!railItemDelegate.isSeparator
                color: __private.separatorColor
            }

            VerticalTabBar {
                anchors {
                    left: railItemDelegate.left
                    right: railItemDelegate.right
                    top: railItemDelegate.top
                    bottom: railItemDelegate.bottom
                    leftMargin: __private.railPaddingHorizontal
                    rightMargin: __private.railPaddingHorizontal
                }

                icon: railItemDelegate.icon
                text: railItemDelegate.text
                visible: !railItemDelegate.isSeparator
                isCurrent: !railItemDelegate.isSeparator && (stackPage.currentIndex === railItemDelegate.index)
                isIndicatorOnRight: root.align === VerticalTabView.Alignment.Right
                indicatorOffset: __private.railPaddingHorizontal

                onClicked: __private.setCurrentIndex(railItemDelegate.index)
            }
        }
    }

    QtObject {
        id: __private

        /** @brief Width of the navigation rail panel in design units. */
        readonly property real tabBarWidth: QuickKitDef.dp(66)

        /** @brief Horizontal padding between rail items and rail edges in design units. */
        readonly property real railPaddingHorizontal: QuickKitDef.dp(7)

        /** @brief Top padding applied to the item list in design units. */
        readonly property real railPaddingTop: QuickKitDef.dp(10)

        /** @brief Bottom padding applied to the item list in design units. */
        readonly property real railPaddingBottom: QuickKitDef.dp(8)

        /** @brief Minimum height of a rail item from the prototype. */
        readonly property real tabBarMinimumHeight: QuickKitDef.dp(55)

        /** @brief Natural height of a rail item: 7px padding + 21px icon + 5px gap + 18px text line + 7px padding. */
        readonly property real tabBarHeight: Math.max(tabBarMinimumHeight, QuickKitDef.dp(58))

        /** @brief Height reserved for a separator item in design units. */
        readonly property real separatorHeight: QuickKitDef.dp(17)

        /** @brief Thickness of a separator line in design units. */
        readonly property real separatorWidth: QuickKitDef.dp(1)

        /** @brief Horizontal inset of a separator line in design units. */
        readonly property real separatorMarginHorizontal: QuickKitDef.dp(12)

        /** @brief Width of the rail border line in design units. */
        readonly property real borderWidth: QuickKitDef.dp(1)

        /** @brief Background color of the navigation rail. */
        readonly property color railBackgroundColor: QuickTheme.token("verticalTab.railBackground",
                                                                    QuickTheme.token("color.surfaceContainerLow"))

        /** @brief Color of the rail border line. */
        readonly property color railBorderColor: QuickTheme.token("color.outline")

        /** @brief Color of separator lines. */
        readonly property color separatorColor: QuickTheme.token("color.outlineVariant")

        /**
         * @brief Implements appending a page item to the end of the rail.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function append(icon : string, text : string, page : Component) : void {
            stackPage.append(icon, text, page, false)
        }

        /**
         * @brief Implements appending a separator to the end of the rail.
         */
        function appendSeparator() : void {
            stackPage.appendSeparator()
        }

        /**
         * @brief Implements clearing all rail items and pages.
         */
        function clear() : void {
            stackPage.clear()
        }

        /**
         * @brief Implements lookup of the page component associated with an item.
         * @param[in] index Zero-based rail index.
         * @return The page component, or null when the item is missing or a separator.
         */
        function get(index : int) : Component {
            return stackPage.get(index)
        }

        /**
         * @brief Implements inserting a page item at the given rail index.
         * @param[in] index Zero-based insertion index.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insert(index : int, icon : string, text : string, page : Component) : void {
            stackPage.insert(index, icon, text, page, false)
        }

        /**
         * @brief Implements inserting a separator at the given rail index.
         * @param[in] index Zero-based insertion index.
         */
        function insertSeparator(index : int) : void {
            stackPage.insertSeparator(index)
        }

        /**
         * @brief Implements reordering a range of rail items and their pages.
         * @param[in] from Source index of the range.
         * @param[in] to Destination index of the range.
         * @param[in] n Number of items to move.
         */
        function move(from : int, to : int, n : int) : void {
            stackPage.move(from, to, n)
        }

        /**
         * @brief Implements removing a range of rail items and their pages.
         * @param[in] index First index to remove.
         * @param[in] n Number of items to remove.
         */
        function remove(index : int, n : int) : void {
            stackPage.remove(index, n)
        }

        /**
         * @brief Implements activating a page tab by rail index.
         * @param[in] index Zero-based rail index.
         */
        function setCurrentIndex(index : int) : void {
            stackPage.setCurrentIndex(index)
        }

        /**
         * @brief Implements updating the display text of a rail item.
         * @param[in] index Zero-based rail index.
         * @param[in] text New display text.
         */
        function setText(index : int, text : string) : void {
            stackPage.setText(index, text)
        }

        /**
         * @brief Applies rail and page anchors according to the configured alignment.
         */
        function updateLayout() : void {
            listView.anchors.left = undefined
            listView.anchors.right = undefined
            listView.anchors.top = undefined
            listView.anchors.bottom = undefined
            stackPage.anchors.left = undefined
            stackPage.anchors.right = undefined
            stackPage.anchors.top = undefined
            stackPage.anchors.bottom = undefined
            railPanel.anchors.left = undefined
            railPanel.anchors.right = undefined
            railPanel.anchors.top = undefined
            railPanel.anchors.bottom = undefined

            railPanel.anchors.top = root.top
            railPanel.anchors.bottom = root.bottom
            listView.anchors.top = root.top
            listView.anchors.bottom = root.bottom
            stackPage.anchors.top = root.top
            stackPage.anchors.bottom = root.bottom

            switch (root.align) {
                case VerticalTabView.Alignment.Left: {
                    railPanel.anchors.left = root.left
                    listView.anchors.left = root.left
                    stackPage.anchors.left = railPanel.right
                    stackPage.anchors.right = root.right
                }
                    break
                case VerticalTabView.Alignment.Right: {
                    railPanel.anchors.right = root.right
                    listView.anchors.right = root.right
                    stackPage.anchors.left = root.left
                    stackPage.anchors.right = railPanel.left
                }
                    break
                default:
                    console.assert(false)
                    break
            }
        }
    }
}
