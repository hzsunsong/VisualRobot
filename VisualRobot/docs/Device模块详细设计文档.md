# Device 模块详细设计说明书

> 项目：VisualRobot
> 文档类型：软件详细设计说明书（LLD）
> 读者：编码人员、代码评审人员、测试工程师

---

## 目录

1. 引言
2. 设计基线
3. 文件与目录结构
4. 公共基础定义（device_def.h）
5. 公共数据类型（device_types.h）
6. 能力基类（devicecapacity.h）
7. 设备核心契约（device.h）
8. 设备集合（deviceset.h）
9. 事件订阅能力（ievent_source.h）
10. 固件升级能力（ifirmware_updatable.h）
11. 诊断能力（idiagnosable.h）
12. 插件契约与装载（ideviceplugin.h、pluginhost.h）
13. 设备实现骨架（basedevice.h）
14. 设备插件开发模板
15. 线程模型与并发约定
16. 编码规范落地约定
17. 单元测试要点
18. 附录

---

## 1. 引言

### 1.1 编写目的

本文档给出 Device 模块的文件级、类级、函数级设计：每个文件的完整声明、每个类的成员构成、每个函数的参数与前置后置条件、关键流程的算法与伪代码、线程与并发约定、编码规范落地方式、单元测试要点。

本文档是编码的直接依据。

### 1.2 文档范围

本文档覆盖设备模块的完整实现设计。

本文档不覆盖以下内容：

- 需求条目与验收标准，由需求文档承载。
- 架构选型理由与权衡，由架构设计文档承载。
- 模块划分依据与需求到模块的映射，由概要设计文档承载。

### 1.3 读者与阅读路线

| 读者 | 建议阅读 |
| --- | --- |
| 编码人员 | 第 3 ~ 14 章 |
| 代码评审人员 | 第 4 ~ 13 章，第 15、16 章 |
| 测试工程师 | 第 7 章、第 17 章 |

---

## 2. 设计基线

### 2.1 上游依据

| 依据 | 提供的内容 |
| --- | --- |
| 需求规格说明书 | 功能与非功能需求、验收标准 |
| 架构设计说明书 | 分层结构、组件职责、技术决策 |
| 概要设计说明书 | 模块划分、模块接口、数据结构、错误处理 |
| 通信模块架构设计说明书 | 结果类型、标识类型、版本类型、端点类型、时间类型、能力描述类型 |
| C++ 编码规范 | 命名、注释、格式、错误处理、资源管理 |

### 2.2 复用约定

以下类型全部复用通信模块定义，设备模块不得重复定义：

| 复用类型 | 来源 |
| --- | --- |
| 结果类型与状态码枚举 | 通信模块类型头文件 |
| 能力标识类型（16 字节序列） | 通信模块基础定义头文件 |
| 能力版本类型 | 通信模块类型头文件 |
| 能力描述类型 | 通信模块类型头文件 |
| 时间点类型与时长类型 | 通信模块基础定义头文件 |
| 通道标识类型（`Io::Id`）与请求标识类型 | 通信模块基础定义头文件 |
| 推送回调类型（`Io::PushHandler`） | 通信模块基础定义头文件 |
| 连接端点类型及其子类 | 通信模块端点头文件 |

设备模块统一引用 `Io::Id`，不在 `Device` 命名空间内重复定义通道标识类型。设备模块通过 `IoLoop::open(Io::Id, Endpoint)` 与 `IoLoop::close(Io::Id)` 管理通道，通过 `onPush(Io::PushHandler)` 接收携带 `Io::Id` 的推送数据。`Io::Id → 设备对象` 的归属映射由设备实现骨架维护，通信模块不感知设备对象。

设备的传输类别由通信库插件声明：TCP、UDP、WebSocket、ICMP 等归入网络类，CAN、串口、USB 等归入各自独立的类别。设备插件负责按业务语义选择传输方式与 `Io::Id`，不按具体传输方式分支决定流控行为。

### 2.3 实现约束

| 约束 | 说明 |
| --- | --- |
| 语言标准 | C++17 |
| 界面框架 | 不得引入 |
| 异常 | 模块边界不得抛出，业务失败以结果类型表达 |
| 线程 | 明确标注每个方法的并发安全性 |
| 内存 | 拥有关系用智能指针，裸指针仅用于借用 |

---

## 3. 文件与目录结构

### 3.1 设备模块目录

```
VisualRobot/Device/
├── include/Device/
│   ├── device_def.h                    基础定义
│   ├── device_types.h                  数据类型
│   ├── devicecapacity.h                能力基类
│   ├── device.h                        设备核心契约
│   ├── deviceset.h                     设备集合
│   ├── ievent_source.h                 事件订阅能力
│   ├── ifirmware_updatable.h           固件升级能力
│   ├── idiagnosable.h                  诊断能力
│   ├── ideviceplugin.h                 插件契约
│   └── pluginhost.h                    插件装载
└── src/Device/
    └── pluginhost.cpp                  插件装载实现
```

### 3.2 设备基类库目录

```
VisualRobot/DeviceBase/
├── include/DeviceBase/
│   └── basedevice.h                    设备实现骨架
└── src/DeviceBase/
    └── basedevice.cpp                  骨架实现
```

### 3.3 文件职责

| 文件 | 内容 | 是否对外稳定 |
| --- | --- | --- |
| `device_def.h` | 类型别名、回调类型、常量、标识字面量解析 | 是 |
| `device_types.h` | 状态枚举、命令标识、命令请求、身份载荷、设备描述 | 是 |
| `devicecapacity.h` | 能力基类 | 是 |
| `device.h` | 设备核心契约、能力查询助手 | 是 |
| `deviceset.h` | 设备集合接口 | 是 |
| `ievent_source.h` | 事件能力 | 是 |
| `ifirmware_updatable.h` | 升级能力 | 是 |
| `idiagnosable.h` | 诊断能力 | 是 |
| `ideviceplugin.h` | 插件契约 | 是 |
| `pluginhost.h` | 插件装载 | 否 |
| `basedevice.h` | 设备骨架 | 否 |

---

## 4. 公共基础定义（device_def.h）

### 4.1 文件头

```cpp
/**
 * @file device_def.h
 * @brief Defines type aliases, function types, and constants of Device.
 */
```

### 4.2 包含与保护

```cpp
#ifndef DEVICE_DEVICE_DEF_H
#define DEVICE_DEVICE_DEF_H

#include <cstddef>
#include <cstdint>
#include <functional>
#include <string>
#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/io_types.h"

#endif // DEVICE_DEVICE_DEF_H
```

包含顺序遵循规范：标准库 → 项目其他头文件。禁止使用 `#pragma once`。

### 4.3 类型别名

| 别名 | 底层类型 | 来源 | 用途 |
| --- | --- | --- | --- |
| `Device::DeviceId` | `std::string` | 本模块定义 | 宿主侧设备逻辑键 |
| `Device::CallId` | 通信模块请求标识类型 | 复用 | 异步命令关联标识 |
| `Device::Iid` | 通信模块能力标识类型 | 复用 | 能力接口标识 |

### 4.4 回调类型

