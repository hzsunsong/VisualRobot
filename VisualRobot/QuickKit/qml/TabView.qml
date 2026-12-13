/**
 * @file TabView.qml
 * @brief Unified entry for document and navigation tab views.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QuickKit 1.0

Item {
    id: root

    /** @brief Visual style used by the tab view. */
    enum Style {
        Document,
        Navigation
    }

    /** @brief Edge occupied by the tab bar. */
    enum Position {
        Left,
        Top,
        Right,
        Bottom
    }

    /** @brief Visual style selected for the tab view. */
    property int tabStyle: TabView.Style.Document

    /** @brief Edge that owns the tab bar. */
    property int tabPosition: TabView.Position.Top

    /** @brief Whether pages added without an explicit close state expose a close action. */
    property bool defaultIsClosable: tabStyle === TabView.Style.Document

    /** @brief Zero-based index of the home tab, or -1 when no tab is pinned as home. */
    property int homeTabIndex: 0

    /** @brief Index of the active page, or -1 when no page is selected. */
    readonly property int currentIndex: __private.currentView ? __private.currentView.currentIndex : -1

    /** @brief Total number of tab rows, including separators. */
    readonly property int count: __private.currentView ? __private.currentView.count : 0

    /** @brief Emitted after a user-requested tab has been removed from the view. */
    signal tabClosed(int index)

    /**
     * @brief Adds a page tab to the end of the model.
     * @param[in] icon Resource path of the tab icon.
     * @param[in] text Display text of the tab.
     * @param[in] page Component rendered when the tab is active.
     */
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
     * @brief Updates whether a tab exposes a close action.
     * @param[in] index Zero-based tab index.
     * @param[in] isClosable Whether the close action is available.
     * @note Only style-specific views that support close actions handle this request.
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

    Loader {
        id: styleLoader

        anchors.fill: parent

        sourceComponent: root.tabStyle === TabView.Style.Document ? documentViewComponent
                                                                  : navigationViewComponent
    }

    Component {
        id: documentViewComponent

        DocumentTabView {
            tabPosition: root.tabPosition
            defaultIsClosable: root.defaultIsClosable
            homeTabIndex: root.homeTabIndex

            onTabClosed: (index) => root.tabClosed(index)
        }
    }

    Component {
        id: navigationViewComponent

        NavigationTabView {
            tabPosition: root.tabPosition
        }
    }

    QtObject {
        id: __private

        /** @brief Active style-specific view instance used by the unified API. */
        readonly property var currentView: styleLoader.item

        /** @brief Implements appending a page tab. */
        function append(icon : string, text : string, page : Component) : void {
            if (!currentView) return

            currentView.append(icon, text, page)
        }

        /** @brief Implements appending a separator. */
        function appendSeparator() : void {
            if (!currentView) return

            currentView.appendSeparator()
        }

        /** @brief Implements clearing all tab rows and pages. */
        function clear() : void {
            if (!currentView) return

            currentView.clear()
        }

        /**
         * @brief Implements lookup of the page component associated with a tab.
         * @param[in] index Zero-based tab index.
         * @return The page component, or null when the view is unavailable.
         */
        function get(index : int) : Component {
            if (!currentView) return null

            return currentView.get(index)
        }

        /** @brief Implements inserting a page tab. */
        function insert(index : int, icon : string, text : string, page : Component) : void {
            if (!currentView) return

            currentView.insert(index, icon, text, page)
        }

        /** @brief Implements inserting a separator. */
        function insertSeparator(index : int) : void {
            if (!currentView) return

            currentView.insertSeparator(index)
        }

        /** @brief Implements reordering a range of tabs and their pages. */
        function move(from : int, to : int, n : int) : void {
            if (!currentView) return

            currentView.move(from, to, n)
        }

        /** @brief Implements removing a range of tabs and their pages. */
        function remove(index : int, n : int) : void {
            if (!currentView) return

            currentView.remove(index, n)
        }

        /** @brief Implements activating a page tab. */
        function setCurrentIndex(index : int) : void {
            if (!currentView) return

            currentView.setCurrentIndex(index)
        }

        /** @brief Implements updating whether a tab can be closed when supported. */
        function setClosable(index : int, isClosable : bool) : void {
            if (!currentView || currentView.setClosable === undefined) return

            currentView.setClosable(index, isClosable)
        }

        /** @brief Implements updating the display text of a tab. */
        function setText(index : int, text : string) : void {
            if (!currentView) return

            currentView.setText(index, text)
        }
    }
}
