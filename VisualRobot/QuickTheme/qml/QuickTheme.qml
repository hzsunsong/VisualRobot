/**
 * @file QuickTheme.qml
 * @brief Business-facing singleton that exposes the C++ ThemeSet token API.
 *
 * The singleton deliberately keeps only one token entry point named token().
 * All three token layers are resolved in C++ and exposed as one lookup table,
 * so controls never need to know which layer supplied a value.
 */

pragma Singleton

import QtQuick
import QuickTheme 1.0

QtObject {
    id: root

    /** @brief Name of the active theme. */
    readonly property string themeName: ThemeSet.currentThemeName

    /** @brief Names of all registered themes. */
    readonly property var availableThemes: ThemeSet.availableThemes

    /** @brief Private implementation object holding the facade logic. */
    readonly property QtObject __private: QtObject {
        id: privateImplementationObject

        /** @brief Follows the C++ token-table revision so QML bindings refresh on theme changes. */
        readonly property int tokenRevision: ThemeSet.revision

        /**
         * @brief Implements token lookup.
         * @param[in] path Dot-separated token path.
         * @param[in] fallback Value used when the path cannot be resolved.
         * @return The resolved token value.
         */
        function token(path : string, fallback : var) : var {
            const revision = privateImplementationObject.tokenRevision
            const hasFallback = fallback !== undefined && fallback !== null

            return revision >= 0
                    ? ThemeSet.token(path, hasFallback ? fallback : null)
                    : fallback
        }

        /**
         * @brief Implements theme switching.
         * @param[in] name Name of a registered theme.
         * @return True when the theme was switched.
         */
        function setTheme(name : string) : bool {
            return ThemeSet.setTheme(name)
        }

        /**
         * @brief Implements runtime theme loading.
         * @param[in] source Resource or file-system path of a .theme file.
         * @param[in] overwrite Whether an existing theme name may be replaced.
         * @return True when the theme was loaded and activated.
         */
        function loadThemeFile(source : string, overwrite : bool) : bool {
            return ThemeSet.loadThemeFile(source, overwrite)
        }

        /** @brief Implements switching between the built-in Dark and Light themes. */
        function toggleDarkLight() : void {
            ThemeSet.toggleDarkLight()
        }
    }

    /**
     * @brief Resolves a theme token.
     * @param[in] path Dot-separated token path.
     * @param[in] fallback Value used when the path cannot be resolved.
     * @return The resolved token value.
     */
    function token(path : string, fallback : var) : var {
        return __private.token(path, fallback)
    }

    /**
     * @brief Switches to a registered theme.
     * @param[in] name Name of a registered theme.
     * @return True when the theme was switched.
     */
    function setTheme(name : string) : bool {
        return __private.setTheme(name)
    }

    /**
     * @brief Loads a .theme file and activates the theme it defines.
     * @param[in] source Resource or file-system path of a .theme file.
     * @param[in] overwrite Whether an existing theme name may be replaced.
     * @return True when the theme was loaded and activated.
     */
    function loadThemeFile(source : string, overwrite : bool) : bool {
        return __private.loadThemeFile(source, overwrite)
    }

    /** @brief Switches between the built-in Dark and Light themes. */
    function toggleDarkLight() : void {
        __private.toggleDarkLight()
    }
}
