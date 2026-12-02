/**
 * @file VerticalTabView.qml
 * @brief Vertical navigation rail with a stacked page container.
 */

import QtQuick
import QtQuick.Layouts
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

    /** @brief Total number of rail entries, including separators. */
    readonly property int count: listModel.count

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
     * @brief Clears all rail entries and pages.
     */
    function clear() : void {
        __private.clear()
    }

    /**
     * @brief Returns the page component associated with an entry.
     * @param[in] index Zero-based rail index.
     * @return The page component, or null when the entry is missing or a separator.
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
     * @brief Reorders a range of rail entries and their pages.
     * @param[in] from Source index of the range.
     * @param[in] to Destination index of the range.
     * @param[in] n Number of entries to move.
     */
    function move(from : int, to : int, n : int) : void {
        __private.move(from, to, n)
    }

    /**
     * @brief Removes a range of rail entries and their pages.
     * @param[in] index First index to remove.
     * @param[in] n Number of entries to remove.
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

        model: ListModel {
            id: listModel
        }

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
            model: ListModel {
                id: pageModel
            }

            delegate: Loader {
                sourceComponent: model.page
            }
        }
    }

    QtObject {
        id: __private

        /** @brief Width of the navigation rail panel in design units. */
        readonly property real tabBarWidth: QuickKitDef.dp(64)

        /** @brief Horizontal padding between rail entries and rail edges in design units. */
        readonly property real railPaddingHorizontal: QuickKitDef.dp(7)

        /** @brief Top padding applied to the entry list in design units. */
        readonly property real railPaddingTop: QuickKitDef.dp(10)

        /** @brief Bottom padding applied to the entry list in design units. */
        readonly property real railPaddingBottom: QuickKitDef.dp(8)

        /** @brief Preferred height of a page entry in design units, sized to contain scaled content. */
        readonly property real tabBarHeight: QuickKitDef.dp(60)

        /** @brief Height reserved for a separator entry in design units. */
        readonly property real separatorHeight: QuickKitDef.dp(17)

        /** @brief Thickness of a separator line in design units. */
        readonly property real separatorWidth: QuickKitDef.dp(1)

        /** @brief Horizontal inset of a separator line in design units. */
        readonly property real separatorMarginHorizontal: QuickKitDef.dp(12)

        /** @brief Width of the rail border line in design units. */
        readonly property real borderWidth: QuickKitDef.dp(1)

        /** @brief Background color of the navigation rail. */
        readonly property color railBackgroundColor: QuickTheme.styleToken("verticalTabView.background",
                                                                           "palette.controlBackground",
                                                                           "#0C131D")

        /** @brief Color of the rail border line. */
        readonly property color railBorderColor: QuickTheme.styleToken("verticalTabView.border",
                                                                       "palette.controlBorder",
                                                                       "#263646")

        /** @brief Color of separator lines. */
        readonly property color separatorColor: QuickTheme.styleToken("verticalTabView.separator",
                                                                      "palette.divider",
                                                                      "#1F94A4B8")

        /**
         * @brief Implements appending a page tab to the end of the rail.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function append(icon : string, text : string, page : Component) : void {
            __private.insertEntry(listModel.count, false, icon, text, page)
        }

        /**
         * @brief Implements appending a separator to the end of the rail.
         */
        function appendSeparator() : void {
            __private.insertEntry(listModel.count, true, "", "", null)
        }

        /**
         * @brief Implements clearing all rail entries and pages.
         */
        function clear() : void {
            listModel.clear()
            pageModel.clear()
            listView.currentIndex = -1
        }

        /**
         * @brief Implements lookup of the page component associated with an entry.
         * @param[in] index Zero-based rail index.
         * @return The page component, or null when the entry is missing or a separator.
         */
        function get(index : int) : Component {
            if (index < 0 || index >= pageModel.count) return null

            const object = pageModel.get(index)

            if (null === object || undefined === object) return null

            return object.page
        }

        /**
         * @brief Implements inserting a page tab at the given rail index.
         * @param[in] index Zero-based insertion index.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insert(index : int, icon : string, text : string, page : Component) : void {
            __private.insertEntry(index, false, icon, text, page)
        }

        /**
         * @brief Implements inserting a separator at the given rail index.
         * @param[in] index Zero-based insertion index.
         */
        function insertSeparator(index : int) : void {
            __private.insertEntry(index, true, "", "", null)
        }

        /**
         * @brief Implements reordering a range of rail entries and their pages.
         * @param[in] from Source index of the range.
         * @param[in] to Destination index of the range.
         * @param[in] n Number of entries to move.
         */
        function move(from : int, to : int, n : int) : void {
            if (from < 0 || to < 0 || n <= 0) return

            if (from + n > listModel.count || to + n > listModel.count) return

            listModel.move(from, to, n)
            pageModel.move(from, to, n)
            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Implements removing a range of rail entries and their pages.
         * @param[in] index First index to remove.
         * @param[in] n Number of entries to remove.
         */
        function remove(index : int, n : int) : void {
            if (index < 0 || n <= 0 || index + n > listModel.count) return

            listModel.remove(index, n)
            pageModel.remove(index, n)
            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Implements activating a page tab by rail index.
         * @param[in] index Zero-based rail index.
         */
        function setCurrentIndex(index : int) : void {
            if (index < 0 || index >= listModel.count) return

            if (listModel.get(index).isSeparator) return

            listView.currentIndex = index
        }

        /**
         * @brief Inserts one rail entry while keeping both models synchronized.
         * @param[in] index Zero-based insertion index.
         * @param[in] isSeparator Whether the entry is a visual separator.
         * @param[in] icon Resource path of the tab icon.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insertEntry(index : int, isSeparator : bool, icon : string, text : string, page : Component) : void {
            if (index < 0 || index > listModel.count) return

            const isFirstPage = (0 === listModel.count && !isSeparator)

            listModel.insert(index, {"isSeparator" : isSeparator, "icon" : icon, "text" : text})
            pageModel.insert(index, {"page" : page})

            if (isFirstPage) listView.currentIndex = 0

            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Finds the first page entry in the given index range.
         * @param[in] from First index to inspect.
         * @param[in] to Index immediately after the last index to inspect.
         * @return The matching index, or -1 when the range has no page.
         */
        function findFirstPage(from : int, to : int) : int {
            for (let i = from; i < to; ++i) {
                if (!listModel.get(i).isSeparator) return i
            }

            return -1
        }

        /**
         * @brief Finds the last page entry before the given index.
         * @param[in] from First index to inspect, searching backwards.
         * @return The matching index, or -1 when no page is found.
         */
        function findLastPage(from : int) : int {
            for (let i = from; i >= 0; --i) {
                if (!listModel.get(i).isSeparator) return i
            }

            return -1
        }

        /**
         * @brief Moves the current index to the nearest valid page entry.
         */
        function normalizeCurrentIndex() : void {
            if (0 === listModel.count) {
                listView.currentIndex = -1

                return
            }

            const current = listView.currentIndex

            if (current < 0 || current >= listModel.count) {
                listView.currentIndex = __private.findFirstPage(0, listModel.count)

                return
            }

            if (!listModel.get(current).isSeparator) return

            const forward = __private.findFirstPage(current + 1, listModel.count)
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
