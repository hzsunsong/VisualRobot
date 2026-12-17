# QML 开发规范与实践指南

## 1. 适用范围

本指南用于约束 QML 代码的结构、命名、注释、布局、封装、国际化与工程组织，同时沉淀项目实践中形成的实现经验和设计取舍。

本指南适用于所有 QML 模块、宿主程序、页面插件和业务组件。文中 `<Module>`、`<Host>`、`<Plugin>`、`ExampleControl`、`GlobalDef`、`Theme` 均为占位符，不指代具体工程或模块。

规则语气约定：

- **必须**：强制要求，代码评审时应视为阻塞项。
- **推荐**：默认选择；有充分理由可偏离，但应在 Doxygen 注释中说明原因。
- **禁止**：不得采用；确需采用时必须先调整设计或经评审确认。

当本指南与项目级协作规则冲突时，以项目级协作规则为准。历史代码不作为新增代码的依据；修改遗留代码时，应逐步向本指南收敛。

## 2. 工程类型与文件组织

含有 QML 代码的工程按职责分为三类。编写代码前先确定工程职责，再选择对应组织方式。

### 2.1 工程类型选择

| 工程类型 | 主要职责 | 典型产物 | 判断依据 |
| --- | --- | --- | --- |
| 可复用 QML 模块工程 | 对外提供可 import 的 QML 类型、单例和资源 | QML 插件动态库 | 其他工程通过 `import <Module> 1.0` 使用其类型 |
| 宿主程序工程 | 承载 QML 引擎、窗口、上下文对象和插件装配 | 可执行程序 | 工程提供主入口，QML 负责界面装配 |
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
- 模块级全局定义单例命名为 `<Module>Def.qml`；主题模块入口单例按模块对外类型命名，不套用 `<Module>Def.qml` 约定。
- 视觉组件根对象通常使用 `Item`；非视觉单例使用 `QtObject`。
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

## 3. 文件结构与对象成员顺序

### 3.1 对象成员顺序

Qt 官方 QML 编码约定给出的基础顺序是：

`id` → 属性声明 → 信号声明 → JavaScript 函数 → 对象属性 → 子对象

本指南在此基础上补充枚举、对外函数包装器、信号处理器和私有对象位置，形成如下固定顺序：

1. 文件级 Doxygen 注释
2. `pragma Singleton`（如适用，第一条有效语句）
3. import 列表
4. 根对象与 `id: root`
5. 枚举定义
6. 自定义属性声明：`required property`、`readonly property`、`property`、`property alias`
7. 信号声明 `signal`
8. 对外函数包装器 `function`仅调用 `__private` 中的同名函数
9. 对象属性赋值：布局与几何、内容数据、外观、文本行为、交互配置
10. 信号处理器
11. 子对象
12. 私有对象 `QtObject { id: __private }`，作为视觉组件的最后一个子对象

