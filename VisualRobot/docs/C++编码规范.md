# C++编码规范

> 适用范围：使用 C++ 开发的客户端项目通用代码。  
> 目标：统一变量、类型、函数、类、注释、日志、错误处理和代码格式，使代码易读、易维护、可评审。

---

## 1. 总则

### 1.1 用词约定

| 用词     | 含义                      |
| ------ | ----------------------- |
| **必须** | 强制要求；新代码未满足时应在评审中退回修改   |
| **禁止** | 强制禁止；确有必要时应先评审并在代码中说明原因 |
| **应当** | 默认要求；不满足时需要说明理由         |
| **可以** | 允许但不强制                  |

### 1.2 基本原则

1. 可读性优先，不为技巧牺牲清晰度。
2. 同一文件、同一类内保持风格一致。
3. 变量、函数、类和成员默认使用最小可见性。
4. 资源由对象生命周期管理，优先明确所有权。
5. 非必要不使用异常；业务失败通过返回值、错误码或状态表达。
6. 内部标识使用稳定英文标识，不随语言变化。
7. 注释解释意图、约束和业务逻辑，不翻译代码。

---

## 2. 文件与包含

### 2.1 文件头

每个 `.h`、`.hpp`、`.cpp` 文件**必须**以英文 Doxygen 文件头开始：

```cpp
/**
 * @file samplecontroller.h
 * @brief Declares a sample controller.
 */
```

`@file` 只写文件名，`@brief` 用一句英文说明文件职责。

### 2.2 包含保护

- **必须**使用宏保护，**禁止**使用 `#pragma once`。
- 保护名使用 `MODULE_FILENAME_H`，`.hpp` 使用 `MODULE_FILENAME_HPP`。
- `#endif` 后**必须**写注释。

```cpp
#ifndef SAMPLE_SAMPLECONTROLLER_H
#define SAMPLE_SAMPLECONTROLLER_H

// ...

#endif // SAMPLE_SAMPLECONTROLLER_H
```

### 2.3 包含顺序

按顺序分组，每组之间空一行：

1. 标准库头文件；
2. 第三方框架头文件；
3. 项目其他头文件；
4. 当前 `.cpp` 对应的自身头文件，放最后。

优先使用前置声明减少头文件依赖。

### 2.4 模板实现文件

- 普通编译单元之间**禁止**互相包含 `.cpp`。
- 模板实现**可以**放在 `include/` 目录下的 `.cpp`、`.hpp` 或 `.inl` 文件中。
- 某个 `.cpp` 需要引用模板实现时，**可以**包含该模板实现文件；否则可能产生链接错误。
- 模板实现文件**应当**在文件头说明其用途，避免被误认为普通编译单元。

### 2.5 定义文件的组织

模块内的定义按下列规则分文件放置，`module` 表示模块名称，全部小写：

- **常量定义**统一放在 `module_def.h`，例如 `io_def.h`。类型别名、`static constexpr` 常量、插件版本号都放这里。
- **简单类型**统一放在 `module_types.h`，例如 `io_types.h`。简单类型指只有成员变量、没有成员函数与虚函数的结构体和枚举类型，例如状态码枚举、配置项结构体、纯数据描述结构体。
- **复杂类型**单独创建类文件。复杂类型指含成员函数、虚函数或有行为约束的类，例如接口类、有方法的类，按类名创建同名小写文件，例如 `iotransport.h`。

放置判定从简到繁：常量进 `module_def.h`；只含数据成员的结构体与枚举进 `module_types.h`；一旦出现成员函数或虚函数，就单独建类文件。

---

## 3. 命名

| 对象             | 规则                    | 示例                          |
| -------------- | --------------------- | --------------------------- |
| 命名空间           | 全小写或项目约定              | `core`、`util`               |
| 类 / 结构体 / 类型别名 | PascalCase            | `SampleController`          |
| 函数 / 方法        | lowerCamelCase        | `loadConfig()`              |
| 初始化函数          | 统一使用 `initial`        | `initial()`                 |
| 变量 / 参数        | lowerCamelCase        | `resourceId`、`previousName` |
| 成员变量           | `m_` + lowerCamelCase | `m_name`、`m_buffer`         |
| 常量             | UPPER_SNAKE_CASE      | `MAX_RETRY_COUNT`           |
| 宏              | UPPER_SNAKE_CASE      | `CHECK_PTR_RETURN`          |
| 枚举类型           | PascalCase            | `ErrorCode`                 |
| 枚举值            | PascalCase            | `NoError`                   |
| 文件名            | 全小写，同一目录风格一致          | `samplecontroller.h`        |

