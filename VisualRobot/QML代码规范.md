# QML 代码规范

## 1. 适用范围

本规范用于约束 QML 代码的编写与评审，基于现有 QML 代码的共性结构抽象而成，适用于所有 QML 模块和业务组件。

当本规范与项目级协作规则冲突时，以项目级协作规则为准。历史代码中的写法不作为新增代码的依据；修改遗留代码时，应逐步向本规范收敛。

## 2. QML 代码工程组织

含有 QML 代码的工程按职责分为三类：可复用 QML 模块工程、宿主程序工程、页面插件工程。编写代码前先根据工程职责选择组织方式，再套用后续章节的代码规则。

### 2.1 工程类型选择

| 工程类型 | 主要职责 | 典型产物 | 判断依据 |
| --- | --- | --- | --- |
| 可复用 QML 模块工程 | 对外提供可 import 的 QML 类型、单例和资源 | QML 插件动态库 | 其他工程通过 `import <Module> 1.0` 使用其类型 |
| 宿主程序工程 | 承载 QML 引擎、窗口、上下文对象与插件装配 | 可执行程序 | 工程提供主入口，QML 负责界面装配 |
| 页面插件工程 | 向宿主提供一个完整页面组件及元数据 | 含内嵌资源的动态库 | 宿主按统一接口加载页面，调用方不 import 其类型 |

同一工程只承担一种主要职责。页面插件需要复用通用控件时，应依赖可复用 QML 模块工程，不把两类职责混在同一工程中。

### 2.2 可复用 QML 模块工程

典型目录结构：

```text
<Module>/
├── CMakeLists.txt
├── qmldir
├── res.qrc
├── qml/
│   ├── <Module>Def.qml        # 模块级全局定义单例
│   ├── <ComponentName>.qml    # 可复用组件，一个文件一个公开类型
│   └── ...
├── include/
└── src/
```

规则：

- 可复用控件放在 `qml/` 目录，文件名即对外组件类型名。
- 一个 QML 文件只定义一个公开组件；仅供内部使用的视觉元素不单独导出。
- 非视觉全局配置使用 `QtObject` 单例，文件命名为 `<Module>Def.qml`。
- 非视觉全局定义单例可对外提供统一换算函数（例如 `dp()` / `sp()`），供视觉组件换算设计尺寸与字号。
- 视觉组件根对象通常使用 `Item`。
- 静态资源通过模块自身的 `res.qrc` 管理，资源前缀使用 `/<Module>`，避免跨模块资源重名。
- `qmldir`、`CMakeLists.txt` 与实际 QML 文件必须保持同步；删除组件时同步删除声明，不保留指向不存在文件的条目。
- 模块 URI 与 CMake `project()` 名称保持一致。
- QML 文件通过 `qt_add_qml_module(... QML_FILES ...)` 注册；模块依赖通过 `DEPENDENCIES TARGET ...` 声明。
- 单例文件需要通过 `set_source_files_properties(... PROPERTIES QT_QML_SINGLETON_TYPE TRUE)` 注册，并在 `qmldir` 中声明 `singleton`。
- 生成 QML 插件所依赖的库时，应确保该库可被宿主程序加载。

### 2.3 宿主程序工程

典型目录结构：

```text
<Host>/
├── CMakeLists.txt
├── qml/
│   └── <Entry>.qml            # 主界面入口
├── src/
│   ├── main.cpp
│   └── <ContextApi>.{h,cpp}   # 暴露给 QML 的上下文对象
└── importedcontent/
```

规则：

- 可执行目标通过 `qt_add_executable(...)` 创建，并通过 `qt_add_qml_module(... QML_FILES ... SOURCES ...)` 绑定主 QML 入口和 C++ 上下文对象。
- 项目内部模块通过 `DEPENDENCIES TARGET ...` 声明，不通过硬编码 import 路径解决依赖。
- 主 QML 入口只负责窗口装配、全局子控件组合和插件数据消费，不承载可复用控件的实现。
- 可复用控件应放在可复用 QML 模块工程中，由宿主工程 import 后使用。
- 暴露给 QML 的 C++ 对象通过统一上下文入口提供，QML 仅依赖该入口暴露的接口，不依赖具体 C++ 实现细节。
- 外部导入的设计内容放在独立目录，不与业务 QML 混放。
- 宿主工程不要求提供 `qmldir`；其资源随可执行文件通过 QML 模块机制或显式资源文件嵌入。