### 3.2 视觉组件骨架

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
    function updateLayout() : void {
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

        /** @brief Preferred width expressed in design units. */
        readonly property int preferredWidth: GlobalDef.dp(64)

        /** @brief Preferred height expressed in design units. */
        readonly property int preferredHeight: GlobalDef.dp(48)

        /** @brief Applies layout changes in one place. */
        function updateLayout() : void {
        }
    }
}
```

`GlobalDef` 表示项目全局定义单例占位符，实际代码中替换为主题或全局定义模块对外暴露的名称。

### 3.3 非视觉单例的特殊写法

`QtObject` 没有用于接收裸子对象的默认属性。非视觉单例不能直接把 `QtObject { id: __private }` 写成根对象的裸子对象，否则会出现 `Cannot assign to non-existent default property` 错误。

需要私有实现时，必须使用显式属性持有：

```qml
QtObject {
    id: root

    /** @brief Private implementation object holding singleton logic. */
    readonly property QtObject __private: QtObject {
        id: privateImplementationObject

        /** @brief Implements the conversion logic. */
        function convert(value : real) : real {
            return value
        }
    }

    /** @brief Public wrapper of the conversion logic. */
    function convert(value : real) : real {
        return __private.convert(value)
    }
}
```

单例内部调用统一使用 `__private.convert()`；私有实现对象内部如需区分自身，可使用 `privateImplementationObject` 作为 id。

## 4. 命名规则

### 4.1 文件与类型

- 组件文件名使用 PascalCase，例如 `ExampleControl.qml`。
- 文件名必须与组件对外类型名一致。
- 模块入口文件使用 PascalCase，并与模块对外暴露的类型名一致。
- 模块级全局定义单例使用 `<Module>Def.qml`。
- 主题模块入口单例按模块对外类型命名。

### 4.2 id

- 根对象 `id` 固定为 `root`。
- 视觉组件的私有对象 `id` 固定为 `__private`，且放置在文件末尾。
- 非视觉单例的私有实现对象通过属性名 `__private` 暴露，内部 id 使用 `privateImplementationObject` 之类的明确名称。
- 其他对象 id 使用 camelCase，体现职责而非类型，例如 `listView`、`stackLayout`、`pageModel`、`statusText`。
- 避免使用无语义的 `item1`、`rect2` 等 id。
- 组件内部引用自身属性时使用 `root.xxx`，不省略 root 前缀。

### 4.3 属性、信号与函数

- 属性、信号、函数均使用 camelCase。
- 布尔属性使用 `is`、`has`、`can` 等前缀，例如 `isCurrent`。
- 枚举类型与枚举值使用 PascalCase，并通过类型名限定访问，例如 `ExampleControl.Alignment.Left`。
- 函数声明显式标注参数与返回值类型；无返回值使用 `: void`。
- 信号参数声明类型，并在 Doxygen 注释中使用 `@param[in]` 说明。
- 声明 QML 属性时优先使用显式类型，例如 `int`、`real`、`bool`、`string`、`color`、`url`、`Component`、`QtObject` 等；只有确实需要保存动态对象、数组或任意类型值时，才使用 `property var`。

```qml
/**
 * @brief Resolves the page component at the given index.
 * @param[in] index Zero-based page index.
 * @return The page component, or null when the index has no page.
 */
function get(index : int) : Component {
    const object = pageModel.get(index)

    if (null === object) return null

    return object.page
}
```

## 5. 注释规范

注释服务于后续维护者，目标是说明业务意图、约束和设计取舍，而不是翻译代码。

### 5.1 通用原则

- 注释必须全部使用英文，并严格遵循 Doxygen 语法。
- 注释解释意图、约束和业务逻辑；禁止机械翻译变量名、函数名或表达式，禁止添加无效注释。
- 声明处说明职责、参数方向、返回值含义和调用方必须知道的约束；控制流程、状态同步、生命周期与性能取舍等“为什么这样实现”的内容写入 `@details` 或 `@note`。
- 对外部传入且生命周期不由本组件管理的对象（例如 C++ 上下文对象、model、`Component`），应在 `@note` 中说明所有权边界，避免调用方误判释放责任。
- 主题 token 表等数据型属性可按组添加 `@brief`，避免逐条添加无意义注释。

### 5.2 文件头与声明注释

- QML 文件必须以英文 Doxygen 文件头开始，包含 `@file` 与 `@brief`；`@file` 只写文件名，`@brief` 用一句英文说明文件职责。
- 类型、自定义属性声明（`property`、`required property`、`readonly property`、`property alias`）、信号、函数、枚举应包含 `/** @brief ... */`。
- 文件与声明的说明性注释统一使用 `/** ... */`，不使用 `//` 或普通 `/* ... */` 替代。
- 常用标签：`@file`（文件名）、`@brief`（一句话职责）、`@details`（设计背景或行为细节）、`@param[in]`（参数方向与语义）、`@return`（返回值含义）、`@note`（调用方必须知道的约束）、`@pre`（前置条件）。
- 函数与信号参数使用 `@param[in]`，返回值使用 `@return`。

### 5.3 函数体内部注释

- 函数体和信号处理器内部的临时说明使用普通 `//`，不写 Doxygen 块；Doxygen 块只用于声明处。
- 函数体内注释只解释非显而易见的实现约束，不逐行翻译 JavaScript 语句。

示例：