- 类型别名使用 `using` 声明时，按「类型」命名，**必须**使用 PascalCase，**禁止**使用 UPPER_SNAKE_CASE（该写法保留给常量与宏，避免与宏冲突并造成语义误导）：

  ```cpp
  using DeviceId = uint64_t;   // 推荐：类型别名遵循类型命名
  using DEVICE_ID = uint64_t;  // 禁止：与宏/常量命名空间重叠
  ```

- 布尔判断函数使用 `is`、`has`、`can` 等前缀，例如 `isValid()`。
- 配置键、日志字段、协议字段等内部标识使用稳定英文，不随语言变化。
- 不为风格统一而修改已发布的外部契约名称。

---

## 4. 变量、类型与初始化

### 4.1 auto 与统一初始化

定义变量时**优先**使用 `auto` 和统一初始化语法。是否加 `const`、是否使用引用，由业务语义和性能决定。

```cpp
const auto a{100};
const auto r{func()};
const auto name{descriptor.name};

const QString *path{nullptr};
```

- 后续不修改的变量使用 `const`。

- 需要修改容器元素时使用引用：

  ```cpp
  T &t{v[0]};
  ```

- 遍历容器且不想拷贝元素时使用 `const auto &`：

  ```cpp
  for (const auto &v : vec)
  {
      // ...
  }
  ```

- 需要固定整数宽度、浮点精度或明确表达接口语义时，写出显式类型。

- `auto` 推导出代理类型、迭代器包装或不符合预期的临时类型时，写出显式类型。

- 成员变量使用初始化列表的方式实现初始化。

### 4.2 指针与所有权

- 声明指针类型变量时，**优先**使用智能指针；`std::unique_ptr` 优先。

- 如非必要，不使用 `new`、`delete` 管理普通资源。

- 如调用第三方库时必须传裸指针且最终需要调用方释放，可例外处理，但必须明确释放责任。

- 需要分享所有权时才使用 `std::shared_ptr`。

- 仅作观察且不修改对象时，参数或成员使用 `const T *` 或 `const T &`：

  ```cpp
  void parse(const Config *config);
  ```

  不推荐写成 `void parse(Config *config);`，因为调用方无法判断函数是否会修改对象。

- 借用指针**应当**在注释中说明不拥有对象，且不负责释放。

### 4.3 常量

声明常量时**优先**使用静态常量，**禁止**用宏替代常量。

```cpp
static constexpr auto ID{1};
```

### 4.4 异常安全的内存分配

如非必要，不使用 `std::make_unique` 等可能抛异常的分配方式，优先选择不抛异常的等价实现。

```cpp
m_buffer.reset(new(std::nothrow) Buffer);

if (!m_buffer)
{
    return nullptr;
}
```

### 4.5 容器清理

清理 `std::list`、`std::vector`、`QList`、`QVector` 等容器时按用途选择：

- 清空后马上重新填充的（按帧处理的数据、轮询刷新的输出缓冲区等），**应当**直接 `clear()` 保留容量，避免反复分配产生内存碎片。
- 用完不再需要、应当释放内存的，**必须**调用 `cxx::free`（声明在 `cxx_kit.h`），它同时释放容量。

```cpp
cxx::free(items);
```

---

## 5. 类设计

### 5.1 访问控制

- 定义类时严格控制成员和函数的访问权限。
- 不对外公开的内容一律不声明为 `public`，优先使用 `private`；仅派生类需要时使用 `protected`。
- 公开接口保持最小，不暴露内部状态和实现细节。

### 5.2 成员排列

- 相同类型的成员变量放在一起。
- 需要关注内存布局时，大类型变量优先靠前。
- 数据成员放在类最后，私有辅助函数在数据成员之前。

```cpp
class PersonData
{
    int age{0};
    int score{0};

    short level{0};

    char grade{'A'};
    
    std::string name;
    std::string alias;
};
```

### 5.3 getter 与 setter

定义 getter 和 setter 时，**禁止**出现 `get`、`set` 前缀，使用同名重载表达读写语义。

```cpp
class Person
{
public:
    void name(const std::string &name)
    {
        m_name = name;
    }

    const std::string &name() const
    {
        return m_name;
    }

private:
    std::string m_name;
};
```

### 5.4 五法则