### 2.4 页面插件工程

典型目录结构：

```text
<Plugin>/
├── CMakeLists.txt
├── qml/
│   └── <Entry>.qml            # 页面根节点
├── image/
├── include/
├── src/
└── res.qrc
```

规则：

- 动态库目标通过 `add_library(... SHARED ...)` 创建，并将 `res.qrc` 加入目标源文件。
- 构建脚本开启自动资源处理，确保入口 QML 与图片资源随动态库一起嵌入。
- 页面插件不对外暴露 QML import 类型，因此通常不提供 `qmldir`，也不使用 `qt_add_qml_module(...)`。
- `res.qrc` 必须为入口 QML 和图片使用工程专属资源前缀，例如 `/<PluginName>`；不得把入口 QML 放在 `/` 根前缀下，避免多个插件同时加载时发生资源路径冲突。
- C++ 插件通过统一接口向宿主返回入口 QML 的资源路径，并提供名称、图标等元数据。
- 入口 QML 是页面根节点，负责页面内部布局、国际化文本和交互逻辑；页面中的可复用视觉单元仍应拆分为独立文件并一并嵌入资源。
- 插件标识、注册键和内部协议字段不参与翻译。

### 2.5 文件头部与 import 顺序

按以下顺序书写文件头部与 import：

1. 文件级 Doxygen 注释
2. `pragma Singleton`（仅单例文件，必须是第一条有效语句，且位于所有 import 之前）
3. Qt / QtQuick 基础模块
4. QtQuick 扩展模块
5. 项目 QML 模块

文件级注释位于 `pragma Singleton` 之前不影响其作为第一条有效语句。

示例：

```qml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import <Module> 1.0
```

## 3. 文件结构顺序

QML 文件按以下固定顺序组织：

1. 文件级 Doxygen 注释
2. `pragma Singleton`（如适用，第一条有效语句）
3. import 列表
4. 根对象与 `id: root`
5. 枚举定义
6. 自定义属性声明：`required property`、`readonly property`、`property`、`property alias`
7. 信号声明 `signal`
8. 对外函数包装器 `function`（如适用，仅调用 `__private` 中的同名函数）
9. 对象属性赋值：布局与几何、内容数据、外观、文本行为、交互配置
10. 信号处理器
11. 子对象
12. 私有对象 `QtObject { id: __private }`，作为最后一个子对象

> 非视觉全局定义单例可省略 `__private`；其公开换算函数直接属于单例对外 API。

示例骨架：

```qml
/**
 * @file ExampleControl.qml
 * @brief Reusable control with a clear public API and private implementation.
 */

import QtQuick
import QtQuick.Layouts

Item {
    id: root

    enum Mode {
        Normal,
        Compact
    }

    /** @brief Mandatory icon source provided by the caller. */
    required property string icon

    /** @brief Whether the control is currently selected. */
    property bool isCurrent: false

    /** @brief Emitted when the control is activated. */
    signal activated()

    /** @brief Updates the internal layout according to the current mode. */
    function updateLayout() {
        __private.updateLayout()
    }

    implicitWidth: __private.preferredWidth
    implicitHeight: __private.preferredHeight

    onIsCurrentChanged: {
        __private.updateLayout()
    }

    Component.onCompleted: {
        __private.updateLayout()
    }

    RowLayout {
        anchors.fill: parent

        Image {
            source: root.icon
            fillMode: Image.PreserveAspectFit
        }
    }

    QtObject {
        id: __private

        /** @brief Preferred width before global scaling is applied. */
        readonly property int preferredWidth: 64

        /** @brief Preferred height before global scaling is applied. */
        readonly property int preferredHeight: 48

        /** @brief Applies layout changes in one place. */
        function updateLayout() {
        }
    }
}
```

## 4. 命名规则

### 4.1 文件与类型