```qml
QtObject {
    id: __private

    /**
     * @brief Resolves the active page component.
     * @details Falls back to null when the model has no page at the index.
     * @param[in] index Zero-based page index.
     * @return The page component, or null when the index has no page.
     * @note The caller owns the returned component.
     */
    function get(index : int) : Component {
        if (null === root.pageModel) return null

        // Ignore indexes outside the loaded page range.
        return root.pageModel.get(index).page
    }
}
```

## 6. 对外 API 与封装

### 6.1 属性分层

- 调用方必须提供的输入使用 `required property`。
- 派生值或不允许外部修改的值使用 `readonly property`。
- 可由调用方配置的状态使用 `property`。
- 私有状态、私有主题值、私有布局参数统一放在 `__private` 或单例的私有实现属性中。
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

- 可复用视觉控件的所有函数实现统一放在 `__private` 中。
- 外部不需要访问的函数只在 `__private` 中声明。
- 外部需要访问的函数在根对象公开区域声明同名包装函数，函数体只调用 `__private` 中的同名函数，不在包装函数中编写业务逻辑。
- 组件内部调用统一使用 `__private.functionName()`，不通过公开包装函数调用内部实现。
- 非视觉单例若只提供纯换算函数，可在根对象直接实现；若包含状态或复杂逻辑，应通过显式私有实现属性组织，并保持同一模块内风格一致。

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

### 7.1 几何职责边界

- 可复用控件内部不得显式设置根对象的 `x`、`y`、`width`、`height`，也不得自行把根对象锚定到父容器。
- 可复用控件通过 `implicitWidth`、`implicitHeight` 表达基于内容、主题和缩放的自然尺寸。
- `Layout.preferredWidth`、`Layout.preferredHeight` 是使用方在布局中覆盖自然尺寸的手段，不属于控件内部实现。
- 控件在业务层或容器中的具体位置和尺寸由使用方决定：位于布局容器中时使用 `Layout` 附加属性；不位于布局容器中时使用 `anchors` 或像素级 `x`、`y`、`width`、`height`。
- 控件整体在父容器中的像素级定位属于业务层决策，不应固化在可复用控件内部；控件内部的相对布局仍可在控件自身中表达。
- 应用主窗口、页面根节点的尺寸和位置由业务层决定，可以直接设置 `width`、`height`。

### 7.2 隐式尺寸与显式尺寸

实现可复用自定义控件时，推荐在控件内部设置 `implicitWidth`、`implicitHeight`，不推荐直接设置根的 `width`、`height`。

依据 Qt Quick 文档与行业通用做法：

- 未显式指定 `width` / `height` 时，Item 的有效尺寸来自 `implicitWidth` / `implicitHeight`。
- 当 Item 是布局子项时，布局使用隐式尺寸计算首选尺寸；布局会重新计算尺寸，因此显式 `width` / `height` 不作为首选尺寸的推荐来源。
- Qt Quick Layouts 确定首选尺寸的优先级为：`Layout.preferredWidth` / `Layout.preferredHeight` → `implicitWidth` / `implicitHeight` → `width` / `height`。`width` / `height` 只是最后兜底，不应作为可复用控件的自然尺寸来源。
- `implicitWidth` / `implicitHeight` 是自然尺寸提示，不强制最终尺寸；`width` / `height` 是强制尺寸，会削弱组件在不同布局中的适应能力。

因此：

- 可复用控件应提供有效的 `implicitWidth`、`implicitHeight`，默认 `0 x 0` 通常不能为布局提供有意义的自然尺寸。
- 在布局中需要覆盖自然尺寸时，应在使用处设置 `Layout.preferredWidth` / `Layout.preferredHeight`。
- 内容自然产生的隐式尺寸，例如 `Text.implicitWidth`，可直接使用，不应重复换算。
- 设计常量尺寸应通过全局缩放函数换算，见 7.4。

### 7.3 布局方式选择

布局方式的默认选择策略是：需要空间分配时使用 `Layout`，简单相对关系使用 `anchors`，简单等尺寸顺序排列使用定位器，固定坐标作为最后选择。

这个策略不是绝对优先级，应按具体场景选择：