定义析构函数、拷贝构造、拷贝赋值、移动构造、移动赋值中的任意一个时，**必须**逐一确认另外四个是否应默认、禁用或自定义。

- 不需要拷贝或移动时，使用 `= delete`。
- 项目已有宏能满足语义时优先使用宏；宏无法满足需求时，可以手写 `= delete`。
- 含资源句柄、容器缓存或生命周期状态的对象默认禁止拷贝。

---

## 6. 函数与参数

### 6.1 参数传递

- 基础类型（如 `char`、`int`、`double`、枚举）按值传递：

  ```cpp
  void setValue(int value);
  ```

- 结构体或类类型使用 `const T &`：

  ```cpp
  void apply(const Config &config);
  ```

- 需要修改的对象使用 `T &`。

- 指针类型使用 `const T *` 表达只读语义：

  ```cpp
  void parse(const int *data);
  ```

- 需要转移所有权时使用 `std::unique_ptr<T>`。

### 6.2 函数实现

- 函数职责单一，命名准确表达动作和结果。
- 不修改对象状态的成员函数**必须**加尾 `const`。
- 优先使用早返回减少嵌套。
- 公共接口**禁止**通过全局可变变量隐式改变行为。
- `.cpp` 文件中**禁止**用 `namespace` 块包裹函数与类成员实现；必须使用完全限定名平铺定义：

  ```cpp
  int Qtx::AbstractListModel::rowCount(const QModelIndex &parent) const
  {
      // ...
  }
  ```

- 文件内辅助函数定义为普通全局函数；不添加 `static`，也不使用匿名命名空间。

---

## 7. 错误、异常与空指针

### 7.1 异常策略

- 业务代码**禁止**用异常表达普通失败，例如无效参数、越界、空指针、加载失败。
- 如非必要，不使用可能抛异常的标准库接口。
- 调用 C++、Qt 或第三方库代码时，如果调用可能抛异常，业务层**必须**编写 `try-catch` 捕获，避免异常传播导致程序崩溃。

```cpp
try
{
    libraryApi.run();
}
catch (const std::exception &error)
{
    LOG_ERROR("library call failed. error:{}", error.what());
    return false;
}
```

### 7.2 空指针检查

- 对于指针可能为空的接口，**必须**检查后再使用。
- 可使用统一封装的 `CHECK_PTR_*` 宏减少重复代码。
- 新增宏时按以下规则处理：
  - 展开为语句、可能出现在 `if / else` 中的宏，**应当**用 `do { ... } while (0)` 包裹，并对参数加括号；
  - 展开为类成员声明的宏，例如特殊成员函数宏，不适用该写法；
  - 禁止新增多语句裸 `if` 宏。
- `assert` **只能**用于内部不变量，不得用于外部输入或可恢复错误。

---

## 8. 日志

- 编写业务代码时添加适当日志，能够体现主体调用流程即可。
- 异常路径**必须**记录日志，便于问题定位。
- 使用统一 `LOG_*` 接口，使用 `{}` 占位符传参，禁止字符串拼接构造日志正文。
- `LOG_AUDIT` 暂时作为审计日志机制使用，按审计事件记录必要字段，不用于普通信息日志。
- 日志正文包含稳定标识、结果和失败原因，不输出完整对象、大容器或敏感数据。
- 日志内容不重复添加时间、级别、函数名和行号，由底层统一添加。
- 高频路径中的日志需要限流或降级，避免影响性能。

---

## 9. 注释

- 对文件、类、函数等添加必要注释，注释**全部使用英文**，并严格遵循 Doxygen 格式。
- 注释目的是帮助程序员理解业务逻辑、设计意图和约束条件。
- **禁止**对代码做机械翻译，**禁止**添加无效注释。

```cpp
/**
 * @brief Opens the resource identified by the supplied key.
 * @param[in] key Stable resource key.
 * @return True when the resource is opened successfully.
 * @note The key is not translated because it is used as a lookup value.
 */
bool open(const std::string &key);
```

常用标签：

| 标签                           | 用途          |
| ---------------------------- | ----------- |
| `@file`                      | 文件名         |
| `@brief`                     | 一句话职责说明     |
| `@details`                   | 设计背景或行为细节   |
| `@param[in]` / `@param[out]` | 参数方向与语义     |
| `@tparam`                    | 模板参数        |
| `@return`                    | 返回值含义       |
| `@note`                      | 调用方必须知道的约束  |
| `@pre`                       | 前置条件        |
| `///<`                       | 常量或枚举项的行尾说明 |