```cpp
    using IoCallback = std::function<void(CallId callId, const Io::Result &result,
                                          const cxx::byte_array &data)>;
```

| 参数 | 方向 | 说明 |
| --- | --- | --- |
| `callId` | 入 | 调用方在请求中给出的关联标识，原样回带 |
| `result` | 入 | 操作结果，含状态码与细节码 |
| `data` | 入 | 应答字节，长度可变，由调用方按协议反序列化 |

**前置条件**：回调不得抛出异常；若调用方实现中可能抛出，须在回调内部捕获。

### 4.5 常量

| 常量 | 类型 | 值 | 说明 |
| --- | --- | --- | --- |
| `COMMAND_DOMAIN_STANDARD` | `uint32_t` | 0 | 标准命令域，所有设备实现 |
| `COMMAND_DOMAIN_VENDOR` | `uint32_t` | 0x80000000 | 厂商命令域起始值 |
| `NO_TIMEOUT` | 时长类型 | 0 | 不设应用级时限，由插件决定超时策略 |
| `READ_IDENTITY` | `uint32_t` | 1 | 标准命令码：读设备身份 |
| `READ_STATE` | `uint32_t` | 2 | 标准命令码：读详细状态 |

### 4.6 标识字面量解析

```cpp
    /**
     * @brief Parses a UUID literal into an Iid.
     * @param[in] text The UUID string with optional hyphens.
     * @param[in] size Length of the string.
     * @return The parsed 16-byte identifier.
     */
    constexpr Iid operator"" _iid(const char *text, const size_t size)
    {
        Iid result{};
        size_t byteIndex{0};
        uint8_t highNibble{0};
        bool isHighNibble{true};

        for (size_t index{0}; index < size && byteIndex < result.size(); ++index)
        {
            const char character{text[index]};

            if ('-' == character)
            {
                continue;
            }

            uint8_t value{0};

            if (character >= '0' && character <= '9')
            {
                value = static_cast<uint8_t>(character - '0');
            }
            else if (character >= 'a' && character <= 'f')
            {
                value = static_cast<uint8_t>(character - 'a' + 10);
            }
            else if (character >= 'A' && character <= 'F')
            {
                value = static_cast<uint8_t>(character - 'A' + 10);
            }

            if (isHighNibble)
            {
                highNibble = value;
                isHighNibble = false;
            }
            else
            {
                result[byteIndex] = static_cast<cxx::byte>((highNibble << 4) | value);
                ++byteIndex;
                isHighNibble = true;
            }
        }

        return result;
    }
```

**算法**：逐字符扫描，跳过连字符，每两个十六进制字符组成一个字节。

**输入约束**：字符串长度不超过 36（标准标识形式）；奇数个有效字符时末尾半字节被忽略。

### 4.7 本文件的禁止项

- 不得在此定义状态码枚举、版本类型、能力描述类型、时间类型——全部复用。
- 不得引入界面框架头文件。

---

## 5. 公共数据类型（device_types.h）

### 5.1 状态枚举

```cpp
    /**
     * @brief Device state, following NAMUR NE107 semantics.
     */
    enum class DeviceState : uint32_t
    {
        Ready,
        Busy,
        CheckFunction,
        OffSpec,
        MaintenanceRequired,
        Unknown
    };
```

| 枚举值 | 含义 | 判定依据 |
| --- | --- | --- |
| `Ready` | 正常就绪，可接受命令 | 设备自检通过且空闲 |
| `Busy` | 正忙于其他操作 | 设备正在执行动作 |
| `CheckFunction` | 正在自检，暂不接受动作 | 自检进行中 |
| `OffSpec` | 超出规格或参数越界 | 运行参数异常 |
| `MaintenanceRequired` | 需要维护 | 设备自诊断提示维护 |
| `Unknown` | 状态未知 | 未连接或状态不可获取 |

**初值约定**：设备对象创建后状态为 `Unknown`。

### 5.2 命令标识结构

```cpp
    /**
     * @brief Identifies a command by domain and code.
     */
    struct CommandId
    {
        uint32_t domain{};
        uint32_t code{};
    };
```

| 成员 | 说明 |
| --- | --- |
| `domain` | 0 为标准域；大于等于 0x80000000 为厂商域 |
| `code` | 域内命令码，在域内唯一 |

**标识空间划分规则**

| 空间 | 归属 | 分配方式 |
| --- | --- | --- |
| 域 0 | 平台 | 标准命令码，发布后不变 |
| 域 1 ~ 0x7FFFFFFF | 平台预留 | 暂不使用 |
| 域 >= 0x80000000 | 厂商 | 各插件自行分配，域内唯一即可 |

### 5.3 命令请求结构

```cpp
    /**
     * @brief Describes a command submission.
     */
    struct IoRequest
    {
        CommandId command{};
        cxx::byte_array params;
        CallId callId{};
        Io::Duration timeout{NO_TIMEOUT};
    };
```

| 成员 | 说明 |
| --- | --- |
| `command` | 要执行的命令标识 |
| `params` | 按协议序列化后的参数字节；无参数时为空 |
| `callId` | 调用方给出的关联标识；0 表示不关心；异步回调中原样回带 |
| `timeout` | 应用级总时限；`NO_TIMEOUT` 表示由插件决定策略 |

### 5.4 身份载荷结构

```cpp
    /**
     * @brief Device-reported identity information.
     */
    struct DeviceInfo
    {
        std::string serialNumber;
        std::string model;
        std::string manufacturer;
        std::string firmwareVersion;
        std::string deviceName;
    };
```

| 成员 | 说明 | 不可用时的取值 |
| --- | --- | --- |
| `serialNumber` | 设备出厂序列号 | 空串 |
| `model` | 型号 | 空串 |
| `manufacturer` | 厂商 | 空串 |
| `firmwareVersion` | 当前固件版本 | 空串 |
| `deviceName` | 设备名称 | 空串 |

**约束**：字段为空表示设备未提供该信息，不得由宿主填充推测值。

### 5.5 身份载荷序列化

```cpp
    inline cxx::byte_stream &operator<<(cxx::byte_stream &out, const DeviceInfo &info)
    {
        const auto serial{cxx::basic_string_stream<char>{info.serialNumber}};
        const auto modelName{cxx::basic_string_stream<char>{info.model}};
        const auto maker{cxx::basic_string_stream<char>{info.manufacturer}};
        const auto firmware{cxx::basic_string_stream<char>{info.firmwareVersion}};
        const auto name{cxx::basic_string_stream<char>{info.deviceName}};

        return out << serial << modelName << maker << firmware << name;
    }

    inline cxx::byte_stream &operator>>(cxx::byte_stream &in, DeviceInfo &info)
    {
        cxx::basic_string_stream<char> serial;
        cxx::basic_string_stream<char> modelName;
        cxx::basic_string_stream<char> maker;
        cxx::basic_string_stream<char> firmware;
        cxx::basic_string_stream<char> name;

        in >> serial >> modelName >> maker >> firmware >> name;

        if (in)
        {
            info.serialNumber = serial.str();
            info.model = modelName.str();
            info.manufacturer = maker.str();
            info.firmwareVersion = firmware.str();
            info.deviceName = name.str();
        }

        return in;
    }
```