| 场景 | 推荐方式 |
| --- | --- |
| 多个子项需要按行、列、网格排列，并随可用空间伸缩 | `RowLayout`、`ColumnLayout`、`GridLayout` 等 `Layout` 布局 |
| 简单居中、贴边、填充父容器、两个控件边界对齐 | `anchors` |
| 简单固定尺寸顺序排列 | `Row`、`Column`、`Grid`、`Flow` 等定位器 |
| 静态 UI、画布式定位、装饰元素、业务层像素级定位 | `x` / `y` 固定坐标 |

依据 Qt 官方文档与官方博客：

- Qt Quick Layouts 会自动调整子项大小，适合可调整大小的用户界面。
- 布局负责管理子项的位置、大小和 anchors；布局子项不应再手动设置 `x`、`y`、`width`、`height`、`anchors` 等会影响几何形状的属性。
- Qt Quick 定位文档将手动 `x/y` 定位定位为静态 UI 中效率最高的方式，将 `anchors` 定位为相对定位方式，将 `Layouts` 定位为可调整大小 UI 的主要方式。
- 定位器只负责摆放子项，不改变子项尺寸；anchors 灵活但较啰嗦，多个控件随窗口变化调整尺寸时不够简单；Layouts 正是为简化可伸缩 UI 布局而引入。

因此：

- 可复用控件内部有多个子项且需要自适应尺寸分配时，优先使用 `Layout`。
- 简单相对关系使用 `anchors`，不要把复杂空间分配逻辑拆散到大量 anchor 绑定中。
- 简单等尺寸顺序排列可使用定位器，避免不必要的布局开销。
- 固定坐标只用于静态、画布式或明确的业务层像素级定位，不作为常规控件内部布局方式。

### 7.4 全局缩放

全局设计缩放由宿主程序或最外层业务层负责计算并注入，不使用 Qt 默认值替代业务设计基准。

- 全局缩放值统一命名为 `uiScale`，类型为 `real`。
- `uiScale` 可通过上下文属性或全局定义单例属性提供；同一工程中只允许一种注入路径。
- `uiScale` 默认值为 `1.0`；未注入时模块按 `1.0` 计算，保证模块可独立测试。
- 可复用控件通过全局定义单例暴露 `dp(value)`、`sp(value)` 两个换算函数，控件内部所有设计常量尺寸必须通过这些函数换算。
- 需要适配不同端时，只需修改 `uiScale` 的计算或注入值，不应逐个控件硬编码缩放比例。
- 禁止在控件内部直接引用屏幕 DPI、设备像素比或窗口尺寸推导缩放比例；这些判断属于展示环境适配，不属于控件职责。
- `dp()` 用于所有设计尺寸，包括 `width`、`height`、`implicitWidth`、`implicitHeight`、`spacing`、`padding`、`margins`、`anchors.margins`、`Layout.preferredWidth`、`Layout.preferredHeight`、`x`、`y` 等。
- `sp()` 用于字号缩放，且仅用于 `font.pixelSize`，见 7.6。
- `font.pointSize` 不参与项目统一缩放，只有明确需要物理字号或系统字体偏好时才使用。
- `fontScale` 默认跟随 `uiScale`；仅在业务明确要求字号与尺寸使用不同缩放系数时才单独配置。
- 禁止在 `sp()` 中再次乘以屏幕 DPI、设备像素比或 `uiScale` 以外的本地系数。
- 需要为不同端使用不同参考尺寸时，差异应集中在宿主程序或最外层业务层的 `uiScale` 计算处，不应扩散到可复用控件。

### 7.5 常用布局规则

- 需要自适应伸缩的线性排列优先使用 `RowLayout`、`ColumnLayout`。
- 简单等尺寸顺序排列可使用 `Row`、`Column` 等定位器。
- 页面切换使用 `StackLayout`，不把它当作普通线性排列容器。
- 使用 `Layout.fillWidth`、`Layout.fillHeight` 与 `Layout.preferredWidth`、`Layout.preferredHeight` 表达尺寸策略。
- 按比例分配空间时可使用 `Layout.preferredHeight: 1` 等权重写法，并用 Doxygen 注释说明比例含义。
- `ListView` 作为裁剪容器时设置 `clip: true`；不允许用户滚动时设置 `interactive: false`。
- delegate 通过 `implicitWidth`、`implicitHeight` 声明固有尺寸，避免依赖外部隐式尺寸。
- 禁止在可复用控件中硬编码与主题 token 对应的颜色、字体、圆角、边框等视觉值。