- 组件文件名使用 PascalCase，例如 `ExampleControl.qml`。
- 文件名必须与组件对外类型名一致。
- 模块入口文件使用 PascalCase，并与模块对外暴露的类型名一致。
- 单例定义文件使用 `<Module>Def.qml`。

### 4.2 id

- 根对象 `id` 固定为 `root`。
- 私有对象 `id` 固定为 `__private`，且放置在文件末尾；非视觉全局定义单例可省略私有对象。
- 其他对象 id 使用 camelCase，体现职责而非类型，例如 `listView`、`stackLayout`、`pageModel`、`statusText`。
- 避免使用无语义的 `item1`、`rect2` 等 id。
- 组件内部引用自身属性时使用 `root.xxx`，不省略 root 前缀。

### 4.3 属性、信号与函数

- 属性、信号、函数均使用 camelCase。
- 布尔属性使用 `is`、`has`、`can` 等前缀，例如 `isCurrent`。
- 枚举类型与枚举值使用 PascalCase，并通过类型名限定访问，例如 `ExampleControl.Alignment.Left`。
- 函数声明显式标注参数与返回值类型：

```qml
function get(index : int) : Component {
    const object = pageModel.get(index)

    if (null === object) return null

    return object.page
}
```

- 信号参数声明类型，并在 Doxygen 注释中使用 `@param[in]` 说明。

## 5. 注释规范

- 注释必须使用英文，并严格遵守 Doxygen 语法。
- QML 文件使用 `/** ... */`，不使用 `//` 或普通 `/* ... */` 作为说明性注释。
- 文件头必须包含 `@file` 与 `@brief`。
- 类型、自定义属性声明（`property`、`required property`、`readonly property`、`property alias`）、信号、函数、枚举应包含 `/** @brief ... */`。内置属性的普通绑定不强制逐条添加注释，逻辑复杂或尺寸特殊时再按 Doxygen 语法说明原因。
- 函数与信号参数使用 `@param[in]`，返回值使用 `@return`。
- 特殊约束使用 `@note`。
- 注释描述代码意图与约束，不逐字翻译标识符名称。

示例：

```qml
/**
 * @brief Resolves the active page component.
 * @param[in] index Zero-based page index.
 * @return The page component, or null when the index has no page.
 */
function get(index : int) : Component {
    ...
}
```

## 6. 对外 API 与封装

### 6.1 属性分层

- 调用方必须提供的输入使用 `required property`。
- 派生值或不允许外部修改的值使用 `readonly property`。
- 可由调用方配置的状态使用 `property`。
- 私有状态、私有主题值、私有布局参数统一放在 `__private` 中。
- 调用方不得依赖组件内部子对象 id；应通过属性、信号、函数与组件交互。

### 6.2 复用组件拆分

- 被多个容器复用的视觉单元应拆分为独立 QML 文件。
- 容器组件只负责组合、布局和数据分发，不复制可复用控件的实现细节。
- 容器向可复用控件显式传递数据，例如 `icon: model.icon`、`text: model.text`。

### 6.3 集合操作封装

当一个组件由多个需要同步更新的 model 组成时：

- 不向调用方暴露内部 model。
- 提供统一的 `append()`、`clear()`、`get()`、`insert()`、`move()`、`remove()` 等操作。
- 每个操作必须在同一个函数内更新所有相关 model，避免状态不一致。
- 对无效输入返回安全值，不使用异常。

### 6.4 函数封装

- 所有函数实现统一放在 `__private` 中。
- 外部不需要访问的函数只在 `__private` 中声明。
- 外部需要访问的函数在根对象公开区域声明同名包装函数，函数体只调用 `__private` 中的同名函数，不在包装函数中编写业务逻辑。
- 组件内部调用统一使用 `__private.functionName()`，不通过公开包装函数调用内部实现。
- 非视觉全局定义单例（`<Module>Def.qml`）的公开换算函数可直接在根对象实现；这类函数属于单例公开 API，不强制包装到 `__private`。

示例：

```qml
Item {
    id: root

    /** @brief Public wrapper for the operation exposed to callers. */
    function f1() : void {
        __private.f1()
    }

    Button {
        onClicked: {
            __private.f2()
        }
    }

    QtObject {
        id: __private

        /** @brief Implements the operation exposed through f1(). */
        function f1() : void {
        }

        /** @brief Implements an internal operation. */
        function f2() : void {
        }

        /** @brief Implements an internal operation. */
        function f3() : void {
        }
    }
}
```