**序列化顺序**：序列号、型号、厂商、固件版本、设备名称。顺序一经发布不得变更。

**失败处理**：读取失败时流标志置位，输出参数保持原值不被修改。

### 5.6 设备描述结构

```cpp
    /**
     * @brief Host-side descriptor of an available device.
     */
    struct DeviceDescriptor
    {
        DeviceId id;
        std::string displayName;
    };
```

| 成员 | 说明 |
| --- | --- |
| `id` | 宿主侧逻辑标识，进程内唯一 |
| `displayName` | 界面展示名称，由配置提供 |

---

## 6. 能力基类（devicecapacity.h）

```cpp
/**
 * @file devicecapacity.h
 * @brief Declares the base class of all device capacities.
 */

#ifndef DEVICE_DEVICECAPACITY_H
#define DEVICE_DEVICECAPACITY_H

#include "cxx/cxx_def.h"

namespace Device
{
    /**
     * @brief Base class of all device capacity interfaces.
     */
    class DeviceCapacity
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(DeviceCapacity);
    };
} // namespace Device

#endif // DEVICE_DEVICECAPACITY_H
```

**设计要点**

| 要点 | 说明 |
| --- | --- |
| 虚析构 | 通过项目统一宏表达，保证经基类指针删除安全 |
| 禁用拷贝与移动 | 能力对象含运行状态，复制会导致状态分裂 |
| 单一职责 | 本类只承担"能力共同父类型"角色，不含任何操作 |

**扩展要求**：所有能力接口必须继承本类，否则能力查询接口无法返回类型化指针。

---

## 7. 设备核心契约（device.h）

### 7.1 类定义

```cpp
/**
 * @file device.h
 * @brief Declares the frozen Device base interface.
 */

#ifndef DEVICE_DEVICE_H
#define DEVICE_DEVICE_H

#include <vector>
#include "cxx/cxx_def.h"
#include "device/devicecapacity.h"
#include "device/device_def.h"
#include "device/device_types.h"
#include "io/endpoint.h"
#include "io/io_types.h"

namespace Device
{
    /**
     * @brief The frozen base interface implemented by every device.
     */
    class Device
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(Device);

        virtual DeviceId id() const = 0;

        virtual Io::Result open(const Io::Endpoint &endpoint) = 0;

        virtual Io::Result close() = 0;

        virtual DeviceState state() const = 0;

        virtual const std::vector<Io::CapabilityInfo> &capabilities() const = 0;

        virtual DeviceCapacity *queryInterface(const Iid &iid) = 0;

        virtual const DeviceCapacity *queryInterface(const Iid &iid) const = 0;

        virtual Io::Result ioctrl(const IoRequest &request, cxx::byte_array &result,
                                  IoCallback completion = nullptr) = 0;
    };
} // namespace Device

#endif // DEVICE_DEVICE_H
```

### 7.2 方法设计表

| 方法 | 参数 | 返回 | 前置条件 | 后置条件 | 并发安全性 |
| --- | --- | --- | --- | --- | --- |
| `id` | 无 | 逻辑标识 | 无 | 返回值恒定 | 可并发调用 |
| `open` | 端点引用 | 结果 | 设备未打开 | 成功时设备已建立连接 | 不可与其他写操作并发 |
| `close` | 无 | 结果 | 设备已打开 | 成功时连接已释放 | 不可与其他写操作并发 |
| `state` | 无 | 状态枚举 | 无 | 返回本地缓存值 | 可并发调用 |
| `capabilities` | 无 | 能力描述列表常量引用 | 无 | 返回值在设备生命周期内有效 | 可并发调用 |
| `queryInterface` | 能力标识 | 能力指针 | 无 | 未实现时返回空 | 可并发调用 |
| `ioctrl` | 请求、结果字节、回调 | 结果 | 设备已打开 | 同步时结果写入出参；异步时回调被触发 | 同一设备的写命令不可并发 |

### 7.3 各方法实现约定

**`id`**

- 返回宿主分配的逻辑标识。
- 实现方在构造时保存该标识，此后不再变更。

**`open`**

- 校验端点类型是否为该设备支持的传输方式；不匹配时返回 `InvalidArgument` 并在说明中指明原因。
- 校验设备是否已打开；已打开时返回 `Busy`。
- 建立连接失败时返回对应状态，且设备保持未打开状态。
- 成功时更新本地状态为 `Ready`。

**`close`**

- 设备未打开时返回 `InvalidArgument`。
- 释放连接资源；释放失败时返回对应状态，但不再保持打开状态。

**`state`**

- 返回本地缓存的状态，不产生通信。
- 未连接时返回 `Unknown`。

**`capabilities`**

- 返回本设备实现的能力描述列表。
- 列表只含真正实现的能力；每项含标识、版本、家族名。

**`queryInterface`**

- 在能力表中按标识查找。
- 命中则返回对应能力对象的基类指针；未命中返回空指针。
- 非 const 重载返回可写指针，const 重载返回只读指针。

**`ioctrl`**

- 设备未打开时返回 `Disconnected`。
- 命令标识的域为厂商域且命令码未实现时返回 `NotSupported`。
- 域为标准域时按标准命令路由：`READ_IDENTITY` 读取身份载荷并写入出参；`READ_STATE` 读取详细状态并写入出参；其余标准码返回 `NotSupported`。
- 提供回调时为异步：提交成功仅表示请求被接受，结果经回调交付；回调中携带的关联标识与请求中的一致。
- 未提供回调时为同步：等待应答后返回结果，应答字节写入出参。

### 7.4 能力查询助手

```cpp
    /**
     * @brief Gets a typed capacity interface from a device.
     * @tparam T The capacity type, which must derive from DeviceCapacity and declare IID.
     * @param[in,out] device The target device.
     * @return The typed pointer, or nullptr when unsupported.
     */
    template <typename T>
    T *queryInterface(Device *device)
    {
        return static_cast<T *>(device->queryInterface(T::IID));
    }

    /**
     * @brief Gets a typed constant capacity interface from a device.
     * @tparam T The capacity type, which must derive from DeviceCapacity and declare IID.
     * @param[in] device The target device.
     * @return The typed pointer, or nullptr when unsupported.
     */
    template <typename T>
    const T *queryInterface(const Device *device)
    {
        return static_cast<const T *>(device->queryInterface(T::IID));
    }
```

**前置条件**：`device` 不得为空指针。

**使用约束**：能力类型必须继承能力基类并声明标识常量，否则转型不安全。

---

## 8. 设备集合（deviceset.h）

```cpp
/**
 * @file deviceset.h
 * @brief Declares the device lookup and creation interface.
 */

#ifndef DEVICE_DEVICESET_H
#define DEVICE_DEVICESET_H

#include <vector>
#include "cxx/cxx_def.h"
#include "device/device.h"
#include "device/device_types.h"
#include "io/io_types.h"

namespace Device
{
    /**
     * @brief Enumerates and creates devices, owning all created objects.
     */
    class DeviceSet
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(DeviceSet);

        virtual Io::Result enumerate(std::vector<DeviceDescriptor> &descriptors) = 0;

        virtual Device *device(const DeviceId &id) = 0;
    };
} // namespace Device

#endif // DEVICE_DEVICESET_H
```

