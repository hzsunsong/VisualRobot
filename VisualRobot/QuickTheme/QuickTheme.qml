pragma Singleton
import QtQuick

/**
 * @brief QuickTheme 全局主题单例。
 *
 * 具体主题从 QuickTheme.qml 中移出，分别由 LightStyle.qml、DarkStyle.qml 等主题文件提供。
 * 主题语义 token 从 ThemeBase.qml 的基础 token 派生。
 * 控件通过 styleToken() 按“组件覆盖 -> 当前主题 token -> 回退主题 token -> 默认值”的顺序解析样式。
 */
QtObject {
    /**
     * @brief 内置浅色主题，由 LightStyle.qml 提供。
     */
    readonly property QtObject lightStyle: LightStyle {}

    /**
     * @brief 内置深色主题，由 DarkStyle.qml 提供。
     */
    readonly property QtObject darkStyle: DarkStyle {}

    /**
     * @brief 当前生效的主题对象。
     *
     * 自定义主题可以只包含需要覆盖的 token 分组和 componentOverrides，
     * 未提供的样式项会从 fallbackStyle 中读取。
     */
    property QtObject themeStyle: lightStyle

    /**
     * @brief 自定义主题缺失 token 时使用的回退主题。
     */
    property QtObject fallbackStyle: lightStyle

    /**
     * @brief 当前生效的主题名称。
     */
    property string styleName: "light"

    /**
     * @brief 主题名称到主题对象的注册表。
     */
    property var themeRegistry: ({})

    /**
     * @brief 已注册主题名称列表。
     */
    property var themeNames: []

    /**
     * @brief 注册可由 setStyle(name) 按名称选择的主题。
     * @param name 主题名称。
     * @param theme 主题对象。
     * @return 注册成功返回 true，参数无效时返回 false。
     */
    function registerTheme(name, theme) {
        if (null === name || undefined === name || "" === name) {
            return false
        }
        if (null === theme || undefined === theme) {
            return false
        }

        if (undefined === themeRegistry[name]) {
            var names = themeNames
            names.push(name)
            themeNames = names
        }

        var registry = themeRegistry
        registry[name] = theme
        themeRegistry = registry
        return true
    }

    /**
     * @brief 按点分路径读取对象属性。
     * @param root 起始对象。
     * @param path 点分属性路径。
     * @return 路径对应的值，路径不存在时返回 undefined。
     */
    function valueAt(root, path) {
        if (undefined === root || null === root) {
            return undefined
        }
        if (undefined === path || null === path || "" === path) {
            return undefined
        }

        var value = root
        var parts = path.split(".")
        for (var i = 0; i < parts.length; ++i) {
            if (undefined === value || null === value) {
                return undefined
            }
            value = value[parts[i]]
        }

        return value
    }

    /**
     * @brief 读取当前主题中的样式 token，缺失时从回退主题读取。
     * @param path 当前主题对象中的点分路径，例如 palette.controlBackground。
     * @param fallback 当前主题和回退主题都缺失时使用的值。
     * @return 解析后的样式值。
     */
    function themeToken(path, fallback) {
        var value = valueAt(themeStyle, path)
        if (undefined !== value && null !== value) {
            return value
        }

        value = valueAt(fallbackStyle, path)
        if (undefined !== value && null !== value) {
            return value
        }

        return fallback
    }

    /**
     * @brief 按组件覆盖、语义 token、回退 token 的顺序解析控件样式值。
     * @param componentPath 组件级覆盖路径，例如 button.normal.background。
     * @param themePath 当前主题 token 路径，例如 palette.controlBackground。
     * @param fallback 所有层级都缺失时返回的值。
     * @return 解析后的样式值。
     */
    function styleToken(componentPath, themePath, fallback) {
        if (undefined !== componentPath
                && null !== componentPath
                && "" !== componentPath) {
            var componentValue = valueAt(themeStyle,
                                        "componentOverrides." + componentPath)
            if (undefined !== componentValue && null !== componentValue) {
                return componentValue
            }
        }

        return themeToken(themePath, fallback)
    }

    /**
     * @brief 设置当前主题。
     *
     * @param style 主题对象、已注册主题名称或 null。不传参数时恢复内置浅色主题。
     * @param baseStyle 主题缺失 token 时使用的回退主题，可选。
     * @return 主题设置有效时返回 true，否则返回 false。
     */
    function setStyle(style, baseStyle) {
        var targetStyle = style
        var targetName = "custom"
        var baseStyleProvided = (null !== baseStyle && undefined !== baseStyle)

        if (null === style
                || undefined === style
                || "light" === style
                || style === lightStyle) {
            targetStyle = lightStyle
            targetName = "light"
            fallbackStyle = lightStyle
        } else if ("dark" === style || style === darkStyle) {
            targetStyle = darkStyle
            targetName = "dark"
            fallbackStyle = darkStyle
        } else if ("string" === typeof style) {
            if (undefined === themeRegistry[style] || null === themeRegistry[style]) {
                return false
            }

            targetStyle = themeRegistry[style]
            targetName = style

            if (baseStyleProvided) {
                fallbackStyle = baseStyle
            } else if (undefined !== targetStyle.baseStyle
                       && null !== targetStyle.baseStyle) {
                fallbackStyle = targetStyle.baseStyle
            } else {
                fallbackStyle = lightStyle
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
                fallbackStyle = baseStyle
            } else if (undefined !== style.baseStyle && null !== style.baseStyle) {
                fallbackStyle = style.baseStyle
            }

            if (undefined !== style.name && null !== style.name) {
                targetName = style.name
            } else if (undefined !== style.styleName && null !== style.styleName) {
                targetName = style.styleName
            }
        }

        themeStyle = targetStyle
        styleName = targetName
        return true
    }

    /**
     * @brief 注册内置主题名称，便于业务层统一使用 setStyle(name) 切换。
     */
    Component.onCompleted: {
        registerTheme(lightStyle.name, lightStyle)
        registerTheme(darkStyle.name, darkStyle)
    }
}