## 7. 布局与尺寸

### 7.1 尺寸职责边界

- 可复用控件内部不得显式设置根对象的 `x`、`y`、`width`、`height`，也不得自行把根对象锚定到父容器。
- 可复用控件通过 `implicitWidth`、`implicitHeight`、`Layout.preferredWidth`、`Layout.preferredHeight` 表达期望尺寸，通过布局属性表达伸缩行为。
- 控件在业务层或容器中的具体位置和尺寸由使用方决定：位于布局容器中时使用 `Layout` 附加属性，不位于布局容器中时使用 `anchors` 或像素级 `x`、`y`、`width`、`height`。
- 控件整体在父容器中的像素级定位属于业务层决策，不应固化在可复用控件内部；控件内部的相对布局仍可在控件自身中表达。
- 控件内部子元素可使用 `anchors`、`Layout` 或相对比例组织；确需固定视觉尺寸时，优先使用 `Layout.preferredWidth`、`Layout.preferredHeight` 或声明 `implicitWidth`、`implicitHeight`。若必须直接设置子元素的 `width`、`height`，应使用 Doxygen 注释说明原因。

### 7.2 布局规则

- 业务层根组件需要填充父容器时使用 `anchors.fill: parent`。
- 线性排列优先使用 `RowLayout`、`ColumnLayout`、`StackLayout`。
- 使用 `Layout.fillWidth`、`Layout.fillHeight` 与 `Layout.preferredWidth`、`Layout.preferredHeight` 表达尺寸策略。
- 按比例分配空间时可使用 `Layout.preferredHeight: 1` 等权重写法，并在邻近位置添加 Doxygen 注释说明比例含义。
- `ListView` 作为裁剪容器时设置 `clip: true`；不允许用户滚动时设置 `interactive: false`。
- delegate 通过 `implicitWidth`、`implicitHeight` 声明固有尺寸，避免依赖外部隐式尺寸。
- 工程存在全局缩放配置时，按 7.3 的统一缩放规则换算，不得在控件内部分别使用横向、纵向或深度方向的独立缩放因子。
- 禁止在可复用控件中硬编码与主题 token 对应的颜色、字体、圆角、边框等视觉值。

### 7.3 全局缩放

工程采用统一缩放模型，目标是窗口尺寸变化时控件尺寸与字体同步变化，保持视觉比例一致。

- 宿主程序根据当前窗口尺寸与参考尺寸计算唯一的 `uiScale`，并写入全局定义单例。
- 全局定义单例提供 `uiScale`、`fontScale` 以及 `dp()` / `sp()` 换算函数；`fontScale` 默认跟随 `uiScale`，允许在需要无障碍字体等场景下单独覆盖。
- 可复用控件中的所有设计尺寸必须通过 `dp()` 换算，包括宽度、高度、间距、图标尺寸、圆角、边框和指示器尺寸。
- 可复用控件中的字号必须通过 `sp()` 换算，且继续使用 `font.pointSize`，由 Qt 处理系统 DPI 与高 DPI 缩放。
- 禁止在 QML 中再次乘以 `Screen.logicalDPI`、`Screen.devicePixelRatio` 或 `Screen.pixelDensity`，避免与 Qt 的 DPI 处理重复。
- 可复用控件不得维护局部的横向/纵向缩放因子，也不得通过非等比拉伸控件填满窗口；窗口宽高比变化产生的额外空间由布局和锚点吸收。
- 深度或三维尺寸同样通过 `dp()` 换算，不再单独定义深度缩放因子。
- 需要为不同端使用不同参考尺寸时，差异应集中在宿主程序的 `uiScale` 计算处，不应扩散到可复用控件。

## 8. 主题与样式

### 8.1 主题解析

统一调用项目主题模块暴露的样式解析接口，按“组件覆盖 → 当前主题 token → 回退主题 token → 兜底值”的顺序取值。示例中的 `Theme` 为占位符，实际代码中替换为主题模块对外暴露的单例名称。