### 8.1 方法设计表

| 方法 | 参数 | 返回 | 前置条件 | 后置条件 |
| --- | --- | --- | --- | --- |
| `enumerate` | 出参：描述列表 | 结果 | 无 | 成功时出参含全部可用设备；无设备时出参为空且成功 |
| `device` | 入参：逻辑标识 | 设备指针 | 无 | 标识不存在时返回空；存在时返回的对象由本集合持有 |

### 8.2 实现约定

**`enumerate`**

- 遍历内部设备记录，填充逻辑标识与展示名称。
- 不创建设备对象，仅列举。
- 无可用设备不是错误。

**`device`**

- 按逻辑标识查找；未命中则创建并登记。
- 创建失败时返回空指针。
- 返回的对象由本集合持有，调用方不得释放。
- 集合释放前必须确保全部设备已关闭。

---

## 9. 事件订阅能力（ievent_source.h）

### 9.1 数据结构

```cpp
    using SubscriptionId = uint64_t;

    /**
     * @brief One device event.
     */
    struct Event
    {
        std::string topic;
        cxx::byte_array payload;
        uint64_t sequence{};
        Io::TimePoint timestamp{};
    };

    using EventCallback = std::function<void(const Event &event)>;
```

| 成员 | 说明 |
| --- | --- |
| `topic` | 事件主题，如 `firmware.progress`、`state.changed` |
| `payload` | 按主题约定序列化的数据字节 |
| `sequence` | 单调递增序号，从 1 开始 |
| `timestamp` | 事件产生时刻，使用稳定时钟 |

### 9.2 接口定义

```cpp
    /**
     * @brief Event subscription capacity.
     */
    class IEventSource : public DeviceCapacity
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IEventSource);

        static constexpr auto IID{"11111111-2222-3333-4444-555555555555"_iid};
        static constexpr Io::Version CURRENT_VERSION{1, 0, 0, 0};

        virtual SubscriptionId subscribe(const std::string &topicFilter,
                                         EventCallback callback) = 0;

        virtual Io::Result unsubscribe(SubscriptionId subscriptionId) = 0;
    };
```

### 9.3 方法设计表

| 方法 | 参数 | 返回 | 前置条件 | 后置条件 | 并发安全性 |
| --- | --- | --- | --- | --- | --- |
| `subscribe` | 主题过滤串、回调 | 订阅标识 | 回调非空 | 成功后事件将投递给该回调 | 线程安全 |
| `unsubscribe` | 订阅标识 | 结果 | 无 | 标识不存在时返回 `InvalidArgument`；成功后不再投递 | 线程安全 |

### 9.4 主题匹配算法

```cpp
    /**
     * @brief Checks whether a topic matches a subscription filter.
     * @param[in] filter The subscription filter; a trailing '*' matches any suffix.
     * @param[in] topic The event topic.
     * @return True when the topic matches the filter.
     */
    inline bool matchesTopic(const std::string &filter, const std::string &topic)
    {
        if (!filter.empty() && '*' == filter.back())
        {
            const auto prefix{filter.substr(0, filter.size() - 1)};
            return 0 == topic.compare(0, prefix.size(), prefix);
        }

        return filter == topic;
    }
```

**匹配规则**

| 过滤串 | 匹配范围 |
| --- | --- |
| `firmware.progress` | 仅该主题 |
| `firmware.*` | 以 `firmware.` 开头的主题 |
| `*` | 全部主题 |

**前缀匹配的实现要点**：`compare` 的第三参数为前缀长度，若主题长度小于前缀长度则比较失败，不会越界。

### 9.5 订阅表实现约定

设备实现内部维护订阅表，结构为：订阅标识到「主题过滤串 + 回调」的记录。

| 操作 | 处理 |
| --- | --- |
| 订阅 | 加锁；分配递增的订阅标识；插入记录；解锁 |
| 退订 | 加锁；查找并移除；解锁 |
| 投递 | 加锁复制匹配记录到临时列表；解锁；在分发线程中依次调用各记录的回调 |

**回调串行调用的语义**：各订阅回调在同一分发线程中依次调用，因此单个订阅方处理缓慢会延迟其后订阅回调的执行，但不会阻塞设备侧的字节接收处理。

**回调中退订的处理**：投递时先复制记录列表再遍历，回调中退订只影响下一次投递，当前投递不受影响。

**回调异常处理**：回调内部抛出的异常必须在投递点捕获并记录日志，不得传播到通信模块的处理线程。

---

## 10. 固件升级能力（ifirmware_updatable.h）

### 10.1 阶段枚举与组件结构

```cpp
    enum class FirmwareState : uint32_t
    {
        Idle,
        Downloading,
        Ready,
        Installing,
        Verifying,
        Rebooting,
        Completed,
        Failed
    };

    /**
     * @brief One updatable firmware component.
     */
    struct FirmwareComponent
    {
        std::string id;
        std::string currentVersion;
        std::string pendingVersion;
        std::string fallbackVersion;
        FirmwareState state{FirmwareState::Idle};
    };
```

| 成员 | 说明 |
| --- | --- |
| `id` | 组件标识，同一设备内唯一 |
| `currentVersion` | 当前运行版本 |
| `pendingVersion` | 待升级版本 |
| `fallbackVersion` | 可回退版本；不支持回退时为空串 |
| `state` | 该组件当前阶段，初值为空闲 |

### 10.2 接口定义

```cpp
    /**
     * @brief Firmware update capacity.
     */
    class IFirmwareUpdatable : public DeviceCapacity
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IFirmwareUpdatable);

        static constexpr auto IID{"22222222-3333-4444-5555-666666666666"_iid};
        static constexpr Io::Version CURRENT_VERSION{1, 0, 0, 0};

        virtual Io::Result listComponents(std::vector<FirmwareComponent> &components) = 0;

        virtual Io::Result transfer(const std::string &componentId,
                                    const cxx::byte_array &image,
                                    IoCallback progress) = 0;

        virtual Io::Result install(const std::string &componentId, uint32_t options) = 0;

        virtual Io::Result confirm(const std::string &componentId) = 0;

        virtual Io::Result rollback(const std::string &componentId) = 0;

        virtual Io::Result cancel(const std::string &componentId) = 0;
    };
```

### 10.3 安装选项

以位标志表达安装策略：

| 位 | 名称 | 含义 |
| --- | --- | --- |
| 0 | 直接装载 | 传输过程中即完成安装 |
| 1 | 缓存装载 | 传输与安装分离，传输完成后另行安装 |
| 2 | 分区切换装载 | 写入备用分区，重启后切换 |

**扩展规则**：新增策略只追加位标志，不改变已有位含义。

### 10.4 方法设计表

| 方法 | 前置条件 | 后置条件 | 说明 |
| --- | --- | --- | --- |
| `listComponents` | 无 | 出参含全部可升级组件 | 组件当前版本与身份命令的固件版本来自同一数据源 |
| `transfer` | 组件存在；阶段为空闲或下载中 | 成功后阶段为就绪 | 进度经回调上报 |
| `install` | 组件存在；阶段为就绪 | 成功后进入校验阶段 | 按选项执行装载策略 |
| `confirm` | 组件存在；阶段为重启中或已完成 | 成功后阶段为完成 | 分区切换装载时确认结果 |
| `rollback` | 组件存在；阶段为完成或失败 | 成功后阶段为空闲 | 回退到可回退版本 |
| `cancel` | 组件存在；阶段为下载中或就绪 | 成功后阶段为空闲 | 中止当前升级 |