### 7.6 字体单位选择

当需求是“窗口尺寸变化时，窗口尺寸和字体同步变化，并同时适用于桌面端和移动端”时，推荐使用 `font.pixelSize` 配合统一缩放函数 `sp()`，不推荐把 `font.pointSize` 作为主方案。

Qt 官方语义：

- `font.pointSize` 是 `real`，表示以点为单位字号，属于设备无关的物理尺寸设置。
- `font.pixelSize` 是 `int`，表示以像素为单位字号，属于设备相关设置。
- 如果同时指定 `font.pointSize` 和 `font.pixelSize`，将使用 `font.pixelSize`。
- `font.pointSize` 适合希望文字保持物理尺寸或遵循系统字体偏好的场景，但不天然跟随窗口尺寸变化。
- 桌面端和移动端对“点”的解释会受平台逻辑 DPI 和字体策略影响，跨端保持严格设计比例时不确定性更高。

结合项目需求，字体应属于统一布局缩放体系的一部分：

| 场景 | 推荐 |
| --- | --- |
| 字体需要随窗口尺寸同步缩放 | `font.pixelSize: sp(value)` |
| 控件尺寸、间距、字体需要同一比例 | `dp()` 与 `sp()` 共用同一个 `uiScale` |
| 希望依赖系统字体偏好或物理字号 | `font.pointSize` |
| 桌面端、移动端严格保持设计比例 | `font.pixelSize` + 统一缩放因子 |
| 已启用 Qt 高 DPI 缩放 | 不再手动乘 `Screen.devicePixelRatio` |

规则：

- 需要统一缩放的字体必须使用 `font.pixelSize`，并通过 `sp()` 换算。
- 不得同时设置 `font.pointSize` 和 `font.pixelSize`。
- `sp()` 与 `dp()` 必须基于同一个 `uiScale`，保证字体与窗口尺寸同步变化。
- 不得通过 `Item.scale` 缩放整个界面来替代字体和布局尺寸的属性级缩放。
- 已启用 Qt 高 DPI 缩放时，不得把 `Screen.devicePixelRatio` 作为 UI 缩放因子重复相乘。
- 只有在明确需要物理字号或系统字体偏好时，才使用 `font.pointSize`，且不应与统一设计比例缩放混用。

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

### 8.3 主题文件 token 一致性

修改主题相关代码或任一 `.theme` 文件时，必须确保所有主题文件使用完全一致的 token 字段结构，只有具体值允许不同。

规则：

- `primitive`、`semantic`、`component` 三层的字段路径与字段类型必须完全一致。
- 新增、删除或重命名 token 时，必须同步修改所有 `.theme` 文件，不允许某个主题独占字段。
- 字段值、颜色值以及 alias 指向可以按主题不同而不同；alias 指向视为该字段的值，不要求跨主题一致。
- `component` 字段尤其必须一一对应，不允许一个主题存在而另一个主题缺失。
- 只有确实没有对应 semantic token、且属于某个控件专属特殊值时，才允许加入 `component`；能用 semantic token 表达的值一律不得加入 `component`，避免 token 污染。

## 9. 模型、视图与页面管理

- 非必要情况下不使用 QML model（如 `ListModel`），优先使用 C++ model，以提高程序性能；复杂页面对象使用 `Component`。
- `ListView` 负责导航项或列表项展示，`StackLayout` 负责页面切换，`currentIndex` 由同一个数据源驱动。
- 页面组件通过 `Loader { sourceComponent: model.page }` 延迟加载。
- delegate 中只保留数据映射和布局，复杂行为委托给独立组件。
- 页面集合与导航项集合必须一一对应；同步逻辑集中在容器组件的公开函数中。
- 调用方通过容器组件的函数添加页面，不直接访问内部 model。

## 10. 函数与事件处理

