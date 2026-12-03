/**
 * @file QuickTheme.qml
 * @brief Global theme singleton for the QuickTheme module.
 *
 * Concrete themes are provided by separate style files. Semantic tokens are
 * derived from the base tokens, and controls resolve styles through styleToken()
 * in the order of component override, current theme token, and fallback theme
 * token. Built-in themes carry the complete semantic token set, so call sites
 * must not pass hard-coded literal values as the final fallback.
 *
 * Custom themes should declare a base style, either through the baseStyle
 * argument of registerTheme()/setStyle() or through a baseStyle property on
 * the theme object. Themes without a base style fall back to the built-in
 * light theme and trigger a one-time diagnostic, because uncovered tokens
 * would otherwise silently mix light values into dark-derived themes.
 *
 * Custom themes should declare their token groups (palette, font, metric,
 * effect) as plain JavaScript object literals instead of QtObject subtrees.
 * Plain objects are enumerable, so setStyle() can validate every token key
 * against the fallback theme and report misspelled keys that would otherwise
 * be silently ignored. QtObject-based groups remain supported but are skipped
 * by the validation because QObject properties are not enumerable in QML.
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
     * that it needs. Missing entries are read from fallbackStyle. Both QML
     * objects and plain JavaScript objects are accepted as theme objects.
     */
    property var themeStyle: root.lightStyle

    /** @brief Fallback theme used when the current theme lacks a token. */
    property var fallbackStyle: root.lightStyle

    /** @brief Name of the current style. */
    property string styleName: "light"

    /** @brief Private implementation object holding theme logic. */
    readonly property QtObject __private: QtObject {
        id: privateImplementation

        /** @brief Registry that maps style names to entries holding a theme and its optional base style. */
        property var themeRegistry: ({})

        /** @brief Names of all registered themes. */
        property var themeNames: []

        /** @brief Token keys already reported, so unresolved-token warnings print once. */
        property var warnedTokens: ({})

        /**
         * @brief Implements theme registration.
         * @param[in] name Theme name.
         * @param[in] theme Theme object; both QML objects and plain JavaScript objects are accepted.
         * @param[in] baseStyle Fallback theme used when the registered theme lacks a token; omit it when the theme declares its own baseStyle property.
         * @return True when registration succeeds, false for invalid arguments.
         */
        function registerTheme(name : string, theme : var, baseStyle : var) : bool {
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

            let entry = { "theme": theme }

            if (null !== baseStyle && undefined !== baseStyle) {
                entry.baseStyle = baseStyle
            }

            let registry = themeRegistry
            registry[name] = entry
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
         * @brief Prints a diagnostic only once per key.
         * @param[in] key Unique diagnostic key, typically a token path or style name.
         * @param[in] message Diagnostic message printed to the console.
         */
        function warnOnce(key : string, message : string) : void {
            if (undefined !== warnedTokens[key]) {
                return
            }

            let warned = warnedTokens
            warned[key] = true
            warnedTokens = warned

            console.warn(message)
        }

        /**
         * @brief Tells whether a value is enumerable theme data.
         *
         * QObject-based token groups expose no enumerable keys in QML, so only
         * plain JavaScript objects with at least one own key qualify.
         *
         * @param[in] value Value to inspect.
         * @return True when the value is a plain enumerable object.
         */
        function isPlainObject(value : var) : bool {
            return (null !== value && undefined !== value
                    && "object" === typeof value
                    && Object.keys(value).length > 0)
        }

        /**
         * @brief Implements recursive token validation against the fallback theme.
         *
         * Every key defined by the custom theme must exist at the same path in
         * the fallback theme. Keys that do not exist there are reported once
         * because they indicate misspelled token names that would be silently
         * ignored. When the fallback theme lacks the whole group, validation is
         * skipped because the custom theme introduces a brand-new token group
         * rather than misspelling an existing one.
         *
         * @param[in] customValue Custom theme value to validate.
         * @param[in] fallbackValue Corresponding value in the fallback theme.
         * @param[in] path Dot-separated path of customValue inside its theme.
         * @param[in] name Theme name used in diagnostics.
         */
        function validateGroup(customValue : var, fallbackValue : var, path : string, name : string) : void {
            if (!privateImplementation.isPlainObject(customValue)) {
                return
            }

            if (undefined === fallbackValue) {
                return
            }

            const keys = Object.keys(customValue)

            for (let i = 0; i < keys.length; ++i) {
                const key = keys[i]
                const childPath = path + "." + key
                const childCustom = customValue[key]
                const childFallback = privateImplementation.valueAt(fallbackValue, key)

                if (undefined === childFallback) {
                    privateImplementation.warnOnce("schema:" + name + ":" + childPath,
                                                   "QuickTheme: style '" + name + "' defines unknown token '"
                                                   + childPath + "' that does not exist in the fallback theme "
                                                   + "and will be ignored. Check for a misspelled token name.")

                    continue
                }

                privateImplementation.validateGroup(childCustom, childFallback, childPath, name)
            }
        }

        /**
         * @brief Implements theme validation against the fallback theme.
         *
         * Only the palette, font, metric, effect, and color family groups are
         * validated. componentOverrides is excluded because components
         * legitimately introduce their own override keys that have no schema in
         * the fallback theme. Groups declared as QtObject subtrees expose no
         * enumerable keys and are skipped silently.
         *
         * @param[in] theme Custom theme object to validate.
         * @param[in] fallbackTheme Fallback theme providing the valid token schema.
         * @param[in] name Theme name used in diagnostics.
         */
        function validateTheme(theme : var, fallbackTheme : var, name : string) : void {
            const groups = ["palette", "font", "metric", "effect", "hue", "status", "selection"]

            for (let i = 0; i < groups.length; ++i) {
                const groupName = groups[i]
                privateImplementation.validateGroup(privateImplementation.valueAt(theme, groupName),
                                                    privateImplementation.valueAt(fallbackTheme, groupName),
                                                    groupName, name)
            }
        }

        /**
         * @brief Implements fallback theme selection for custom themes.
         *
         * Resolution order: explicit baseStyle argument, base style recorded at
         * registration time, baseStyle declared by the theme itself, and finally
         * the built-in light theme. The last step prints a diagnostic once per
         * style because a missing base style makes uncovered tokens silently
         * fall back to light values, which mixes light colors into dark-derived
         * themes.
         *
         * @param[in] baseStyle Explicit fallback theme argument, may be undefined.
         * @param[in] entry Registry entry of the theme, or null for unregistered themes.
         * @param[in] theme The selected theme object.
         * @param[in] name Theme name used in diagnostics.
         * @return The resolved fallback theme.
         */
        function resolveBaseStyle(baseStyle : var, entry : var, theme : var, name : string) : var {
            if (null !== baseStyle && undefined !== baseStyle) {
                return baseStyle
            }

            if (null !== entry && undefined !== entry
                    && undefined !== entry.baseStyle && null !== entry.baseStyle) {
                return entry.baseStyle
            }

            if (null !== theme && undefined !== theme
                    && undefined !== theme.baseStyle && null !== theme.baseStyle) {
                return theme.baseStyle
            }

            privateImplementation.warnOnce("baseStyle:" + name,
                                           "QuickTheme: style '" + name
                                           + "' does not declare a base style, so uncovered tokens fall back "
                                           + "to the built-in light theme. Declare 'baseStyle' on the theme or "
                                           + "pass it to registerTheme()/setStyle() to avoid mixing light "
                                           + "colors into dark-derived themes.")

            return root.lightStyle
        }

        /**
         * @brief Implements theme token lookup with fallback handling.
         *
         * When both themes lack the token and no fallback value was supplied,
         * a diagnostic is printed once per token path because a missing token
         * usually indicates a misspelled path.
         *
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

            if (undefined === fallback || null === fallback) {
                privateImplementation.warnOnce("theme:" + path,
                                               "QuickTheme: unresolved theme token '" + path
                                               + "' in style '" + root.styleName
                                               + "'. The token is missing in both the current theme "
                                               + "and the fallback theme, which usually indicates "
                                               + "a misspelled token path.")
            }

            return fallback
        }

        /**
         * @brief Implements control style resolution across theme layers.
         * @param[in] componentPath Component override path, for example button.normal.background.
         * @param[in] themePath Theme token path, for example palette.controlBackground.
         * @param[in] fallback Value returned when every theme layer is missing; omit it so resolution relies on the built-in themes.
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
        function setStyle(style : var, baseStyle : var) : bool {
            let targetStyle = style
            let targetName = "custom"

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
                const entry = themeRegistry[style]

                if (undefined === entry || null === entry
                        || undefined === entry.theme || null === entry.theme) {
                    return false
                }

                targetStyle = entry.theme
                targetName = style
                root.fallbackStyle = privateImplementation.resolveBaseStyle(baseStyle, entry, targetStyle, style)
                privateImplementation.validateTheme(targetStyle, root.fallbackStyle, targetName)
            } else {
                if (undefined === style.palette
                        && undefined === style.font
                        && undefined === style.metric
                        && undefined === style.effect
                        && undefined === style.componentOverrides) {
                    return false
                }

                if (undefined !== style.name && null !== style.name) {
                    targetName = style.name
                } else if (undefined !== style.styleName && null !== style.styleName) {
                    targetName = style.styleName
                }

                root.fallbackStyle = privateImplementation.resolveBaseStyle(baseStyle, null, style, targetName)
                privateImplementation.validateTheme(targetStyle, root.fallbackStyle, targetName)
            }

            root.themeStyle = targetStyle
            root.styleName = targetName

            return true
        }
    }

    /**
     * @brief Registers a theme that can be selected by name through setStyle().
     * @param[in] name Theme name.
     * @param[in] theme Theme object; both QML objects and plain JavaScript objects are accepted.
     * @param[in] baseStyle Fallback theme used when the registered theme lacks a token; omit it when the theme declares its own baseStyle property.
     * @return True when registration succeeds, false for invalid arguments.
     */
    function registerTheme(name : string, theme : var, baseStyle : var) : bool {
        return __private.registerTheme(name, theme, baseStyle)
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
     *
     * Built-in themes carry the complete semantic token set, so callers should
     * rely on the fallback theme instead of passing hard-coded literal values.
     * When the token cannot be resolved and no fallback is supplied, a
     * diagnostic is printed once per token path.
     *
     * @param[in] path Dot-separated token path in the current theme.
     * @param[in] fallback Value used when both themes lack the token.
     * @return The resolved style value.
     */
    function themeToken(path : string, fallback : var) : var {
        return __private.themeToken(path, fallback)
    }

    /**
     * @brief Resolves a control style through component override, current theme token, and fallback theme token.
     *
     * Built-in themes carry the complete semantic token set, so call sites must
     * omit the fallback parameter instead of hard-coding literal values; a
     * duplicated literal would silently drift away from the theme definitions.
     *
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
     * Custom themes resolve their fallback theme in the order of explicit
     * baseStyle argument, base style recorded at registration time, and
     * baseStyle declared on the theme object. When none of them exists, the
     * built-in light theme is used and a one-time diagnostic is printed.
     *
     * Custom themes are also validated against the fallback theme: token keys
     * declared as plain JavaScript objects that do not exist in the fallback
     * theme are reported once per key because they indicate misspelled names.
     *
     * @param[in] style Theme object, registered theme name, or null. Omitting the argument restores the built-in light theme.
     * @param[in] baseStyle Fallback theme used when the selected theme lacks a token.
     * @return True when the theme is valid, false otherwise.
     */
    function setStyle(style : var, baseStyle : var) : bool {
        return __private.setStyle(style, baseStyle)
    }

    /** @brief Registers built-in themes so callers can switch styles by name. */
    Component.onCompleted: {
        __private.registerTheme(root.lightStyle.name, root.lightStyle)
        __private.registerTheme(root.darkStyle.name, root.darkStyle)
    }
}