### 10.5 阶段迁移约束

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Downloading: transfer
    Downloading --> Ready: transfer 完成
    Downloading --> Failed: 传输失败
    Ready --> Installing: install
    Ready --> Idle: cancel
    Installing --> Verifying: 安装完成
    Installing --> Failed: 安装失败
    Verifying --> Rebooting: 校验通过需重启
    Verifying --> Completed: 校验通过无需重启
    Verifying --> Failed: 校验失败
    Rebooting --> Completed: confirm
    Rebooting --> Failed: 确认超时
    Completed --> Idle: rollback
    Failed --> Idle: rollback
```

**非法迁移的处理**：返回 `InvalidArgument`，并记录当前阶段与目标操作。

### 10.6 进度上报

进度通过两条途径上报，调用方任选其一或并用：

| 途径 | 内容 | 适用场景 |
| --- | --- | --- |
| 传输回调 | 回调参数携带结果与进度数据字节 | 单点关注传输进度 |
| 事件订阅 | 主题 `firmware.progress`，载荷为进度数据字节 | 多方关注、跨界面显示 |

两条途径的数据格式必须一致。

---

## 11. 诊断能力（idiagnosable.h）

```cpp
/**
 * @file idiagnosable.h
 * @brief Declares the diagnostic capacity.
 */

#ifndef DEVICE_IDIAGNOSABLE_H
#define DEVICE_IDIAGNOSABLE_H

#include <cstdint>
#include <vector>
#include "cxx/byte_stream.h"
#include "cxx/cxx_def.h"
#include "device/devicecapacity.h"
#include "device/device_def.h"
#include "io/io_types.h"

namespace Device
{
    /**
     * @brief Diagnostic capacity.
     */
    class IDiagnosable : public DeviceCapacity
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IDiagnosable);

        static constexpr auto IID{"33333333-4444-5555-6666-777777777777"_iid};
        static constexpr Io::Version CURRENT_VERSION{1, 0, 0, 0};

        virtual Io::Result selfTest(uint32_t depth, cxx::byte_array &report) = 0;

        virtual Io::Result readLog(Io::TimePoint since, std::vector<cxx::byte_array> &entries) = 0;
    };
} // namespace Device

#endif // DEVICE_IDIAGNOSABLE_H
```

### 11.1 方法设计表

| 方法 | 参数 | 返回 | 前置条件 | 后置条件 |
| --- | --- | --- | --- | --- |
| `selfTest` | 深度，出参报告字节 | 结果 | 设备已打开 | 成功时出参含按深度裁剪的自检结果 |
| `readLog` | 时间点，出参条目列表 | 结果 | 设备已打开 | 成功时出参含该时间点之后的全部日志条目 |

### 11.2 实现约定

**`selfTest`**

- 深度值越大检查项越全；具体档位由插件定义并在随附说明中列出。
- 报告按协议约定序列化，调用方负责解析。
- 自检耗时较长时，插件应把自检实现为一条异步命令，通过命令通道执行，并在完成后通过事件上报结果；能力接口用于承载同步的自检入口。

**`readLog`**

- 仅返回时间戳晚于给定时间点的条目。
- 条目按时间升序排列。
- 单次返回条数与单条长度受设备能力限制，超限时按设备返回的实际条数给出。

---

## 12. 插件契约与装载

### 12.1 插件契约（ideviceplugin.h）

```cpp
/**
 * @file ideviceplugin.h
 * @brief Declares the device plugin contract.
 */

#ifndef DEVICE_IDEVICEPLUGIN_H
#define DEVICE_IDEVICEPLUGIN_H

#include <string>
#include "cxx/cxx_def.h"
#include "device/deviceset.h"
#include "io/io_types.h"

namespace Device
{
    /**
     * @brief Device plugin contract.
     */
    class IDevicePlugin
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IDevicePlugin);

        virtual std::string id() const = 0;
        virtual Io::Result initial() = 0;
        virtual DeviceSet *deviceSet() = 0;
        virtual Io::Result cleanup() = 0;
    };

    PLUMA_PROVIDER_HEADER(IDevicePlugin)
} // namespace Device

#endif // DEVICE_IDEVICEPLUGIN_H
```

### 12.2 插件方法设计表

| 方法 | 返回 | 说明 |
| --- | --- | --- |
| `id` | 字符串 | 插件类型标识，进程内唯一 |
| `initial` | 结果 | 初始化；失败时不进入清理流程 |
| `deviceSet` | 设备集合指针 | 提供本插件的设备集合；由插件持有其生命周期 |
| `cleanup` | 结果 | 清理；调用时设备均已关闭 |

### 12.3 插件装载（pluginhost.h）

```cpp
/**
 * @file pluginhost.h
 * @brief Declares the device plugin loading host.
 */

#ifndef DEVICE_PLUGINHOST_H
#define DEVICE_PLUGINHOST_H

#include <map>
#include <memory>
#include <string>
#include <vector>
#include "Pluma/Pluma.hpp"
#include "cxx/cxx_def.h"
#include "device/deviceset.h"
#include "device/ideviceplugin.h"
#include "io/endpoint.h"
#include "io/io_types.h"

namespace Device
{
    /**
     * @brief Loads device plugins and manages their device sets.
     */
    class PluginHost
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(PluginHost);

        /**
         * @brief Loads all device plugins found in the plugin directory.
         * @return The identifiers of the successfully loaded plugins.
         */
        std::vector<std::string> loadPlugin();

        /**
         * @brief Gets a device from a plugin and opens it.
         * @param[in] pluginId The plugin identifier.
         * @param[in] deviceId The host-side logical key.
         * @param[in] endpoint The connection endpoint.
         * @return The operation result.
         */
        Io::Result openDevice(const std::string &pluginId, const DeviceId &deviceId,
                              const Io::Endpoint &endpoint);

        /**
         * @brief Cleans up and unloads all plugins.
         */
        void cleanupPlugin();

    private:
        std::unique_ptr<pluma::Pluma> m_pluginHost{new(std::nothrow) pluma::Pluma};
        std::map<std::string, IDevicePlugin *> m_plugins;
        std::map<std::string, DeviceSet *> m_deviceSets;
    };
} // namespace Device

#endif // DEVICE_PLUGINHOST_H
```

### 12.4 装载流程

```mermaid
flowchart TD
    A["扫描插件目录"] --> B["逐个加载动态库"]
    B --> C["取得提供方"]
    C --> D{"标识非空且未重复?"}
    D -->|"否"| E["拒绝注册并记录日志"]
    D -->|"是"| F["调用初始化"]
    F --> G{"初始化成功?"}
    G -->|"否"| H["调用清理并记录日志"]
    G -->|"是"| I["取得设备集合"]
    I --> J["登记插件与设备集合"]
    J --> K["下一个插件"]