- 函数实现位置按 6.4 执行。
- 函数保持单一职责，复杂逻辑拆分到 `__private` 的辅助函数。
- 信号处理器保持简短，只负责调用明确的业务函数或更新状态。
- `Component.onCompleted` 用于初始化；属性变化处理器用于响应配置变化。
- 状态切换逻辑统一收敛到 `__private.updateLayout()` 等命名明确的函数。
- 使用 `switch` 处理枚举分支时，每个 `case` 使用代码块包裹，并提供 `default`。
- 不可达分支使用 `console.assert(false)` 显式暴露，不使用异常。
- 输入校验优先使用早返回，例如 `if (null === object) return null`。
- 严格比较时建议把常量放在左侧，例如 `null === value`、`"" === name`，保持同一文件内的比较风格一致。
- 实现指针输入时应优先使用非可视输入处理程序，例如 `TapHandler`、`HoverHandler`、`DragHandler`、`PinchHandler`、`PointHandler`、`WheelHandler`，按输入意图拆分处理器；键盘输入使用 `Keys` 附加属性或 `KeyNavigation`。与 `MouseArea` 等可视事件处理项相比，输入处理程序更利于视觉与行为分离，也更适合多指针设备。如非必要，禁止使用 `MouseArea` 等传统桌面型事件处理器；确需使用时，必须在 Doxygen 注释中说明原因。

### 10.1 日志策略

业务代码需要在足以还原主体调用流程的位置记录日志，例如页面加载、集合增删、状态切换、插件加载、外部设备操作等关键节点。日志应包含必要的索引、名称或结果上下文，使维护者能判断调用顺序和当前对象。

规则：

- 统一使用 `console.log`、`console.info`、`console.warn`、`console.error`，按影响程度选择级别；不得在 QML 中直接调用 C++ 的 `LOG_*` 接口。
- 在公开 API 的关键入口、状态迁移结果和跨模块协作处输出适当日志；日常计算、属性绑定和重复触发的高频路径不得输出噪音日志。
- 异常路径必须记录日志，包括无效输入、集合操作失败、跨模块调用失败、外部资源不可用以及不可达分支；根据影响程度选择 `console.warn` 或 `console.error`。
- 不可达分支使用 `console.assert(false)` 显式暴露。
- 日志文案使用英文，包含稳定标识（插件 id、注册键、索引）、结果和失败原因；不输出完整对象、大 model、大数组或敏感数据。日志属于开发者信息，不调用 `qsTr()`；用户可见文本按第 11 节处理。
- 使用 `%1`、`%2` 等占位符配合字符串的 `arg()` 传参，禁止用 `+` 拼接构造日志正文。多个占位符应在一次 `arg()` 调用中传入，避免链式调用时参数中的 `%1` 被提前替换。
- 日志文案不重复添加时间、级别、函数名和行号，由 `console` 统一添加。
- 审计事件不得用 `console` 日志替代；项目提供 C++ 上下文审计接口时，通过该接口按审计事件记录必要字段，QML 侧只负责调用。
- 高频路径（属性绑定、`onXChanged`、逐帧回调、delegate）中的日志需要限流或降级，避免影响性能。
- 可复用控件不得输出无意义的调试日志；只有会改变模型、切换状态或影响调用流程的操作才输出日志。

示例：

```qml
QtObject {
    id: __private

    /**
     * @brief Loads the page at the given index.
     * @param[in] index Zero-based page index.
     * @return True when the page was loaded.
     * @note The page model is owned by the host.
     */
    function loadPage(index : int) : bool {
        if (null === root.pageModel) {
            console.error("load the page failed. reason:%1".arg("null page model"))
            return false
        }

        if (index < 0 || index >= root.pageModel.count) {
            console.warn("load the page failed. index:%1 count:%2".arg(index, root.pageModel.count))
            return false
        }

        console.info("load the page. index:%1".arg(index))
        return true
    }
}
```

## 11. 国际化

- 所有面向用户显示的文本使用 `qsTr("...")`。
- `qsTr()` 中只能填写英文源字符串，不得直接写入中文或其他非英文文本；非英文显示文本必须通过翻译文件提供。
- 模块名、注册键、内部协议字段等不得翻译。
- 动态文本通过属性传入时，翻译应在数据产生侧完成。