```qml
readonly property color textColor: Theme.styleToken("control.text",
                                                    "palette.foreground",
                                                    "#242424")
```

参数约定：

- `componentPath`：组件级覆盖路径，使用小写点分路径，例如 `control.text`、`button.background`。
- `themePath`：主题语义 token 路径，例如 `palette.accent`、`font.size.caption`、`metric.controlHeight`。
- `fallback`：所有主题层级都缺失时的最终兜底值。

解析顺序由主题模块统一保证。组件代码不得自行重复实现该解析流程。

### 8.2 样式属性位置

- 颜色、字体、尺寸等主题相关值放在 `__private` 中，声明为 `readonly property`。
- 视觉绑定引用 `__private` 中的语义属性，不直接调用多层级主题表达式。
- 状态相关样式使用三元表达式，并在 `__private` 中集中定义，例如选中/未选中颜色。
- 主题 token 路径命名与组件名保持一致，便于后续统一覆盖。

## 9. 模型、视图与页面管理

- 列表数据优先使用 `ListModel`，复杂页面对象使用 `Component`。
- `ListView` 负责导航项或列表项展示，`StackLayout` 负责页面切换，`currentIndex` 由同一个数据源驱动。
- 页面组件通过 `Loader { sourceComponent: model.page }` 延迟加载。
- delegate 中只保留数据映射和布局，复杂行为委托给独立组件。
- 页面集合与导航项集合必须一一对应；同步逻辑集中在容器组件的公开函数中。
- 调用方通过容器组件的函数添加页面，不直接访问内部 model。

## 10. 函数与事件处理

- 所有函数实现统一放在 `__private` 中；外部需要访问时，在公开区域声明同名包装函数并只调用 `__private` 的同名实现。
- 非视觉全局定义单例的公开换算函数不受此限制，可直接在根对象实现。
- 信号处理器保持简短，只负责调用明确的业务函数或更新状态。
- 实现指针输入时优先使用非可视输入处理程序，例如 `TapHandler`、`HoverHandler`、`DragHandler`、`PinchHandler`、`PointHandler`、`WheelHandler`，按输入意图拆分处理器；键盘输入使用 `Keys` 附加属性或 `KeyNavigation`。与 `MouseArea` 等可视事件处理项相比，输入处理程序更利于视觉与行为分离，也更适合多指针设备；确需使用 `MouseArea` 时应在 Doxygen 注释中说明原因。
- `Component.onCompleted` 用于初始化；属性变化处理器用于响应配置变化。
- 状态切换逻辑统一收敛到 `__private.updateLayout()` 等命名明确的函数。
- 使用 `switch` 处理枚举分支时，每个 `case` 使用代码块包裹，并提供 `default`。
- 不可达分支使用 `console.assert(false)` 显式暴露，不使用异常。
- 输入校验优先使用早返回，例如 `if (null === object) return null`。
- 严格比较时建议把常量放在左侧，例如 `null === value`、`"" === name`，保持同一文件内的比较风格一致。

## 11. 国际化

- 所有面向用户显示的文本使用 `qsTr("...")`。
- `qsTr()` 中只能填写英文源字符串，不得直接写入中文或其他非英文文本；非英文显示文本必须通过翻译文件提供。
- 模块名、注册键、内部协议字段等不得翻译。
- 动态文本通过属性传入时，翻译应在数据产生侧完成。

## 12. 代码格式