```

### 12.5 加载规则表

| 规则 | 处理 |
| --- | --- |
| 目录约定 | 插件目录以相对路径表达，程序可在任意工作目录下运行 |
| 标识为空 | 拒绝注册，记录日志 |
| 标识重复 | 拒绝后注册者，记录日志，先注册者保留 |
| 初始化失败 | 调用清理，记录日志，不进入登记流程 |
| 卸载顺序 | 清理插件 → 释放插件对象 → 卸载动态库 |

### 12.6 打开设备流程

```mermaid
flowchart TD
    A["按插件标识查设备集合"] --> B{"找到?"}
    B -->|"否"| C["返回失败"]
    B -->|"是"| D["按逻辑标识取设备"]
    D --> E{"取到?"}
    E -->|"否"| C
    E -->|"是"| F["调用设备打开"]
    F --> G["返回结果"]
```

---

## 13. 设备实现骨架（basedevice.h）

### 13.1 骨架职责

为设备插件提供通用组织结构，插件只需实现与协议相关的部分。

### 13.2 骨架定义

```cpp
/**
 * @file basedevice.h
 * @brief Declares the reusable base implementation for devices.
 */

#ifndef DEVICEBASE_BASEDEVICE_H
#define DEVICEBASE_BASEDEVICE_H

#include <map>
#include <string>
#include <vector>
#include "cxx/cxx_def.h"
#include "device/device.h"
#include "device/device_types.h"
#include "io/endpoint.h"
#include "io/ioloop.h"
#include "io/io_types.h"

namespace DeviceBase
{
    /**
     * @brief Provides common state, capability registry, command routing, and channel ownership.
     */
    class BaseDevice : public Device::Device
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(BaseDevice);

        BaseDevice(const Device::DeviceId &deviceId, Io::IoLoop *loop)
            : m_id{deviceId}
            , m_loop{loop}
        {
        }

        Device::DeviceId id() const override
        {
            return m_id;
        }

        Device::DeviceState state() const override
        {
            return m_state;
        }

        const std::vector<Io::CapabilityInfo> &capabilities() const override
        {
            return m_capabilities;
        }

        Device::DeviceCapacity *queryInterface(const Device::Iid &iid) override;

        const Device::DeviceCapacity *queryInterface(const Device::Iid &iid) const override;

    protected:
        /**
         * @brief Registers a capability descriptor and its accessor.
         */
        void addCapability(const Io::CapabilityInfo &info, Device::DeviceCapacity *capacity);

        /**
         * @brief Sets the cached device state.
         */
        void state(const Device::DeviceState value)
        {
            m_state = value;
        }

        /**
         * @brief Routes a standard command to its handler.
         */
        Io::Result routeStandard(const Device::CommandId &command,
                                 cxx::byte_array &result);

        /**
         * @brief Opens a channel and binds Io::Id to this device object.
         */
        Io::Result openChannel(Io::Id channelId, const Io::Endpoint &endpoint);

        /**
         * @brief Closes a channel and removes its ownership binding.
         */
        Io::Result closeChannel(Io::Id channelId);

        /**
         * @brief Handles pushed bytes from the given channel.
         */
        void handlePush(Io::Id channelId, const cxx::byte_array &data);

    private:
        Device::DeviceId m_id;
        Device::DeviceState m_state{Device::DeviceState::Unknown};
        std::vector<Io::CapabilityInfo> m_capabilities;
        std::map<Device::Iid, Device::DeviceCapacity *> m_capabilityMap;
        Io::IoLoop *m_loop{nullptr};
        std::map<Io::Id, BaseDevice *> m_channelOwners;
    };
} // namespace DeviceBase

#endif // DEVICEBASE_BASEDEVICE_H
```

### 13.3 成员表

| 成员 | 类型 | 初值 | 说明 |
| --- | --- | --- | --- |
| `m_id` | 逻辑标识 | 构造入参 | 宿主侧分配的键 |
| `m_state` | 状态枚举 | 未知 | 本地缓存的基础状态 |
| `m_capabilities` | 能力描述列表 | 空 | 对外暴露的能力清单 |
| `m_capabilityMap` | 标识到能力指针的映射 | 空 | 能力查询的查找表 |
| `m_loop` | `Io::IoLoop *` | 构造入参 | 通信模块主循环，借用 |
| `m_channelOwners` | `std::map<Io::Id, BaseDevice *>` | 空 | 通道归属表，键为 `Io::Id`，值为所属设备对象 |

### 13.4 能力注册与查询

```cpp
    void BaseDevice::addCapacity(const Io::CapabilityInfo &info,
                                 Device::DeviceCapacity *capacity)
    {
        m_capabilities.push_back(info);
        m_capabilityMap[info.iid] = capacity;
    }

    Device::DeviceCapacity *BaseDevice::queryInterface(const Device::Iid &iid)
    {
        const auto found{m_capabilityMap.find(iid)};

        if (found == m_capabilityMap.end())
        {
            return nullptr;
        }

        return found->second;
    }
```

**说明**：能力对象由设备实现持有，其生命周期与设备一致；能力表不负责释放能力对象。

### 13.5 通道归属与事件分发

一个设备可持有一个或多个 `Io::Id`。打开时逐一建立通道并登记归属，关闭时逐一释放：

```cpp
    Io::Result BaseDevice::openChannel(Io::Id channelId, const Io::Endpoint &endpoint)
    {
        if (nullptr == m_loop)
        {
            return Io::Result{Io::Status::InvalidArgument};
        }

        Io::Result result = m_loop->open(channelId, endpoint);
        if (result)
        {
            m_channelOwners[channelId] = this;
        }
        return result;
    }

    Io::Result BaseDevice::closeChannel(Io::Id channelId)
    {
        m_channelOwners.erase(channelId);
        if (nullptr == m_loop)
        {
            return Io::Result{Io::Status::InvalidArgument};
        }
        return m_loop->close(channelId);
    }
```

推送回调携带 `Io::Id`，设备实现据此定位设备对象并解析事件：

```cpp
    // 归属表由设备集合维护，键为 Io::Id，值为设备对象
    std::map<Io::Id, BaseDevice *> channelOwners;

    loop.onPush([&channelOwners](Io::Id channelId, const cxx::byte_array &data) {
        auto found = channelOwners.find(channelId);
        if (channelOwners.end() == found)
        {
            return;
        }
        found->second->handlePush(channelId, data);
    });
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| 设备打开失败 | 清除已分配的 `Io::Id` 与归属表项，设备保持未打开状态 |
| 关闭一条通道 | 只移除该 `Io::Id` 的表项，其它通道不受影响 |
| 推送的 `Io::Id` 不在归属表 | 丢弃该推送，不交给任何设备对象 |
| 多通道设备 | 控制通道与数据通道各自分配 `Io::Id`，各自登记归属，按 `Io::Id` 分别解析 |

### 13.6 骨架不得承担的内容

| 内容 | 原因 |
| --- | --- |
| 厂商协议解析 | 属于具体设备差异 |
| 字节收发 | 属于通信模块职责 |
| 通信模块内部调度 | 属于通信模块职责，由 `Io::IoLoop` 承担 |
| 设备特有命令 | 属于具体设备差异 |
| 界面呈现 | 不属于设备层职责 |

