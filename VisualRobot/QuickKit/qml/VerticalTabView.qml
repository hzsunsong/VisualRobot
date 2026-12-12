/**
 * @file VerticalTabView.qml
 * @brief Vertical navigation rail with a stacked page container.
 */

import QtQuick
import QtQuick.Layouts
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
    readonly property int currentIndex: listView.currentIndex

    /** @brief Total number of rail items, including separators. */
    readonly property int count: tabModel.count

    /** @brief Typed model that owns rail items and their page components. */
    TabViewModel {
        id: tabModel
    }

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
        __private.normalizeCurrentIndex()
    }

    onAlignChanged: {
        __private.updateLayout()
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

        model: tabModel

        delegate: Item {
            implicitWidth: listView.implicitWidth
            implicitHeight: model.isSeparator ? __private.separatorHeight : __private.tabBarHeight

            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    leftMargin: __private.separatorMarginHorizontal
                    rightMargin: __private.separatorMarginHorizontal
                    verticalCenter: parent.verticalCenter
                }

                implicitHeight: __private.separatorWidth
                visible: !!model.isSeparator
                color: __private.separatorColor
            }

            VerticalTabBar {
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    bottom: parent.bottom
                    leftMargin: __private.railPaddingHorizontal
                    rightMargin: __private.railPaddingHorizontal
                }

                icon: model.icon
                text: model.text
                visible: !model.isSeparator
                isCurrent: !model.isSeparator && (listView.currentIndex === index)
                isIndicatorOnRight: root.align === VerticalTabView.Alignment.Right
                indicatorOffset: __private.railPaddingHorizontal

                onClicked: __private.setCurrentIndex(index)
            }
        }
    }

    StackLayout {
        id: stackLayout

        currentIndex: listView.currentIndex

        Repeater {
            model: tabModel

            delegate: Loader {
                sourceComponent: model.page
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
            __private.insertItem(tabModel.count, false, icon, text, page)
        }

        /**
         * @brief Implements appending a separator to the end of the rail.
         */
        function appendSeparator() : void {
            __private.insertItem(tabModel.count, true, "", "", null)
        }

        /**
         * @brief Implements clearing all rail items and pages.
         */
        function clear() : void {
            tabModel.clear()
            listView.currentIndex = -1
        }

        /**
         * @brief Implements lookup of the page component associated with an item.
         * @param[in] index Zero-based rail index.
         * @return The page component, or null when the item is missing or a separator.
         */
        function get(index : int) : Component {
            if (index < 0 || index >= tabModel.count) return null

            const object = tabModel.get(index)

            if (null === object || undefined === object) return null

            return object.page
        }

        /**
         * @brief Implements inserting a page item at the given rail index.
         * @param[in] index Zero-based insertion index.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insert(index : int, icon : string, text : string, page : Component) : void {
            __private.insertItem(index, false, icon, text, page)
        }

        /**
         * @brief Implements inserting a separator at the given rail index.
         * @param[in] index Zero-based insertion index.
         */
        function insertSeparator(index : int) : void {
            __private.insertItem(index, true, "", "", null)
        }

        /**
         * @brief Implements reordering a range of rail items and their pages.
         * @param[in] from Source index of the range.
         * @param[in] to Destination index of the range.
         * @param[in] n Number of items to move.
         */
        function move(from : int, to : int, n : int) : void {
            if (from < 0 || to < 0 || n <= 0) return

            if (from + n > tabModel.count || to + n > tabModel.count) return

            if (!tabModel.move(from, to, n)) {
                console.warn("Failed to move tab items:", from, to, n)

                return
            }

            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Implements removing a range of rail items and their pages.
         * @param[in] index First index to remove.
         * @param[in] n Number of items to remove.
         */
        function remove(index : int, n : int) : void {
            if (index < 0 || n <= 0 || index + n > tabModel.count) return

            if (!tabModel.remove(index, n)) {
                console.warn("Failed to remove tab items:", index, n)

                return
            }

            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Implements activating a page tab by rail index.
         * @param[in] index Zero-based rail index.
         */
        function setCurrentIndex(index : int) : void {
            if (index < 0 || index >= tabModel.count) return

            const item = tabModel.get(index)

            if (null === item || undefined === item || item.isSeparator) return

            listView.currentIndex = index
        }

        /**
         * @brief Implements updating the display text of a rail item.
         * @param[in] index Zero-based rail index.
         * @param[in] text New display text.
         */
        function setText(index : int, text : string) : void {
            if (index < 0 || index >= tabModel.count) return

            if (!tabModel.setText(index, text)) {
                console.warn("Failed to update tab item text:", index)

                return
            }
        }

        /**
         * @brief Inserts one rail item and its page component into the shared model.
         * @param[in] index Zero-based insertion index.
         * @param[in] isSeparator Whether the item is a visual separator.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insertItem(index : int, isSeparator : bool, icon : string, text : string, page : Component) : void {
            if (index < 0 || index > tabModel.count) return

            const isFirstPage = (0 === tabModel.count && !isSeparator)

            const inserted = tabModel.insert(index, {
                "isSeparator" : isSeparator,
                "icon" : icon,
                "text" : text,
                "page" : page
            })

            if (!inserted) {
                console.warn("Failed to insert tab item at index:", index)

                return
            }

            if (isFirstPage) listView.currentIndex = 0

            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Finds the first page item in the given index range.
         * @param[in] from First index to inspect.
         * @param[in] to Index immediately after the last index to inspect.
         * @return The matching index, or -1 when the range has no page.
         */
        function findFirstPage(from : int, to : int) : int {
            for (let i = from; i < to; ++i) {
                const item = tabModel.get(i)

                if (null !== item && undefined !== item && !item.isSeparator) return i
            }

            return -1
        }

        /**
         * @brief Finds the last page item before the given index.
         * @param[in] from First index to inspect, searching backwards.
         * @return The matching index, or -1 when no page is found.
         */
        function findLastPage(from : int) : int {
            for (let i = from; i >= 0; --i) {
                const item = tabModel.get(i)

                if (null !== item && undefined !== item && !item.isSeparator) return i
            }

            return -1
        }

        /**
         * @brief Moves the current index to the nearest valid page item.
         */
        function normalizeCurrentIndex() : void {
            if (0 === tabModel.count) {
                listView.currentIndex = -1

                return
            }

            const current = listView.currentIndex

            if (current < 0 || current >= tabModel.count) {
                listView.currentIndex = __private.findFirstPage(0, tabModel.count)

                return
            }

            const item = tabModel.get(current)

            if (null === item || undefined === item || !item.isSeparator) return

            const forward = __private.findFirstPage(current + 1, tabModel.count)
            listView.currentIndex = forward >= 0 ? forward : __private.findLastPage(current - 1)
        }

        /**
         * @brief Applies rail and page anchors according to the configured alignment.
         */
        function updateLayout() : void {
            listView.anchors.left = undefined
            listView.anchors.right = undefined
            listView.anchors.top = undefined
            listView.anchors.bottom = undefined
            stackLayout.anchors.left = undefined
            stackLayout.anchors.right = undefined
            stackLayout.anchors.top = undefined
            stackLayout.anchors.bottom = undefined
            railPanel.anchors.left = undefined
            railPanel.anchors.right = undefined
            railPanel.anchors.top = undefined
            railPanel.anchors.bottom = undefined

            railPanel.anchors.top = root.top
            railPanel.anchors.bottom = root.bottom
            listView.anchors.top = root.top
            listView.anchors.bottom = root.bottom
            stackLayout.anchors.top = root.top
            stackLayout.anchors.bottom = root.bottom

            switch (root.align) {
                case VerticalTabView.Alignment.Left: {
                    railPanel.anchors.left = root.left
                    listView.anchors.left = root.left
                    stackLayout.anchors.left = railPanel.right
                    stackLayout.anchors.right = root.right
                }
                    break
                case VerticalTabView.Alignment.Right: {
                    railPanel.anchors.right = root.right
                    listView.anchors.right = root.right
                    stackLayout.anchors.left = root.left
                    stackLayout.anchors.right = railPanel.left
                }
                    break
                default:
                    console.assert(false)
                    break
            }
        }
    }
}
