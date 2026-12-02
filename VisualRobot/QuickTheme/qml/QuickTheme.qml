/**
 * @file QuickTheme.qml
 * @brief Global theme singleton for the QuickTheme module.
 *
 * Concrete themes are provided by separate style files. Semantic tokens are
 * derived from the base tokens, and controls resolve styles through styleToken()
 * in the order of component override, current theme token, fallback token, and
 * final default value.
 */

pragma Singleton

import QtQuick

QtObject {
    id: root

    /** @brief Built-in light theme provided by a separate style file. */
    readonly property QtObject lightStyle: LightStyle {}

    /** @brief Built-in dark theme provided by a separate style file. */
    readonly property QtObject darkStyle: DarkStyle {}

    /**
     * @brief Current theme object.
     *
     * A custom theme may only define the token groups and componentOverrides
     * that it needs. Missing entries are read from fallbackStyle.
     */
    property QtObject themeStyle: root.lightStyle

    /** @brief Fallback theme used when the current theme lacks a token. */
    property QtObject fallbackStyle: root.lightStyle

    /** @brief Name of the current style. */
    property string styleName: "light"

    /** @brief Private implementation object holding theme logic. */
    readonly property QtObject __private: QtObject {
        id: privateImplementation

        /** @brief Registry that maps style names to theme objects. */
        property var themeRegistry: ({})

        /** @brief Names of all registered themes. */
        property var themeNames: []

        /**
         * @brief Implements theme registration.
         * @param[in] name Theme name.
         * @param[in] theme Theme object.
         * @return True when registration succeeds, false for invalid arguments.
         */
        function registerTheme(name : string, theme : QtObject) : bool {
            if (null === name || undefined === name || "" === name) {
                return false
            }

            if (null === theme || undefined === theme) {
                return false
            }

            if (undefined === themeRegistry[name]) {
                let names = themeNames
                names.push(name)
                themeNames = names
            }

            let registry = themeRegistry
            registry[name] = theme
            themeRegistry = registry

            return true
        }

        /**
         * @brief Implements dot-separated property lookup.
         * @param[in] object Object from which the lookup starts.
         * @param[in] path Dot-separated property path.
         * @return The value at the path, or undefined when the path does not exist.
         */
        function valueAt(object : var, path : string) : var {
            if (undefined === object || null === object) {
                return undefined
            }

            if (undefined === path || null === path || "" === path) {
                return undefined
            }

            let value = object
            const parts = path.split(".")

            for (let i = 0; i < parts.length; ++i) {
                if (undefined === value || null === value) {
                    return undefined
                }

                value = value[parts[i]]
            }

            return value
        }

        /**
         * @brief Implements theme token lookup with fallback handling.
         * @param[in] path Dot-separated token path in the current theme.
         * @param[in] fallback Value used when both themes lack the token.
         * @return The resolved style value.
         */
        function themeToken(path : string, fallback : var) : var {
            let value = privateImplementation.valueAt(root.themeStyle, path)

            if (undefined !== value && null !== value) {
                return value
            }

            value = privateImplementation.valueAt(root.fallbackStyle, path)

            if (undefined !== value && null !== value) {
                return value
            }

            return fallback
        }

        /**
         * @brief Implements control style resolution across theme layers.
         * @param[in] componentPath Component override path, for example button.normal.background.
         * @param[in] themePath Theme token path, for example palette.controlBackground.
         * @param[in] fallback Value returned when every theme layer is missing.
         * @return The resolved style value.
         */
        function styleToken(componentPath : string, themePath : string, fallback : var) : var {
            if (undefined !== componentPath
                    && null !== componentPath
                    && "" !== componentPath) {
                const componentValue = privateImplementation.valueAt(root.themeStyle,
                                                                    "componentOverrides." + componentPath)

                if (undefined !== componentValue && null !== componentValue) {
                    return componentValue
                }
            }

            return privateImplementation.themeToken(themePath, fallback)
        }

        /**
         * @brief Implements theme selection.
         *
         * @param[in] style Theme object, registered theme name, or null. Omitting the argument restores the built-in light theme.
         * @param[in] baseStyle Fallback theme used when the selected theme lacks a token.
         * @return True when the theme is valid, false otherwise.
         */
        function setStyle(style : var, baseStyle : QtObject) : bool {
            let targetStyle = style
            let targetName = "custom"
            const baseStyleProvided = (null !== baseStyle && undefined !== baseStyle)

            if (null === style
                    || undefined === style
                    || "light" === style
                    || style === root.lightStyle) {
                targetStyle = root.lightStyle
                targetName = "light"
                root.fallbackStyle = root.lightStyle
            } else if ("dark" === style || style === root.darkStyle) {
                targetStyle = root.darkStyle
                targetName = "dark"
                root.fallbackStyle = root.darkStyle
            } else if ("string" === typeof style) {
                if (undefined === themeRegistry[style] || null === themeRegistry[style]) {
                    return false
                }

                targetStyle = themeRegistry[style]
                targetName = style

                if (baseStyleProvided) {
                    root.fallbackStyle = baseStyle
                } else if (undefined !== targetStyle.baseStyle
                           && null !== targetStyle.baseStyle) {
                    root.fallbackStyle = targetStyle.baseStyle
                } else {
                    root.fallbackStyle = root.lightStyle
                }
            } else {
                if (undefined === style.palette
                        && undefined === style.font
                        && undefined === style.metric
                        && undefined === style.effect
                        && undefined === style.componentOverrides) {
                    return false
                }

                if (baseStyleProvided) {
                    root.fallbackStyle = baseStyle
                } else if (undefined !== style.baseStyle && null !== style.baseStyle) {
                    root.fallbackStyle = style.baseStyle
                }

                if (undefined !== style.name && null !== style.name) {
                    targetName = style.name
                } else if (undefined !== style.styleName && null !== style.styleName) {
                    targetName = style.styleName
                }
            }

            root.themeStyle = targetStyle
            root.styleName = targetName

            return true
        }
    }

    /**
     * @brief Registers a theme that can be selected by name through setStyle().
     * @param[in] name Theme name.
     * @param[in] theme Theme object.
     * @return True when registration succeeds, false for invalid arguments.
     */
    function registerTheme(name : string, theme : QtObject) : bool {
        return __private.registerTheme(name, theme)
    }

    /**
     * @brief Reads a property by dot-separated path.
     * @param[in] object Object from which the lookup starts.
     * @param[in] path Dot-separated property path.
     * @return The value at the path, or undefined when the path does not exist.
     */
    function valueAt(object : var, path : string) : var {
        return __private.valueAt(object, path)
    }

    /**
     * @brief Reads a token from the current theme, falling back when it is missing.
     * @param[in] path Dot-separated token path in the current theme.
     * @param[in] fallback Value used when both themes lack the token.
     * @return The resolved style value.
     */
    function themeToken(path : string, fallback : var) : var {
        return __private.themeToken(path, fallback)
    }

    /**
     * @brief Resolves a control style through component override, semantic token, and fallback token.
     * @param[in] componentPath Component override path, for example button.normal.background.
     * @param[in] themePath Theme token path, for example palette.controlBackground.
     * @param[in] fallback Value returned when every theme layer is missing.
     * @return The resolved style value.
     */
    function styleToken(componentPath : string, themePath : string, fallback : var) : var {
        return __private.styleToken(componentPath, themePath, fallback)
    }

    /**
     * @brief Sets the current theme.
     *
     * @param[in] style Theme object, registered theme name, or null. Omitting the argument restores the built-in light theme.
     * @param[in] baseStyle Fallback theme used when the selected theme lacks a token.
     * @return True when the theme is valid, false otherwise.
     */
    function setStyle(style : var, baseStyle : QtObject) : bool {
        return __private.setStyle(style, baseStyle)
    }

    /** @brief Registers built-in themes so callers can switch styles by name. */
    Component.onCompleted: {
        __private.registerTheme(root.lightStyle.name, root.lightStyle)
        __private.registerTheme(root.darkStyle.name, root.darkStyle)
    }
}