---

## 14. 设备插件开发模板

### 14.1 开发步骤

| 步骤 | 产出 | 检查点 |
| --- | --- | --- |
| 一 | 确定插件类型标识 | 进程内唯一 |
| 二 | 建立插件工程与连接器 | 遵循插件框架的提供方与连接器写法 |
| 三 | 实现设备集合 | 枚举、按标识创建、持有所有权 |
| 四 | 实现设备骨架派生类 | 实现核心契约的全部方法 |
| 五 | 分配厂商命令码 | 在厂商域内唯一 |
| 六 | 定义领域能力 | 继承能力基类、声明标识与版本 |
| 七 | 注册能力 | 加入能力表并实现按标识查询 |
| 八 | 构建与部署 | 产物放入插件目录的设备子目录 |

### 14.2 领域能力定义模板

```cpp
/**
 * @file iprintable.h
 * @brief Declares the printing capacity.
 */

#ifndef XXX_IPRINTABLE_H
#define XXX_IPRINTABLE_H

#include "cxx/cxx_def.h"
#include "device/devicecapacity.h"
#include "device/device_def.h"
#include "io/io_types.h"

namespace Xxx
{
    /**
     * @brief Printing capacity of the printer device.
     */
    class IPrintable : public Device::DeviceCapacity
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IPrintable);

        static constexpr auto IID{"44444444-5555-6666-7777-888888888888"_iid};
        static constexpr Io::Version CURRENT_VERSION{1, 0, 0, 0};

        virtual Io::Result print(const cxx::byte_array &job) = 0;

        virtual Io::Result printState(cxx::byte_array &state) = 0;
    };
} // namespace Xxx

#endif // XXX_IPRINTABLE_H
```

### 14.3 能力查询实现模板

```cpp
    Device::DeviceCapacity *XxxDevice::queryInterface(const Device::Iid &iid)
    {
        if (iid == Xxx::IPrintable::IID)
        {
            return static_cast<Xxx::IPrintable *>(this);
        }

        return m_base.queryInterface(iid);
    }
```

**要点**：本类自身实现的能力优先返回；其余交给骨架的能力表。

### 14.4 标准命令实现模板

```cpp
    Io::Result XxxDevice::routeStandard(const Device::CommandId &command,
                                         cxx::byte_array &result)
    {
        if (Device::READ_IDENTITY == command.code)
        {
            const Device::DeviceInfo info{readIdentity()};
            cxx::byte_stream stream{result};
            stream << info;
            return stream ? Io::Result{} : Io::Result{Io::Status::IoError, 0, "encode identity failed"};
        }

        if (Device::READ_STATE == command.code)
        {
            result = readDetailedState();
            return Io::Result{};
        }

        return Io::Result{Io::Status::NotSupported, 0, "unknown standard command"};
    }
```

### 14.5 标识与版本分配台账

| 类型 | 分配规则 |
| --- | --- |
| 能力标识 | 全局唯一 UUID；一经分配不回收；同族能力的不同版本使用不同标识但共享家族名 |
| 家族名 | 点分的小写英文名，标识一条能力线；一经发布不更名 |
| 厂商命令码 | 在厂商域内唯一；同一语义在不同厂商间不要求一致 |
| 插件标识 | 进程内唯一；建议使用插件名 |

---

## 15. 线程模型与并发约定

### 15.1 线程角色

| 线程 | 职责 | 涉及的本模块组件 |
| --- | --- | --- |
| 宿主线程 | 调用设备方法、发起命令 | 全部对外接口 |
| 通信处理线程 | 接收应答与主动上报，触发完成回调与事件回调 | 事件订阅、升级进度回调 |
| 插件装载线程 | 装载与卸载插件 | 插件装载 |

### 15.2 并发安全性汇总

| 接口 | 安全性 | 约束 |
| --- | --- | --- |
| `id` | 可并发 | 无 |
| `state` | 可并发 | 返回本地缓存 |
| `capabilities` | 可并发 | 返回值在设备生命周期内有效 |
| `queryInterface` | 可并发 | 能力表在设备创建后不再变更 |
| `open` / `close` | 不可并发 | 与其他写操作互斥 |
| `ioctrl`（写命令） | 不可并发 | 同一设备的写命令需串行化 |
| `ioctrl`（读命令） | 可并发 | 读命令之间无共享可变状态 |
| `subscribe` / `unsubscribe` | 线程安全 | 订阅表加锁保护 |
| 事件回调 | 通信处理线程 | 回调内不得阻塞；退订安全 |
| 升级进度回调 | 通信处理线程 | 同上 |

### 15.3 回调使用约束

| 约束 | 说明 |
| --- | --- |
| 不得阻塞 | 回调中执行耗时操作会拖慢通信处理线程 |
| 不得释放宿主对象 | 回调执行期间宿主对象可能仍被引用 |
| 异常自捕获 | 回调抛出的异常必须在投递点捕获 |
| 退订安全 | 回调中退订只影响后续投递 |

---

## 16. 编码规范落地约定

### 16.1 文件级约定

| 约定 | 要求 |
| --- | --- |
| 文件头 | 英文文档注释，含文件名与一句话职责 |
| 包含保护 | 宏形式，格式为「模块名_文件名_扩展名」，禁止 `#pragma once` |
| 保护结束 | `#endif` 后写注释 |
| 包含顺序 | 标准库 → 第三方 → 项目其他头文件 → 自身头文件 |
| 模板实现 | 放在头文件或独立模板实现文件中 |
| 文件末尾 | 保留一个换行，行尾无空格 |

### 16.2 命名约定

| 对象 | 规则 | 本模块示例 |
| --- | --- | --- |
| 命名空间 | PascalCase | `Device`、`DeviceBase` |
| 类与类型 | PascalCase | `DeviceSet`、`DeviceCapacity` |
| 函数与方法 | lowerCamelCase | `queryInterface` |
| 变量与参数 | lowerCamelCase | `deviceId`、`completion` |
| 成员变量 | `m_` 前缀 + lowerCamelCase | `m_capabilityMap` |
| 常量 | UPPER_SNAKE_CASE | `READ_IDENTITY` |
| 枚举 | PascalCase | `DeviceState` |
| 枚举值 | PascalCase | `MaintenanceRequired` |
| 文件名 | 全小写 | `device_def.h` |

### 16.3 声明与实现约定

| 约定 | 要求 |
| --- | --- |
| 基础类型传值 | 整型、枚举、布尔按值传 |
| 对象类型传常量引用 | 只读对象用 `const T &` |
| 需要修改用引用 | `T &` |
| 指针类型 | 只读指针用 `const T *` |
| 指针书写 | `Type *ptr`、`Type &ref` |
| 局部变量 | 优先 `auto` 加统一初始化 |
| 成员初始化 | 构造时统一初始化列表 |
| 实现文件 | 用完全限定名平铺定义，不使用命名空间块 |
| 辅助函数 | 普通全局函数，不加 `static`，不用匿名命名空间 |

### 16.4 资源与错误约定

