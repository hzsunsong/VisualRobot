/**
 * @file StackPage.qml
 * @brief Shared page container that binds a typed tab model to a StackLayout.
 */

import QtQuick
import QtQuick.Layouts
import QuickKit 1.0

Item {
    id: root

    /** @brief Typed model shared by the tab bar and the page stack. */
    property alias model: tabModel

    /** @brief Index of the active page row, including separator rows in the model. */
    property int currentIndex: -1

    /** @brief Total number of model rows, including separators. */
    readonly property int count: tabModel.count

    TabViewModel {
        id: tabModel
    }

    StackLayout {
        id: stackLayout

        anchors.fill: parent
        currentIndex: root.currentIndex

        Repeater {
            model: tabModel

            Loader {
                sourceComponent: model.page
            }
        }
    }

    Component.onCompleted: {
        __private.normalizeCurrentIndex()
    }

    /**
     * @brief Adds a page item to the end of the model.
     * @param[in] icon Resource path associated with the tab.
     * @param[in] text Display text of the tab.
     * @param[in] page Component rendered when the tab is active.
     * @param[in] isClosable Whether the tab exposes a close action.
     */
    function append(icon : string, text : string, page : Component, isClosable : bool) : void {
        __private.append(icon, text, page, isClosable)
    }

    /**
     * @brief Adds a separator to the end of the model.
     */
    function appendSeparator() : void {
        __private.appendSeparator()
    }

    /**
     * @brief Removes all model rows and resets the current index.
     */
    function clear() : void {
        __private.clear()
    }

    /**
     * @brief Returns the page component associated with a row.
     * @param[in] index Zero-based model row.
     * @return The page component, or null when the row is missing or a separator.
     */
    function get(index : int) : Component {
        return __private.get(index)
    }

    /**
     * @brief Inserts a page item at a model row.
     * @param[in] index Zero-based insertion row.
     * @param[in] icon Resource path associated with the tab.
     * @param[in] text Display text of the tab.
     * @param[in] page Component rendered when the tab is active.
     * @param[in] isClosable Whether the tab exposes a close action.
     */
    function insert(index : int, icon : string, text : string, page : Component, isClosable : bool) : void {
        __private.insert(index, icon, text, page, isClosable)
    }

    /**
     * @brief Inserts a separator at a model row.
     * @param[in] index Zero-based insertion row.
     */
    function insertSeparator(index : int) : void {
        __private.insertSeparator(index)
    }

    /**
     * @brief Reorders a range of model rows.
     * @param[in] from Source row of the range.
     * @param[in] to Destination row of the range.
     * @param[in] n Number of rows to move.
     */
    function move(from : int, to : int, n : int) : void {
        __private.move(from, to, n)
    }

    /**
     * @brief Removes a range of model rows.
     * @param[in] index First row to remove.
     * @param[in] n Number of rows to remove.
     */
    function remove(index : int, n : int) : void {
        __private.remove(index, n)
    }

    /**
     * @brief Activates a page row.
     * @param[in] index Zero-based model row.
     */
    function setCurrentIndex(index : int) : void {
        __private.setCurrentIndex(index)
    }

    /**
     * @brief Updates the display text of a model row.
     * @param[in] index Zero-based model row.
     * @param[in] text New display text.
     */
    function setText(index : int, text : string) : void {
        __private.setText(index, text)
    }

    /**
     * @brief Updates whether a page item exposes a close action.
     * @param[in] index Zero-based model row.
     * @param[in] isClosable Whether the close action is available.
     */
    function setClosable(index : int, isClosable : bool) : void {
        __private.setClosable(index, isClosable)
    }

    QtObject {
        id: __private

        /**
         * @brief Implements appending a page item.
         * @param[in] icon Resource path associated with the tab.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         * @param[in] isClosable Whether the tab exposes a close action.
         */
        function append(icon : string, text : string, page : Component, isClosable : bool) : void {
            __private.insertItem(tabModel.count, false, icon, text, page, isClosable)
        }

        /**
         * @brief Implements appending a separator.
         */
        function appendSeparator() : void {
            __private.insertItem(tabModel.count, true, "", "", null)
        }

        /**
         * @brief Implements clearing all model rows.
         */
        function clear() : void {
            tabModel.clear()
            root.currentIndex = -1
        }

        /**
         * @brief Returns the page component associated with a row.
         * @param[in] index Zero-based model row.
         * @return The page component, or null when the row is missing or a separator.
         */
        function get(index : int) : Component {
            if (index < 0 || index >= tabModel.count) return null

            const object = tabModel.get(index)

            if (null === object || undefined === object) return null

            return object.page
        }

        /**
         * @brief Inserts one model row with its optional page component.
         * @param[in] index Zero-based insertion row.
         * @param[in] isSeparator Whether the row is a visual separator.
         * @param[in] icon Resource path associated with the tab.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insertItem(index : int, isSeparator : bool, icon : string, text : string, page : Component, isClosable : bool) : void {
            if (index < 0 || index > tabModel.count) return

            const isFirstPage = (0 === tabModel.count && !isSeparator)

            const inserted = tabModel.insert(index, {
                "isSeparator" : isSeparator,
                "icon" : icon,
                "text" : text,
                "page" : page,
                "isClosable" : isClosable
            })

            if (!inserted) {
                console.warn("Failed to insert stack page item at index:", index)

                return
            }

            if (isFirstPage) root.currentIndex = 0

            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Implements inserting a page item.
         * @param[in] index Zero-based insertion row.
         * @param[in] icon Resource path associated with the tab.
         * @param[in] text Display text of the tab.
         * @param[in] page Component rendered when the tab is active.
         */
        function insert(index : int, icon : string, text : string, page : Component, isClosable : bool) : void {
            __private.insertItem(index, false, icon, text, page, isClosable)
        }

        /**
         * @brief Implements inserting a separator.
         * @param[in] index Zero-based insertion row.
         */
        function insertSeparator(index : int) : void {
            __private.insertItem(index, true, "", "", null)
        }

        /**
         * @brief Implements reordering model rows.
         * @param[in] from Source row of the range.
         * @param[in] to Destination row of the range.
         * @param[in] n Number of rows to move.
         */
        function move(from : int, to : int, n : int) : void {
            if (from < 0 || to < 0 || n <= 0) return

            if (from + n > tabModel.count || to + n > tabModel.count) return

            if (!tabModel.move(from, to, n)) {
                console.warn("Failed to move stack page items:", from, to, n)

                return
            }

            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Implements removing model rows.
         * @param[in] index First row to remove.
         * @param[in] n Number of rows to remove.
         * @note Removes rows before the current selection by shifting its index so the
         *       same page stays active.
         */
        function remove(index : int, n : int) : void {
            if (index < 0 || n <= 0 || index + n > tabModel.count) return

            const previousCurrentIndex = root.currentIndex

            if (!tabModel.remove(index, n)) {
                console.warn("Failed to remove stack page items:", index, n)

                return
            }

            if (previousCurrentIndex < index) {
                /* The current row is located before the removed range and keeps its index. */
            }
            else if (previousCurrentIndex >= index + n) {
                root.currentIndex = previousCurrentIndex - n
            }

            __private.normalizeCurrentIndex()
        }

        /**
         * @brief Implements activating a page row.
         * @param[in] index Zero-based model row.
         */
        function setCurrentIndex(index : int) : void {
            if (index < 0 || index >= tabModel.count) return

            const item = tabModel.get(index)

            if (null === item || undefined === item || item.isSeparator) return

            root.currentIndex = index
        }

        /**
         * @brief Implements updating a model row text.
         * @param[in] index Zero-based model row.
         * @param[in] text New display text.
         */
        function setText(index : int, text : string) : void {
            if (index < 0 || index >= tabModel.count) return

            if (!tabModel.setText(index, text)) {
                console.warn("Failed to update stack page item text:", index)

                return
            }
        }

        /**
         * @brief Implements updating whether a page item can be closed.
         * @param[in] index Zero-based model row.
         * @param[in] isClosable Whether the close action is available.
         */
        function setClosable(index : int, isClosable : bool) : void {
            if (index < 0 || index >= tabModel.count) return

            if (!tabModel.setClosable(index, isClosable)) {
                console.warn("Failed to update stack page item closable state:", index)

                return
            }
        }

        /**
         * @brief Finds the first page row in a range.
         * @param[in] from First row to inspect.
         * @param[in] to Row immediately after the last row to inspect.
         * @return The matching row, or -1 when the range has no page row.
         */
        function findFirstPage(from : int, to : int) : int {
            for (let i = from; i < to; ++i) {
                const item = tabModel.get(i)

                if (null !== item && undefined !== item && !item.isSeparator) return i
            }

            return -1
        }

        /**
         * @brief Finds the last page row before a row.
         * @param[in] from First row to inspect, searching backwards.
         * @return The matching row, or -1 when no page row is found.
         */
        function findLastPage(from : int) : int {
            for (let i = from; i >= 0; --i) {
                const item = tabModel.get(i)

                if (null !== item && undefined !== item && !item.isSeparator) return i
            }

            return -1
        }

        /**
         * @brief Moves the current index to the nearest valid page row.
         */
        function normalizeCurrentIndex() : void {
            if (0 === tabModel.count) {
                root.currentIndex = -1

                return
            }

            const activeIndex = root.currentIndex

            if (activeIndex < 0 || activeIndex >= tabModel.count) {
                root.currentIndex = __private.findFirstPage(0, tabModel.count)

                return
            }

            const item = tabModel.get(activeIndex)

            if (null === item || undefined === item || !item.isSeparator) return

            const forward = __private.findFirstPage(activeIndex + 1, tabModel.count)
            root.currentIndex = forward >= 0 ? forward : __private.findLastPage(activeIndex - 1)
        }
    }
}
