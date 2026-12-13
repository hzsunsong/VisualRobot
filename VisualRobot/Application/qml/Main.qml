/**
 * @file Main.qml
 * @brief Tabbed host loading available UI plugin components.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QuickKit 1.0
import QuickTheme 1.0

ApplicationWindow {
    id: root

    width: __private.defaultWidth
    height: __private.defaultHeight
    title: qsTr("Visual Robot")
    color: __private.windowBackground
    visible: true

    /** @brief Applies the theme font as the default font of the whole window. */
    font {
        pixelSize: QuickKitDef.sp(QuickTheme.token("typography.bodyMedium.size"))
    }

    header: MenuBar {
        id: themeMenuBar

        implicitHeight: __private.menuBarHeight

        background: Rectangle {
            color: __private.menuBarBackground
        }

        delegate: MenuBarItem {
            id: themeMenuBarItem

            implicitHeight: __private.menuBarHeight
            leftPadding: QuickKitDef.dp(12)
            rightPadding: QuickKitDef.dp(12)
            topPadding: 0
            bottomPadding: 0
            topInset: 0
            bottomInset: 0
            leftInset: 0
            rightInset: 0

            font {
                pixelSize: __private.menuFontPixelSize
            }

            palette {
                buttonText: __private.menuBarForeground
                text: __private.menuBarForeground
            }

            background: Rectangle {
                color: themeMenuBarItem.hovered ? __private.menuBarHoveredBackground
                                                : __private.menuBarBackground
            }
        }

        Menu {
            id: themeMenu

            title: qsTr("Theme")

            onAboutToShow: __private.syncThemeSelection()

            topInset: 0
            bottomInset: 0
            leftInset: 0
            rightInset: 0

            /**
             * @brief Computes the widest menu item width so the popup adapts to its content.
             * @return The largest implicit item width, or zero when the menu has no items.
             * @note The style content view reports no implicit width, so the popup size
             *       must be derived from the items themselves.
             */
            readonly property real contentImplicitWidth: {
                let widestItemWidth = 0

                for (let i = 0; i < count; ++i) {
                    const menuItem = itemAt(i)

                    if (menuItem) widestItemWidth = Math.max(widestItemWidth, menuItem.implicitWidth)
                }

                return widestItemWidth
            }

            background: Rectangle {
                implicitWidth: themeMenu.contentImplicitWidth + themeMenu.leftPadding + themeMenu.rightPadding

                color: __private.menuBackground
                border {
                    color: __private.menuBorder
                    width: QuickKitDef.dp(1)
                }
            }

            /** @brief Restricts the built-in theme choices to a single checked item. */
            ActionGroup {
                id: themeActionGroup

                exclusive: true
            }

            MenuItem {
                id: darkThemeMenuItem

                text: qsTr("Dark")
                checkable: true
                ActionGroup.group: themeActionGroup

                leftPadding: QuickKitDef.dp(12)
                rightPadding: QuickKitDef.dp(12)

                font {
                    pixelSize: __private.menuFontPixelSize
                }

                palette {
                    windowText: darkThemeMenuItem.checked ? __private.menuItemSelectedForeground
                                                          : __private.menuItemForeground
                    text: darkThemeMenuItem.checked ? __private.menuItemSelectedForeground
                                                    : __private.menuItemForeground
                }

                background: Rectangle {
                    color: darkThemeMenuItem.checked ? __private.menuItemSelectedBackground
                                                     : (darkThemeMenuItem.hovered ? __private.menuItemHoveredBackground
                                                                                  : __private.menuItemBackground)
                }

                indicator: Rectangle {
                    x: darkThemeMenuItem.leftPadding
                    y: darkThemeMenuItem.topPadding + (darkThemeMenuItem.availableHeight - height) / 2

                    width: QuickKitDef.dp(8)
                    height: QuickKitDef.dp(8)
                    implicitWidth: width
                    implicitHeight: height
                    color: __private.menuItemIndicator
                    visible: darkThemeMenuItem.checked
                }

                onTriggered: __private.selectTheme(__private.darkThemeName)
            }

            MenuItem {
                id: lightThemeMenuItem

                text: qsTr("Light")
                checkable: true
                ActionGroup.group: themeActionGroup

                leftPadding: QuickKitDef.dp(12)
                rightPadding: QuickKitDef.dp(12)

                font {
                    pixelSize: __private.menuFontPixelSize
                }

                palette {
                    windowText: lightThemeMenuItem.checked ? __private.menuItemSelectedForeground
                                                           : __private.menuItemForeground
                    text: lightThemeMenuItem.checked ? __private.menuItemSelectedForeground
                                                     : __private.menuItemForeground
                }

                background: Rectangle {
                    color: lightThemeMenuItem.checked ? __private.menuItemSelectedBackground
                                                      : (lightThemeMenuItem.hovered ? __private.menuItemHoveredBackground
                                                                                    : __private.menuItemBackground)
                }

                indicator: Rectangle {
                    x: lightThemeMenuItem.leftPadding
                    y: lightThemeMenuItem.topPadding + (lightThemeMenuItem.availableHeight - height) / 2

                    width: QuickKitDef.dp(8)
                    height: QuickKitDef.dp(8)
                    implicitWidth: width
                    implicitHeight: height
                    color: __private.menuItemIndicator
                    visible: lightThemeMenuItem.checked
                }

                onTriggered: __private.selectTheme(__private.lightThemeName)
            }
        }

        Menu {
            id: languageMenu

            title: qsTr("Language")

            onAboutToShow: __private.syncLanguageSelection()

            topInset: 0
            bottomInset: 0
            leftInset: 0
            rightInset: 0

            /**
             * @brief Computes the widest menu item width so the popup adapts to its content.
             * @return The largest implicit item width, or zero when the menu has no items.
             */
            readonly property real contentImplicitWidth: {
                let widestItemWidth = 0

                for (let i = 0; i < count; ++i) {
                    const menuItem = itemAt(i)

                    if (menuItem) widestItemWidth = Math.max(widestItemWidth, menuItem.implicitWidth)
                }

                return widestItemWidth
            }

            background: Rectangle {
                implicitWidth: languageMenu.contentImplicitWidth + languageMenu.leftPadding + languageMenu.rightPadding

                color: __private.menuBackground
                border {
                    color: __private.menuBorder
                    width: QuickKitDef.dp(1)
                }
            }

            /** @brief Restricts the built-in language choices to a single checked item. */
            ActionGroup {
                id: languageActionGroup

                exclusive: true
            }

            MenuItem {
                id: simplifiedChineseMenuItem

                text: "简体中文"
                checkable: true
                ActionGroup.group: languageActionGroup

                leftPadding: QuickKitDef.dp(12)
                rightPadding: QuickKitDef.dp(12)

                font {
                    pixelSize: __private.menuFontPixelSize
                }

                palette {
                    windowText: simplifiedChineseMenuItem.checked ? __private.menuItemSelectedForeground
                                                                  : __private.menuItemForeground
                    text: simplifiedChineseMenuItem.checked ? __private.menuItemSelectedForeground
                                                            : __private.menuItemForeground
                }

                background: Rectangle {
                    color: simplifiedChineseMenuItem.checked ? __private.menuItemSelectedBackground
                                                             : (simplifiedChineseMenuItem.hovered ? __private.menuItemHoveredBackground
                                                                                                  : __private.menuItemBackground)
                }

                indicator: Rectangle {
                    x: simplifiedChineseMenuItem.leftPadding
                    y: simplifiedChineseMenuItem.topPadding + (simplifiedChineseMenuItem.availableHeight - height) / 2

                    width: QuickKitDef.dp(8)
                    height: QuickKitDef.dp(8)
                    implicitWidth: width
                    implicitHeight: height
                    color: __private.menuItemIndicator
                    visible: simplifiedChineseMenuItem.checked
                }

                onTriggered: __private.selectLocale(__private.simplifiedChineseLocaleName)
            }

            MenuItem {
                id: traditionalChineseMenuItem

                text: "繁體中文"
                checkable: true
                ActionGroup.group: languageActionGroup

                leftPadding: QuickKitDef.dp(12)
                rightPadding: QuickKitDef.dp(12)

                font {
                    pixelSize: __private.menuFontPixelSize
                }

                palette {
                    windowText: traditionalChineseMenuItem.checked ? __private.menuItemSelectedForeground
                                                                   : __private.menuItemForeground
                    text: traditionalChineseMenuItem.checked ? __private.menuItemSelectedForeground
                                                             : __private.menuItemForeground
                }

                background: Rectangle {
                    color: traditionalChineseMenuItem.checked ? __private.menuItemSelectedBackground
                                                             : (traditionalChineseMenuItem.hovered ? __private.menuItemHoveredBackground
                                                                                                  : __private.menuItemBackground)
                }

                indicator: Rectangle {
                    x: traditionalChineseMenuItem.leftPadding
                    y: traditionalChineseMenuItem.topPadding + (traditionalChineseMenuItem.availableHeight - height) / 2

                    width: QuickKitDef.dp(8)
                    height: QuickKitDef.dp(8)
                    implicitWidth: width
                    implicitHeight: height
                    color: __private.menuItemIndicator
                    visible: traditionalChineseMenuItem.checked
                }

                onTriggered: __private.selectLocale(__private.traditionalChineseLocaleName)
            }

            MenuItem {
                id: englishMenuItem

                text: "English"
                checkable: true
                ActionGroup.group: languageActionGroup

                leftPadding: QuickKitDef.dp(12)
                rightPadding: QuickKitDef.dp(12)

                font {
                    pixelSize: __private.menuFontPixelSize
                }

                palette {
                    windowText: englishMenuItem.checked ? __private.menuItemSelectedForeground
                                                        : __private.menuItemForeground
                    text: englishMenuItem.checked ? __private.menuItemSelectedForeground
                                                  : __private.menuItemForeground
                }

                background: Rectangle {
                    color: englishMenuItem.checked ? __private.menuItemSelectedBackground
                                                   : (englishMenuItem.hovered ? __private.menuItemHoveredBackground
                                                                              : __private.menuItemBackground)
                }

                indicator: Rectangle {
                    x: englishMenuItem.leftPadding
                    y: englishMenuItem.topPadding + (englishMenuItem.availableHeight - height) / 2

                    width: QuickKitDef.dp(8)
                    height: QuickKitDef.dp(8)
                    implicitWidth: width
                    implicitHeight: height
                    color: __private.menuItemIndicator
                    visible: englishMenuItem.checked
                }

                onTriggered: __private.selectLocale(__private.englishLocaleName)
            }
        }
    }

    onWidthChanged: {
        __private.updateScaleFactor()
    }

    onHeightChanged: {
        __private.updateScaleFactor()
    }

    Component.onCompleted: {
        __private.updateScaleFactor()
        __private.syncThemeSelection()
        I18nSet.initialize(__private.supportedLocales,
                           __private.englishLocaleName,
                           __private.qmPathTemplate)
        __private.syncLanguageSelection()
    }

    HorizontalTabView {
        id: tabView

        anchors {
            fill: parent
            topMargin: QuickKitDef.dp(4)
        }

        onTabCloseRequested: (index) => __private.closeApplicationPluginTab(index)

        Component.onCompleted: {
            __private.loadApplicationPlugins()
        }
    }

    Connections {
        target: I18nSet

        /** @brief Refreshes navigation labels produced by C++ plugin descriptors. */
        function onLanguageChanged() : void {
            __private.refreshPluginLabels()
        }
    }

    QtObject {
        id: __private

        /** @brief Reference width used to derive the uniform UI scale factor. */
        readonly property int defaultWidth: 1366

        /** @brief Reference height used to derive the uniform UI scale factor. */
        readonly property int defaultHeight: 768

        /** @brief Compact height shared by the menu bar and its items. */
        readonly property real menuBarHeight: QuickKitDef.dp(24)

        /** @brief Scale factor derived from the current window width. */
        readonly property real widthScale: root.width / defaultWidth

        /** @brief Scale factor derived from the current window height. */
        readonly property real heightScale: root.height / defaultHeight

        /** @brief Uniform scale factor that keeps layout and fonts in sync. */
        readonly property real uiScale: Math.min(widthScale, heightScale)

        /** @brief Stable plugin id kept open as the non-closable work tab. */
        readonly property string fixedPluginId: "MonitorPlugin"

        /** @brief Stable plugin ids of the tabs currently loaded into the view. */
        property var openPluginIds: []

        /** @brief Registered name of the built-in dark theme. */
        readonly property string darkThemeName: "Dark"

        /** @brief Registered name of the built-in light theme. */
        readonly property string lightThemeName: "Light"

        /** @brief Locale code of Simplified Chinese. */
        readonly property string simplifiedChineseLocaleName: "zh_CN"

        /** @brief Locale code of Traditional Chinese. */
        readonly property string traditionalChineseLocaleName: "zh_TW"

        /** @brief Locale code of English. */
        readonly property string englishLocaleName: "en_US"

        /** @brief Locale codes supported by this application. */
        readonly property var supportedLocales: [
            __private.englishLocaleName,
            __private.simplifiedChineseLocaleName,
            __private.traditionalChineseLocaleName
        ]

        /** @brief Resource path template of the embedded translation catalogs. */
        readonly property string qmPathTemplate: ":/i18n/VisualRobot_%1.qm"

        /** @brief Follows the active theme so the menu reflects external theme changes. */
        readonly property string activeThemeName: QuickTheme.themeName

        onActiveThemeNameChanged: __private.syncThemeSelection()

        /** @brief Follows the active locale so the menu reflects runtime language changes. */
        readonly property string activeLocaleName: I18nSet.currentLocale

        onActiveLocaleNameChanged: __private.syncLanguageSelection()

        /** @brief Scaled menu font size resolved from the theme. */
        readonly property real menuFontPixelSize: QuickKitDef.sp(QuickTheme.token("typography.bodyMedium.size"))

        /** @brief Background color of the menu bar. */
        readonly property color menuBarBackground: QuickTheme.token("color.surfaceContainerLow")

        /** @brief Background color of the hovered menu bar entry. */
        readonly property color menuBarHoveredBackground: QuickTheme.token("color.surfaceContainer")

        /** @brief Foreground color of the menu bar entries. */
        readonly property color menuBarForeground: QuickTheme.token("color.onSurface")

        /** @brief Background color of the menu popup. */
        readonly property color menuBackground: QuickTheme.token("color.surfaceContainer")

        /** @brief Border color of the menu popup. */
        readonly property color menuBorder: QuickTheme.token("color.outlineVariant")

        /** @brief Background color of an unselected menu item. */
        readonly property color menuItemBackground: QuickTheme.token("color.surfaceContainer")

        /** @brief Background color of a hovered menu item. */
        readonly property color menuItemHoveredBackground: QuickTheme.token("color.surfaceContainerHigh")

        /** @brief Foreground color of an unselected menu item. */
        readonly property color menuItemForeground: QuickTheme.token("color.onSurface")

        /** @brief Background color of the checked menu item. */
        readonly property color menuItemSelectedBackground: QuickTheme.token("color.secondaryContainer")

        /** @brief Foreground color of the checked menu item. */
        readonly property color menuItemSelectedForeground: QuickTheme.token("color.onSecondaryContainer")

        /** @brief Color of the check indicator inside a menu item. */
        readonly property color menuItemIndicator: QuickTheme.token("color.primary")

        /** @brief Background color of the application window. */
        readonly property color windowBackground: QuickTheme.token("color.surface")

        /**
         * @brief Applies the uniform scale factor to QuickKit definitions.
         */
        function updateScaleFactor() : void {
            QuickKitDef.uiScale = uiScale
        }

        /**
         * @brief Applies a built-in theme and restores the menu selection afterwards.
         * @param[in] themeName Registered name of the theme to activate.
         */
        function selectTheme(themeName : string) : void {
            if (!QuickTheme.setTheme(themeName))
                console.warn("Failed to switch theme:", themeName)

            __private.syncThemeSelection()
        }

        /** @brief Keeps the checkable theme menu items aligned with the active theme. */
        function syncThemeSelection() : void {
            darkThemeMenuItem.checked = __private.activeThemeName === __private.darkThemeName
            lightThemeMenuItem.checked = __private.activeThemeName === __private.lightThemeName
        }

        /**
         * @brief Applies a locale selected from the language menu.
         * @param[in] localeName Locale code selected by the user.
         */
        function selectLocale(localeName : string) : void {
            if (!I18nSet.setLocale(localeName))
                console.warn("Failed to switch language:", localeName)

            __private.syncLanguageSelection()
        }

        /** @brief Keeps the checkable language menu items aligned with the active locale. */
        function syncLanguageSelection() : void {
            simplifiedChineseMenuItem.checked = __private.activeLocaleName === __private.simplifiedChineseLocaleName
            traditionalChineseMenuItem.checked = __private.activeLocaleName === __private.traditionalChineseLocaleName
            englishMenuItem.checked = __private.activeLocaleName === __private.englishLocaleName
        }

        /**
         * @brief Refreshes labels of the plugin tabs that remain open.
         */
        function refreshPluginLabels() : void {
            const applicationPlugins = $app.applicationPlugins()

            for (let i = 0; i < applicationPlugins.length; ++i) {
                const applicationPlugin = applicationPlugins[i]

                if (null === applicationPlugin) continue

                const tabIndex = openPluginIds.indexOf(applicationPlugin["id"])

                if (tabIndex >= 0) tabView.setText(tabIndex, applicationPlugin["name"])
            }
        }

        /**
         * @brief Closes a plugin tab previously loaded into the horizontal view.
         * @param[in] index Zero-based tab index requested for closure.
         */
        function closeApplicationPluginTab(index : int) : void {
            if (index < 0 || index >= openPluginIds.length) {
                console.warn("Failed to close application plugin tab; invalid index:", index)

                return
            }

            const pluginId = openPluginIds[index]

            tabView.remove(index, 1)
            openPluginIds.splice(index, 1)

            console.log("Closed application plugin tab:", pluginId)
        }

        /** @brief Loads application plugin pages into the horizontal tab view. */
        function loadApplicationPlugins() : void {
            tabView.clear()
            openPluginIds = []
            $app.loadApplicationPlugins()

            const applicationPlugins = $app.applicationPlugins()
            let loadedPluginCount = 0

            console.log("Loading application plugins:", applicationPlugins.length)

            for (let i = 0; i < applicationPlugins.length; ++i) {
                const applicationPlugin = applicationPlugins[i]

                if (null === applicationPlugin) {
                    console.warn("Skipping null application plugin at index:", i)

                    continue
                }

                const pluginId = applicationPlugin["id"]
                const icon = applicationPlugin["icon"]
                const name = applicationPlugin["name"]
                const qmlComponent = applicationPlugin["qmlComponent"]
                const isClosable = pluginId !== __private.fixedPluginId

                tabView.append(icon, name, qmlComponent, isClosable)
                openPluginIds.push(pluginId)
                ++loadedPluginCount

                console.log("Loaded application plugin:", pluginId, "name:", name, "icon:", icon)
            }

            console.log("Loaded application plugins:", loadedPluginCount)
        }
    }
}