| 约定 | 要求 |
| --- | --- |
| 动态分配 | 优先智能指针；必须用裸指针分配时使用不抛异常版本并检查空指针 |
| 容器清理 | 统一使用公共基础模块提供的清理函数，不直接调用清空 |
| 单例 | 统一使用公共基础模块提供的单例模板 |
| 业务失败 | 返回结果类型，不抛异常 |
| 库调用 | 可能抛异常的调用须在业务层捕获 |
| 空指针 | 可能为空的指针必须检查 |
| 断言 | 仅用于内部不变量 |
| 日志 | 使用统一日志接口，占位符传参；异常路径必须记录 |

### 16.5 注释约定

| 约定 | 要求 |
| --- | --- |
| 语言 | 全部英文 |
| 格式 | 文档注释风格 |
| 目的 | 解释意图、约束、业务逻辑，不翻译代码 |
| 标签 | 用途、参数方向、返回值、前置条件、约束说明 |
| 行内说明 | 使用普通行注释，不使用文档注释块 |

---

## 17. 单元测试要点

### 17.1 标识字面量解析

| 用例 | 预期 |
| --- | --- |
| 标准形式的标识 | 解析出 16 字节且首字节正确 |
| 无连字符的标识 | 解析结果与对应标准形式一致 |
| 空串 | 返回全零标识 |
| 奇数个有效字符 | 末尾半字节被忽略，不越界 |

### 17.2 身份载荷序列化

| 用例 | 预期 |
| --- | --- |
| 往返一致性 | 写入后读出的各字段与原值一致 |
| 含空串字段 | 往返一致 |
| 含多字节字符 | 往返一致 |
| 读取数据不足 | 流标志置位，输出参数不被修改 |

### 17.3 设备核心契约

| 用例 | 预期 |
| --- | --- |
| 端点类型不匹配 | 返回参数非法，设备保持未打开 |
| 重复打开 | 返回设备忙 |
| 关闭未打开设备 | 返回参数非法 |
| 未实现的厂商命令 | 返回功能不支持，不表现为无响应 |
| 标准身份命令 | 返回身份载荷且字段完整 |
| 同步命令 | 结果写入出参且状态正确 |
| 异步命令 | 提交立即返回，完成回调携带相同关联标识 |
| 能力查询未命中 | 返回空指针 |

### 17.4 能力机制

| 用例 | 预期 |
| --- | --- |
| 能力表命中 | 返回对应能力对象且可转型为具体类型 |
| 能力表未命中 | 返回空指针 |
| 能力列表与表一致 | 列表项数与表中项数相同 |

### 17.5 事件订阅

| 用例 | 预期 |
| --- | --- |
| 精确主题匹配 | 仅匹配主题收到事件 |
| 前缀主题匹配 | 前缀下的主题均收到事件 |
| 多订阅者 | 互不覆盖，各自只收匹配事件 |
| 退订后再投递 | 已退订者不再收到事件 |
| 回调中退订 | 当前投递不受影响，后续不再投递 |
| 序号连续性 | 序号单调递增 |
| 推送携带 `Io::Id` | 按归属表定位到对应设备对象后再解析事件 |
| 多通道设备推送 | 不同 `Io::Id` 的上报分别交给各自设备对象，不串扰 |

### 17.6 固件升级

| 用例 | 预期 |
| --- | --- |
| 组件列举 | 各组件版本与状态完整 |
| 传输后阶段 | 就绪 |
| 安装后阶段 | 校验中 |
| 非法迁移 | 返回参数非法且阶段不变 |
| 中止 | 阶段回到空闲 |
| 回退 | 阶段回到空闲且版本为可回退版本 |

### 17.7 插件装载

| 用例 | 预期 |
| --- | --- |
| 正常装载 | 插件标识列表含已装载插件 |
| 标识重复 | 后注册者被拒绝 |
| 标识为空 | 被拒绝 |
| 初始化失败 | 不进入登记流程且有日志 |
| 卸载顺序 | 清理先于卸载 |

### 17.8 并发

| 用例 | 预期 |
| --- | --- |
| 多线程订阅与退订 | 无数据竞争，无崩溃 |
| 回调中退订 | 无崩溃，行为符合约定 |
| 多线程读状态 | 结果一致 |

---

## 18. 附录

### 18.1 标准命令码分配

| 域 | 码 | 名称 | 载荷 |
| --- | --- | --- | --- |
| 0 | 1 | 读身份 | 身份载荷 |
| 0 | 2 | 读详细状态 | 设备自定义状态字节 |
| 0 | 3 及以上 | 预留 | 预留 |

### 18.2 能力标识与家族名登记

| 标识 | 家族名 | 版本 | 能力 |
| --- | --- | --- | --- |
| 11111111-2222-3333-4444-555555555555 | `device.event` | 1.0.0.0 | 事件订阅 |
| 22222222-3333-4444-5555-666666666666 | `device.firmware` | 1.0.0.0 | 固件升级 |
| 33333333-4444-5555-6666-777777777777 | `device.diagnostic` | 1.0.0.0 | 诊断与日志 |

**登记规则**：标识全局唯一；一经登记不回收；同族不同版本登记为不同标识、相同家族名。

### 18.3 状态取值与设备健康诊断惯例对照

| 本模块取值 | 设备健康诊断惯例取值 | 含义 |
| --- | --- | --- |
| `Ready` | 正常 | 正常就绪 |
| `Busy` | — | 忙碌（该惯例无对应项，为本模块补充） |
| `CheckFunction` | 功能检查 | 自检中 |
| `OffSpec` | 超差 | 超出规格 |
| `MaintenanceRequired` | 需要维护 | 需维护 |
| `Unknown` | — | 状态未知（该惯例无对应项，为本模块补充） |

### 18.4 安装选项位分配

| 位 | 名称 | 含义 |
| --- | --- | --- |
| 0 | 直接装载 | 传输过程中即完成安装 |
| 1 | 缓存装载 | 传输与安装分离 |
| 2 | 分区切换装载 | 写入备用分区并在重启后切换 |

### 18.5 事件主题约定

| 主题 | 载荷 | 说明 |
| --- | --- | --- |
| `state.changed` | 状态字节 | 设备基础状态发生变化 |
| `firmware.progress` | 进度字节 | 固件升级进度，格式与升级回调一致 |
| `firmware.completed` | 结果字节 | 固件升级结束 |

### 18.6 错误处理速查

| 场景 | 返回状态 |
| --- | --- |
| 设备未打开时执行命令 | 连接断开 |
| 命令未实现 | 功能不支持 |
| 端点类型不匹配 | 参数非法 |
| 重复打开设备 | 设备忙 |
| 命令超时 | 超时 |
| 能力未实现 | 空指针（能力查询返回指针，不返回结果类型） |
| 固件阶段非法迁移 | 参数非法 |

---

## 结语

本详细设计给出设备模块从基础定义到插件装载的完整实现依据：每个文件的声明级设计、每个类的成员与方法契约、关键算法（标识解析、主题匹配、阶段迁移、插件装载、命令路由）、线程与并发约定、编码规范落地方式，以及覆盖核心路径的单元测试要点。

编码人员可按第 3 章的目录结构逐文件实施；测试人员可按第 17 章的用例要点设计用例；评审人员可按第 15、16 章核对并发约定与规范落地。