## 12. 代码格式与空行

### 12.1 基本格式

- 使用 4 个空格缩进，不使用 Tab。
- QML 属性绑定和 JavaScript 语句末尾不写分号，保持项目风格一致。
- 左花括号与类型或函数声明在同一行。
- 对象属性每行一个绑定，层级之间保持一个缩进层级。
- 长表达式换行时保持参数或操作符对齐，不压缩到单行。
- 同一文件内的换行与对齐风格保持一致。

### 12.2 对象内部排列

- QML 对象内部按 `id` → 自定义属性声明 → 信号声明 → JavaScript 函数 → 对象属性赋值 → 信号处理器 → 子对象排列。
- 自定义属性声明指 `property`、`required property`、`readonly property`、`property alias`；对象属性赋值指内置属性绑定，例如 `implicitWidth`、`anchors`、`color`、`source`。
- 对象属性赋值按语义分组：布局与几何 → 内容数据 → 外观 → 文本行为 → 交互配置。
- 布局与几何属性内部按“定位优先于尺寸”的顺序排列：坐标与定位属性（`x`、`y`、`anchors`、`Layout.alignment` 等）在前，尺寸属性（`width`、`height`、`implicitWidth`、`implicitHeight`、`Layout.preferredWidth`、`Layout.preferredHeight` 等）在后。
- 同一组中需要使用多个属性时，支持分组语法的分组属性（如 `anchors { ... }`、`font { ... }`、`sourceSize { ... }`）优先使用分组语法；附加属性组（如 `Layout.*`、`Keys.*`）必须保持点属性写法，不适用分组语法。

### 12.3 空行规则

- 空行用于分隔结构性逻辑块：`id` 与自定义属性声明、自定义属性声明与信号声明、信号声明与函数、函数与对象属性赋值、对象属性赋值与信号处理器、信号处理器与子对象。
- 函数体或信号处理器内部相邻但相互独立的代码块之间应插入空行，包括连续的 `if`、`for`、`while`、`switch` 等语句，或条件判断与循环等不同逻辑块之间。
- 变量声明块与后续控制流块之间应插入空行；条件块结束后若继续执行其它语句，也应插入空行。
- `if / else if / else` 组成的同一条件链不插入空行。
- `return`、`continue` 以及循环中的 `break` 等控制转移语句前，如果同一语句块中已有其它语句，应插入空行；若该语句是代码块内的第一条语句则不插入空行。
- `switch` 的 `case / default` 分支视为同一结构块，分支之间不插入空行，分支中的 `break` 与分支体视为同一逻辑块，不在 `break` 前插入空行。
- 同一语句块内的连续简单语句不插入空行；连续简单属性赋值之间不插入空行；语义分组通过排列顺序体现，不通过空行体现。

### 12.4 变量声明

- QML JavaScript 代码中的变量声明按用途选择关键字：常量使用 `const`，局部变量使用 `let`，需要函数作用域或全局作用域时使用 `var`。
- 新增代码不得用 `var` 声明普通局部变量；修改既有代码时，应将 `var` 局部变量改为 `let` 或 `const`。
- 跨函数共享的状态应通过 QML 属性或单例暴露，避免依赖 JavaScript 全局变量；确需使用 JavaScript 全局作用域时，使用 `var` 并用 Doxygen 注释说明原因。
- `property var` 是 QML 属性类型声明，不属于 JavaScript 变量声明规则。
- 声明 QML 属性时优先使用显式类型；只有确实需要保存动态对象、数组或任意类型值时，才使用 `property var`。

## 13. 检查清单

提交 QML 代码前确认：