函数体内部使用普通 `//` 注释，不使用 Doxygen 块作为行内说明。

---

## 10. 格式

### 10.1 基本格式

- 使用 4 个空格缩进，不使用 Tab。
- 文件末尾保留一个换行，禁止行尾空格。
- 新文件使用 UTF-8 编码；修改已有文件时保持原编码。
- 一行一个语句，禁止把多个独立语句压在同一行。
- 目标行宽 100 列，硬上限 120 列。
- 类、函数、命名空间和控制语句的左花括号独占一行。
- 空函数体写 `{}`。
- 单一早返回可以写成单行，例如 `if (!ptr) return false;`。

### 10.2 空行

空行用于分隔结构性逻辑块，不用于分隔连续简单语句。

- 变量声明块与后续控制流块之间插入空行。
- 相邻但相互独立的 `if`、`for`、`while`、`switch` 等代码块之间插入空行。
- 条件块结束后继续执行其他语句时插入空行。
- `return`、`continue`、`break` 等控制转移语句前，如果同一语句块中已有其他语句，插入空行；若它是块内第一条语句，则不插入。
- `if / else if / else` 组成的同一条件链不插入空行。
- `switch` 的 `case / default` 分支之间不插入空行。
- 同一语句块内的连续简单语句不插入空行。

```cpp
m_buffer.reset(new(std::nothrow) Buffer);

if (!m_buffer)
{
    return nullptr;
}

const auto size{m_buffer->size()};

if (size == 0)
{
    return nullptr;
}

return m_buffer.get();
```

### 10.3 空格与标点

- 关键字后加空格：`if (...)`、`for (...)`、`switch (...)`。

- 二元运算符两侧加空格，一元运算符不加空格。

- 指针和引用写法：`Type *ptr`、`Type &ref`。

- 命名空间闭合加注释：

  ```cpp
  } // namespace sample
  ```

---

## 11. 示例

```cpp
/**
 * @file person.h
 * @brief Declares a person model with controlled access.
 */

#ifndef SAMPLE_PERSON_H
#define SAMPLE_PERSON_H

#include <string>

namespace sample
{
    /**
     * @brief Stores basic person information.
     */
    class Person
    {
    public:
        /**
         * @brief Initializes the person.
         * @param[in] name Initial display name.
         * @return True when the name is valid.
         */
        bool initial(const std::string &name);

        /** @brief Sets the person name. */
        void name(const std::string &name);

        /** @brief Returns the person name. */
        const std::string &name() const;

    private:
        std::string m_name;
    };
} // namespace sample

#endif // SAMPLE_PERSON_H
```

```cpp
/**
 * @file person.cpp
 * @brief Implements Person initialization and name accessors.
 */

#include "cxx/logger.h"
#include "sample/person.h"

bool sample::Person::initial(const std::string &name)
{
    if (name.empty())
    {
        LOG_ERROR("initial the person failed. reason:empty name");
        return false;
    }

    this->name(name);

    return true;
}
```

---

## 12. 检查清单

提交代码前确认：

- [ ] 文件头使用英文 Doxygen 格式。
- [ ] 常量放 `module_def.h`、简单类型放 `module_types.h`、复杂类型单独建类文件。
- [ ] 包含保护、包含顺序和模板实现文件处理正确。
- [ ] 变量优先使用 `auto` 和统一初始化语法。
- [ ] 常量使用静态常量，不使用宏。
- [ ] 指针优先使用智能指针，所有权和借用关系明确。
- [ ] 类成员按类型分组，访问权限最小化，五法则处理完整。
- [ ] getter 和 setter 不使用 `get`、`set` 前缀。
- [ ] 函数参数按基础类型、对象类型、指针类型规则传递。
- [ ] `.cpp` 使用完全限定名平铺定义函数与成员，未使用 `namespace` 块。
- [ ] 文件内辅助函数使用普通全局函数，未添加 `static` 且未使用匿名命名空间。
- [ ] 容器清理时，用完不再需要、应当释放内存，应使用 `cxx::free`。
- [ ] 业务失败不使用异常；可能抛异常的库调用已捕获。
- [ ] 异常路径有日志，主体调用流程有必要的日志。
- [ ] 注释为英文 Doxygen，无翻译型或无效注释。
- [ ] 4 空格缩进，花括号、空行和行宽符合要求。