- 使用 4 个空格缩进，不使用 Tab。
- 语句末尾不写分号。
- 左花括号与类型或函数声明在同一行。
- QML 对象内部按 `id` → 自定义属性声明 → 信号声明 → JavaScript 函数 → 对象属性赋值 → 信号处理器 → 子对象排列，并用空行分隔不同区块。
- 自定义属性声明指 `property`、`required property`、`readonly property`、`property alias`；对象属性赋值指内置属性绑定，例如 `implicitWidth`、`anchors`、`color`、`source`。
- 对象属性赋值按语义分组：布局与几何 → 内容数据（`text`、`source`、`model` 等）→ 外观（`color`、`opacity`、`visible` 等）→ 文本行为（`horizontalAlignment`、`verticalAlignment`、`elide`、`wrapMode` 等）→ 交互配置。
- 布局与几何属性内部按“定位优先于尺寸”的顺序排列：坐标与定位属性（`x`、`y`、`anchors`、`Layout.alignment` 等）在前，尺寸属性（`width`、`height`、`implicitWidth`、`implicitHeight`、`Layout.preferredWidth`、`Layout.preferredHeight` 等）在后。
- 同一组中需要使用多个属性时，支持分组语法的分组属性（如 `anchors { ... }`、`font { ... }`、`sourceSize { ... }`）优先使用分组语法；附加属性组（如 `Layout.*`、`Keys.*`）必须保持点属性写法，不适用分组语法。
- 空行用于分隔结构性逻辑块：`id` 与自定义属性声明、自定义属性声明与信号声明、信号声明与函数、函数与对象属性赋值、对象属性赋值与信号处理器、信号处理器与子对象；函数体或信号处理器内部相邻但相互独立的代码块之间也应插入空行，包括连续的 `if`、`for`、`while`、`switch` 等语句，或条件判断与循环等不同逻辑块之间。`if` / `else if` / `else` 组成的同一条件链不插入空行；同一语句块内的连续简单语句不插入空行；连续简单属性赋值之间不插入空行；语义分组通过排列顺序体现，不通过空行体现。
- 对象属性每行一个绑定，层级之间保持一个缩进层级。
- 长表达式换行时保持参数或操作符对齐，不压缩到单行。
- 同一文件内的换行与对齐风格保持一致。
- QML JavaScript 代码中的变量声明按用途选择关键字：常量使用 `const`，局部变量使用 `let`，需要函数作用域或全局作用域时使用 `var`。
- 新增代码不得用 `var` 声明普通局部变量；修改既有代码时，应将 `var` 局部变量改为 `let` 或 `const`。
- 跨函数共享的状态应通过 QML 属性或单例暴露，避免依赖 JavaScript 全局变量；确需使用 JavaScript 全局作用域时，使用 `var` 并用 Doxygen 注释说明原因。
- `property var` 是 QML 属性类型声明，不属于 JavaScript 变量声明规则。
- 组件库中不输出无意义的调试日志；确需断言时使用 `console.assert`。

## 13. 检查清单

提交 QML 代码前确认：

- [ ] 已按工程职责选择正确组织方式：可复用模块、宿主程序或页面插件。
- [ ] QML 入口或组件已按工程类型加入 `QML_FILES` 或 `res.qrc`，资源前缀未与其他工程冲突。
- [ ] 可复用 QML 模块工程的 `qmldir` 声明与真实文件一致，单例已注册。
- [ ] 文件头部与 import 顺序符合规范，项目模块带版本号。
- [ ] 视觉组件根对象 id 为 `root`，私有对象 id 为 `__private` 且位于末尾；非视觉全局定义单例可省略 `__private`。
- [ ] 公开属性、信号、函数与私有实现分离。
- [ ] 所有函数实现均位于 `__private`；对外函数仅为同名包装函数，且只调用 `__private` 中的同名实现；非视觉全局定义单例的公开换算函数除外。
- [ ] 必填输入使用 `required property`。
- [ ] 可复用控件内部未显式设置根对象的 `x`、`y`、`width`、`height`，未自行锚定父容器。
- [ ] 控件整体的像素级定位由业务层指定，控件仅提供固有尺寸或布局偏好，内部相对布局未外泄到父容器。
- [ ] 颜色、字体通过统一主题解析接口获取；尺寸与字号按 7.3 的统一缩放规则换算。
- [ ] 工程中不存在横向/纵向独立缩放因子，也未在 QML 中重复乘系统 DPI。
- [ ] 注释为英文 Doxygen 格式，文件头包含 `@file` 与 `@brief`。
- [ ] 集合操作通过统一函数维护，未暴露内部 model。
- [ ] 用户可见文本使用 `qsTr()`，且 `qsTr()` 中只填写英文源字符串，内部标识未被翻译。
- [ ] 未使用异常，无效输入有安全返回。
- [ ] 未引入与现有代码风格明显不一致的缩进、分号或命名。