- [ ] 已按工程职责选择正确组织方式：可复用模块、宿主程序或页面插件。
- [ ] QML 入口或组件已按工程类型加入 `QML_FILES` 或 `res.qrc`，资源前缀未与其他工程冲突。
- [ ] 可复用 QML 模块工程的 `qmldir` 声明与真实文件一致，单例已注册。
- [ ] 文件头部与 import 顺序符合规范，项目模块带版本号。
- [ ] 根对象 id 为 `root`，视觉组件私有对象 id 为 `__private` 且位于末尾。
- [ ] 非视觉单例未把 `QtObject` 作为裸子对象，私有实现通过显式属性持有。
- [ ] 公开属性、信号、函数与私有实现分离。
- [ ] 所有函数实现均位于 `__private`；对外函数仅为同名包装函数，且只调用 `__private` 中的同名实现；单例纯换算函数例外。
- [ ] 必填输入使用 `required property`。
- [ ] 可复用控件内部未显式设置根对象的 `x`、`y`、`width`、`height`，未自行锚定父容器。
- [ ] 控件整体定位由业务层指定，控件仅提供有效 `implicitWidth`、`implicitHeight` 或布局偏好。
- [ ] 坐标与定位属性排在尺寸属性之前。
- [ ] 布局方式选择符合场景：需要空间分配时用 `Layout`，简单相对关系用 `anchors`，固定坐标仅用于静态或业务层像素级定位。
- [ ] 设计尺寸通过 `dp()` 换算，统一缩放字体使用 `font.pixelSize` 与 `sp()`，未同时设置 `font.pointSize`，未重复 DPI 缩放。
- [ ] 颜色、字体通过统一主题解析接口获取；设计尺寸通过 `dp()` / `sp()` 换算，固有尺寸和布局偏好除外。
- [ ] 所有 `.theme` 文件的 token 字段路径与类型完全一致，仅字段值不同；`component` 字段一一对应且未发生 token 污染。
- [ ] 注释为英文 Doxygen 格式，文件头包含 `@file` 与 `@brief`，声明处注释完整，无机械翻译或无效注释。
- [ ] 业务流程包含适当日志，异常路径已用 `console.warn` / `console.error` 记录；日志使用 `%1` 占位符与 `arg()` 传参，未输出敏感数据或高频噪音。
- [ ] 高频路径日志已限流或降级，审计事件未用 `console` 日志替代。
- [ ] 集合操作通过统一函数维护，未暴露内部 model。
- [ ] 用户可见文本使用 `qsTr()`，且 `qsTr()` 中只填写英文源字符串，内部标识未被翻译。
- [ ] 未使用异常，无效输入有安全返回。
- [ ] 控制转移语句、独立代码块、switch 分支和空行规则符合要求。
- [ ] 变量声明使用 `const`、`let`、`var` 的语义分工；QML 属性优先使用显式类型，仅动态数据使用 `property var`。
- [ ] 未引入与现有代码风格明显不一致的缩进、分号或命名。

## 14. 参考依据

- Qt QML Coding Conventions：`https://doc.qt.ac.cn/qtforpython-6/overviews/qml-codingconventions.html`
- Qt Quick `Item`：`https://doc.qt.ac.cn/Qt-6/qml-qtquick-item.html`
- Qt Quick Layouts Overview：`https://doc.qt.ac.cn/Qt-6/qtquicklayouts-overview.html`
- Qt Quick 重要概念 - 定位：`https://doc.qt.ac.cn/qt/qtquick-positioning-topic.html`
- Qt 官方博客《Qt Quick 布局介绍》：`https://www.qt.io/cn/blog/2013/05/18/introducing-qt-quick-layouts?hs_amp=true`
- Qt 官方博客《Introducing Qt Quick Layouts》：`https://www.qt.io/blog/2013/05/16/introducing-qt-quick-layouts`
- Qt 官方 QML `font` 值类型：`https://doc.qt.ac.cn/qt/qml-font.html`
- QML `string` 值类型与 `arg()` 占位符：`https://doc.qt.io/qt-6/qml-string.html`
- Qt Scalability：`https://doc.qt.io/qt-6.8/zh/scalability.html`
- Qt High DPI：`https://doc.qt.io/qt-6.8/zh/highdpi.html`
- MDN JavaScript 作用域与变量声明：`https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide/Grammar_and_types`
- 相关行业讨论 - 隐式尺寸：`https://stackoverflow.com/questions/45946808/difference-between-width-height-and-implicitwidth-height`
- 相关行业讨论 - 文本缩放：`https://stackoverflow.com/questions/57876384/whats-the-proper-way-for-scaling-text`
