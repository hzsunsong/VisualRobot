# Device 接口设计文档

> 项目：VisualRobot
> 依赖文档：`D:\Corp_Project\robot-docs\research-baseline\IO架构设计文档.md`（本文档复用的 Io 类型与机制均以此为准）
> 编码规范：`D:\Corp_Project\robot-docs\research-baseline\C++编码规范.md`

---

## 目录

1. 文档说明
2. 需求
3. 设计目标与原则
4. 总体架构
5. 核心概念速览
6. 接口设计（分步）
7. Device 与 Io 的协作机制
8. 业务流程
9. 扩展性设计
10. 稳定性与 ABI 保证
11. 编码规范检查清单
12. 完整接口清单

---

## 1. 文档说明

### 1.1 本文档解决什么问题

业务代码往往和具体设备类型（AGV、扫码枪、3D 打印机、无人机等）紧紧绑在一起。换一种设备，调用代码就要重写一遍。本文档定义一套 Device 抽象接口，把"设备行为"和"具体设备"分开：

- 调用方只面对一套稳定的 Device 接口，不关心接的是什么设备。
- 设备以插件形式提供，每种插件只实现一类设备。
- 设备特有行为通过命令和能力接入，不修改已冻结的接口。
- 接口发布后冻结，未来增加功能不改动已有接口。

### 1.2 一句话概括

Device 是一个冻结的最小行为内核；所有设备特有行为通过命令和能力接入；字节收发与公共类型统一交给 Io 模块。

### 1.3 读者与阅读路线

| 读者 | 建议阅读 |
| --- | --- |
| 第一次接触本模块 | 第 1.4 节建立术语基础，第 3、4、5 章建立整体认知 |
| 实现人员 | 第 6 章看接口定义，第 7 章看 Device 与 Io 的协作，第 8 章看业务流程 |
| 评审人员 | 第 10 章看稳定性保证，第 12 章看完整接口清单 |

### 1.4 术语速览

| 术语 | 含义 |
| --- | --- |
| 设备（Device） | 一个可被命令和能力的抽象对象，如 AGV、扫码枪、3D 打印机 |
| 逻辑键（DeviceId） | 宿主侧给设备的稳定标识，用于查找设备对象，不是设备序列号 |
| 命令（Command） | 一次设备行为请求，用 domain + code 标识，参数和结果都是字节 |
| 能力（Capacity） | 一组可选行为，调用方查询后使用，继承 `DeviceCapacity` |
| 标准命令 | domain 0 的命令，所有设备都实现，用于读取身份与状态 |
| 领域能力 | 具体行业的能力，由插件定义，如 `IPrintable`、`IForkable` |
| 插件（Plugin） | 运行时加载的动态库，提供一类设备的实现 |
| 通道（Io::Id） | Io 模块中的通信通道标识，Device 通过它收发字节 |
| 能力标识（Iid） | 16 字节 UUID，唯一标识一个能力接口契约 |

---

## 2. 需求

### 2.1 功能性需求

| 编号 | 需求 |
| --- | --- |
| FR1 | 行业无关的 Device 抽象接口，发布后冻结 |
| FR2 | 任何设备（机器人 / 外设 / 3D 设备 / 无人机等）都能用同一套接口表达 |
| FR3 | 设备特有行为通过 `ioctrl` 命令表达，命令码按域划分 |
| FR4 | 可选行为通过能力接口表达，调用方先发现再使用 |
| FR5 | 设备上报身份通过 domain 0 标准命令读取，所有设备统一 |
| FR6 | 参数与结果的序列化统一用 `cxx::byte_array` + `cxx::byte_stream` |
| FR7 | 固件升级、事件订阅、诊断做成标准能力，跨设备复用 |
| FR8 | 设备以插件形式提供，沿用 Pluma 插件机制 |

### 2.2 非功能性需求

| 编号 | 需求 |
| --- | --- |
| NFR1 | 稳定性：Device 基类虚表发布后冻结，永不增删改 |
| NFR2 | 可扩展性：新增设备 / 命令 / 能力不改已发布接口 |
| NFR3 | 兼容性：已发布插件不重新编译仍能被后续宿主版本加载 |
| NFR4 | 可实施性：从 0 到 1 分步实现，每步可独立验证 |
| NFR5 | 规范性：C++17，遵循《C++编码规范.md》 |
| NFR6 | 复用性：公共类型复用 Io 模块，不在 Device 重复定义 |

---

## 3. 设计目标与原则

### 3.1 终极目标

设计一套通用 Device 抽象接口，对任何设备统一建模。接口发布后长期稳定、不再改动；后续所有新设备、新行为、新数据类型的接入都通过扩展完成，不修改已发布接口，已有实现不重新编译仍可正常工作。

### 3.2 判定标准

1. **通用性**：任何设备都能用同一套接口表达。
2. **稳定性**：Device 基类虚表发布后冻结，永不增删改。
3. **可扩展性**：新增设备 / 行为 / 数据 / 能力不改已发布接口；已有插件不改一行仍能工作。
4. **可实施性**：从 0 到 1 分步设计，每步可独立实现、独立验证。

### 3.3 核心原则

**扩展优先靠加命令、加数据、加新能力接口，绝不往 Device 基类加纯虚函数。**

这与 Io 模块"扩展优先靠加钩子、加能力、加插件"是同一原则在不同层的体现。

### 3.4 关键设计约定

| 项目 | 约定 |
| --- | --- |
| 命名空间 | `Device`（与 Io 模块的 `Io` 对齐，均 PascalCase） |
| 公共类型 | 复用 `Io::Result` / `Io::Status` / `Io::Iid` / `Io::Version` / `Io::Duration` / `Io::TimePoint` / `Io::CapabilityInfo` |
| 端点 | 复用 `Io::Endpoint` 及子类，Device 不重新定义 |
| 返回值 | 全链路 `Io::Result`，不抛异常，不做跨层转换 |
| 能力基类 | `DeviceCapacity`，`queryInterface` 返回 `DeviceCapacity *` |
| 设备身份 | `id()` 表示宿主侧逻辑键；设备上报身份通过标准命令读取 |
| 设备状态 | `state()` 返回 `DeviceState`，语义沿用 NAMUR NE107 |
| 参数读写 | 统一通过命令完成，不设独立的配置能力接口 |
| 并发控制 | 由设备端裁决，本接口不提供锁能力 |
| 值表示 | 统一 `cxx::byte_array` + `cxx::byte_stream` |
| 时间 | 复用 `Io::Duration` / `Io::TimePoint`，变量名不带单位后缀 |
| 工厂 | 沿用 `DeviceSet` 概念 |
| 标准能力 | 事件订阅、固件升级、诊断三类 |
| 插件机制 | Pluma，不新增 C 导出符号 |

---

## 4. 总体架构

### 4.1 分层结构

```mermaid
flowchart TB
    subgraph MAIN["主工程"]
        BIZ["调用方代码<br/>打开设备 / 发命令 / 用能力"]
        CAPB["标准能力<br/>事件 / 升级 / 诊断"]
    end

    subgraph PLUGIN["设备插件（运行时 DLL，如 AgvRobotPlugin）"]
        DP["XxxDevicePlugin<br/>IDevicePlugin 实现"]
        DS["XxxDeviceSet<br/>按 id 缓存设备"]
        DEV["XxxDevice<br/>ioctrl + 能力实现"]
    end

    subgraph DEVICE["Device 模块（依赖 Io）"]
        CORE["Device 冻结接口<br/>id / open / state / capabilities / queryInterface / ioctrl"]
        DCAP["DeviceCapacity 能力基类<br/>queryInterface 返回它"]
        CMD["命令模型 / 标准命令 / DeviceInfo"]
        DSET["DeviceSet 接口"]
        SCAP["标准能力接口<br/>IEventSource / IFirmwareUpdatable / IDiagnosable"]
    end

    subgraph IO["Io 模块"]
        LOOP["IoLoop<br/>收发 / 调度 / 超时 / 重传"]
        EP["Endpoint 及子类"]
        CAP["IoCapability / queryInterface<br/>心跳 / 速率统计"]
    end

    subgraph COMMON["公共基础"]
        CXX["cxx<br/>byte_array / byte_stream"]
    end

    BIZ --> CORE
    BIZ --> CMD
    CAPB --> SCAP
    CORE --> DCAP
    CORE --> CMD
    CORE --> EP
    DEV --> LOOP
    DP --> DS
    DS --> DEV
    CORE --> CXX
    LOOP --> CXX
```

### 4.2 依赖方向

```
主工程 → 设备插件(DLL) → Device → Io → cxx
主工程 → Device → Io → cxx
```

依赖严格单向，内层不感知外层。Io 模块自包含，Device 模块只依赖 Io，不绕过 Io 直接操作传输。

### 4.3 模块职责

| 模块 | 产出 | 加载方式 | 职责 |
| --- | --- | --- | --- |
| `Io` | 动态库 | 运行时链接 | 字节收发、调度、超时、重传、Endpoint、Result、能力机制 |
| `Device` | 动态库 | 运行时链接 | 冻结接口、命令模型、能力机制、标准能力接口 |
| `DeviceBase` | 动态库 | 运行时链接 | 通用 Device 实现：状态、能力表、ioctrl 转发 |
| 设备插件 | DLL | 运行时加载 | 一类设备的具体命令与能力实现 |
| 主工程 | 可执行程序 | — | 组装与调用 |

### 4.4 插件部署

插件 DLL 在构建后由 `POST_BUILD` 复制到 `plugins/device` 目录，由宿主运行时扫描加载，与 Io 插件的 `plugins/io` 目录互不干扰。

---

## 5. 核心概念速览

### 5.1 一条命令的完整链路

调用方发一条命令，经历四个转换：

```
业务语义 → 命令码 + 参数字节 → Io 请求 → 对端字节 → 结果字节 → 业务语义
```

- 调用方用 `CommandId` 表达要做什么，用 `byte_stream` 把参数写成字节。
- Device 实现把字节交给 IoLoop，由 Io 完成调度、超时和重传。
- 对端应答字节由 Io 回传给 Device，Device 再交给调用方反序列化。
- 全链路只有一种 `Io::Result`，不转换。

### 5.2 三类扩展手段

| 手段 | 做法 | 是否改接口 | 例子 |
| --- | --- | --- | --- |
| 加命令 | 在插件的 domain 内分配新命令码 | 否 | 设置信号灯、触发扫码 |
| 加能力 | 定义继承 `DeviceCapacity` 的新接口 | 否（新增类型） | 打印、叉取、无人机飞行 |
| 加插件 | 实现 `IDevicePlugin` + `DeviceSet` + `Device` | 否 | 接入 3D 打印机 |

### 5.3 复用 Io 模块的公共类型

Device 不重复定义下列类型，直接复用 Io 模块的定义：

| Io 类型 | 定义位置 | Device 中的用途 |
| --- | --- | --- |
| `Io::Status` | `io/io_types.h` | 统一状态码 |
| `Io::Result` | `io/io_types.h` | 所有接口返回值，`operator bool()` |
| `Io::Iid` | `io/io_def.h` | 能力接口标识 |
| `Io::Version` | `io/io_types.h` | 能力契约版本 |
| `Io::CapabilityInfo` | `io/io_types.h` | 能力描述：iid / version / familyName |
| `Io::Duration` | `io/io_def.h` | 命令超时 |
| `Io::TimePoint` | `io/io_def.h` | 事件时间戳、日志时间点 |
| `Io::Id` | `io/io_def.h` | Io 通道标识 |
| `Io::RequestId` | `io/io_def.h` | 异步关联 ID |
| `Io::Endpoint` 及子类 | `io/endpoint.h` | 连接端点 |

---

## 6. 接口设计（分步）

### 6.0 文件组织约定

与 Io 模块一致：

- `device/device_def.h`：类型别名、函数类型、全部常量。
- `device/device_types.h`：枚举与纯数据结构体。
- 类各自单独建文件：`devicecapacity.h`、`device.h`、`deviceset.h`、`ievent_source.h`、`ifirmware_updatable.h`、`idiagnosable.h`、`ideviceplugin.h`。

### 6.1 第一步：基础类型与常量

`device/device_def.h`：

```cpp
/**
 * @file device_def.h
 * @brief Defines type aliases, function types, and constants of Device.
 */

#ifndef DEVICE_DEVICE_DEF_H
#define DEVICE_DEVICE_DEF_H

#include <cstddef>
#include <cstdint>
#include <functional>
#include <string>
#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/io_types.h"

namespace Device
{
    using DeviceId = std::string;
    using CallId = Io::RequestId;
    using Iid = Io::Iid;

    using IoCallback = std::function<void(CallId callId, const Io::Result &result,
                                          const cxx::byte_array &data)>;

    static constexpr auto COMMAND_DOMAIN_STANDARD{uint32_t{0}};
    static constexpr auto COMMAND_DOMAIN_VENDOR{uint32_t{0x80000000}};
    static constexpr auto NO_TIMEOUT{Io::Duration{0}};

    static constexpr auto READ_IDENTITY{uint32_t{1}};
    static constexpr auto READ_STATE{uint32_t{2}};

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
} // namespace Device

#endif // DEVICE_DEVICE_DEF_H
```

要点：

- `CallId` 复用 `Io::RequestId`，Device 的异步关联与 Io 的请求标识同源。
- `NO_TIMEOUT` 表示调用方不设应用级总期限，插件把它翻译成合适的 Io 策略（见第 7.1 节）。
- `_iid` 把 UUID 字面量解析成 `Io::Iid`，供能力接口声明 IID。

**本步验证**：编译一个小程序，断言 `"11111111-2222-3333-4444-555555555555"_iid` 得到 16 字节且首字节为 `0x11`。

### 6.2 第二步：纯数据结构体

`device/device_types.h`：

```cpp
/**
 * @file device_types.h
 * @brief Defines enumerations and plain data structures of Device.
 */

#ifndef DEVICE_DEVICE_TYPES_H
#define DEVICE_DEVICE_TYPES_H

#include <cstdint>
#include <string>
#include <vector>
#include "cxx/byte_stream.h"
#include "cxx/cxx_def.h"
#include "device/device_def.h"
#include "io/io_types.h"

namespace Device
{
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

    /**
     * @brief Identifies a command by domain and code.
     */
    struct CommandId
    {
        uint32_t domain{};
        uint32_t code{};
    };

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

    /**
     * @brief Serializes device information to a byte stream.
     * @param[in,out] out The target byte stream.
     * @param[in] info The device information to write.
     * @return The same stream, with its failure flag set on error.
     */
    inline cxx::byte_stream &operator<<(cxx::byte_stream &out, const DeviceInfo &info)
    {
        const auto serial{cxx::basic_string_stream<char>{info.serialNumber}};
        const auto modelName{cxx::basic_string_stream<char>{info.model}};
        const auto maker{cxx::basic_string_stream<char>{info.manufacturer}};
        const auto firmware{cxx::basic_string_stream<char>{info.firmwareVersion}};
        const auto name{cxx::basic_string_stream<char>{info.deviceName}};

        return out << serial << modelName << maker << firmware << name;
    }

    /**
     * @brief Deserializes device information from a byte stream.
     * @param[in,out] in The source byte stream.
     * @param[out] info The device information to fill.
     * @return The same stream, with its failure flag set on error.
     */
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

    /**
     * @brief Host-side descriptor of an available device.
     */
    struct DeviceDescriptor
    {
        DeviceId id;
        std::string displayName;
    };
} // namespace Device

#endif // DEVICE_DEVICE_TYPES_H
```

字段含义：

| 字段 | 含义 |
| --- | --- |
| `CommandId::domain` | 0 为标准命令域，>= 0x80000000 为厂商自定义域 |
| `CommandId::code` | 域内命令码，标准码由本 SDK 固定，厂商码由插件自定 |
| `IoRequest::command` | 本次要执行的命令 |
| `IoRequest::params` | 序列化后的参数字节，无参数时为空 |
| `IoRequest::callId` | 调用方给出的关联 ID，0 表示不关心；异步回调中原样带回 |
| `IoRequest::timeout` | 应用级总期限，`NO_TIMEOUT` 表示由插件决定超时策略 |
| `DeviceDescriptor::displayName` | 给 UI 的友好名，由配置提供，不从设备读取 |

要点：

- `DeviceDescriptor` 只放宿主侧信息。连接端点由调用方按配置提供并传给 `open()`，设备对象内部建立 Io 通道。
- `CapabilityInfo` 使用 `Io::CapabilityInfo`，不在 Device 内另定义。
- `DeviceInfo` 的字符串用 `cxx::basic_string_stream<char>` 包装后序列化，`str()` 是读取接口。

**本步验证**：构造 `DeviceInfo` 写入 `byte_array` 再读出，断言各字段一致；构造 `CommandId{0, READ_IDENTITY}` 检查域与码正确。

### 6.3 第三步：能力基类与标准命令

`device/devicecapacity.h`：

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

要点：

- `DeviceCapacity` 与 Io 模块的 `IoCapability` 对齐：含虚析构并禁用拷贝，用统一宏表达。
- `queryInterface` 返回 `DeviceCapacity *`，不用 `void *`，保证类型安全。
- 具体能力（标准能力与领域能力）都继承 `DeviceCapacity`，并在自己类内声明 `IID` 与 `CURRENT_VERSION`。

标准命令定义在 domain 0：

| 码 | 名称 | 含义 |
| --- | --- | --- |
| 1 | `READ_IDENTITY` | 读取设备上报身份，返回 `DeviceInfo` 序列化字节 |
| 2 | `READ_STATE` | 读取设备详细状态 |

要点：

- 标准命令是 SDK 对 domain 0 命令码与载荷格式的约定，仍通过 `ioctrl` 调用。
- 任何兼容设备都实现这些命令，调用方可以用统一代码读取任何设备的身份。

**本步验证**：定义一个测试能力继承 `DeviceCapacity`，声明 IID，断言 `queryInterface<T>` 能把 `DeviceCapacity *` 转换为该类型指针。

### 6.4 第四步：Device 冻结接口

`device/device.h`：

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

        /**
         * @brief Gets the host-side logical key of this device.
         * @return The key assigned by the DeviceSet.
         */
        virtual DeviceId id() const = 0;

        /**
         * @brief Opens the device on the supplied endpoint.
         * @param[in] endpoint The connection endpoint.
         * @return The operation result.
         */
        virtual Io::Result open(const Io::Endpoint &endpoint) = 0;

        /**
         * @brief Closes the device.
         * @return The operation result.
         */
        virtual Io::Result close() = 0;

        /**
         * @brief Gets the current device state.
         * @return The device state.
         */
        virtual DeviceState state() const = 0;

        /**
         * @brief Gets all capabilities implemented by this device.
         * @return A constant reference to the capability list.
         */
        virtual const std::vector<Io::CapabilityInfo> &capabilities() const = 0;

        /**
         * @brief Gets a capacity interface by identifier.
         * @param[in] iid The capacity interface identifier.
         * @return The capacity pointer, or nullptr when unsupported.
         */
        virtual DeviceCapacity *queryInterface(const Iid &iid) = 0;

        /**
         * @brief Gets a constant capacity interface by identifier.
         * @param[in] iid The capacity interface identifier.
         * @return The capacity pointer, or nullptr when unsupported.
         */
        virtual const DeviceCapacity *queryInterface(const Iid &iid) const = 0;

        /**
         * @brief Submits a control command.
         * @param[in] request The command request.
         * @param[out] result The serialized result for synchronous calls.
         * @param[in] completion Completion callback; null means synchronous.
         * @return The submission result.
         */
        virtual Io::Result ioctrl(const IoRequest &request, cxx::byte_array &result,
                                  IoCallback completion = nullptr) = 0;
    };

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
} // namespace Device

#endif // DEVICE_DEVICE_H
```

要点：

- `id()` 返回宿主侧逻辑键；设备序列号通过 `READ_IDENTITY` 读取。
- `state()` 返回 `DeviceState`，语义沿用 NAMUR NE107。
- 接口不含 `isOpen()`：连接与在线状态由 `open()` / `close()` / `ioctrl()` 的 `Io::Result` 和 Io 的心跳能力表达。
- `queryInterface` 返回 `DeviceCapacity *`，与 Io 模块的 `IoCapability *` 对称；模板助手用 `static_cast` 从 `DeviceCapacity *` 转到具体能力类型。
- `ioctrl` 语义：`completion == nullptr` 为同步，结果写入 `result`；否则异步，结果走回调，`callId` 由回调原样带回。
- 本类为冻结接口，发布后永不增删改。

**本步验证**：写一个 `StubDevice` 实现全部纯虚函数（能力列表为空、`queryInterface` 返回 nullptr、`ioctrl` 返回 `NotSupported`），在测试宿主中调用全部方法，确认可编译、可运行、状态正确。

### 6.5 第五步：标准能力接口

三个能力接口都是最终接口，都继承 `DeviceCapacity`，各自声明 IID 与版本。

#### 6.5.1 IEventSource —— 事件订阅

观察者模式。多个宿主模块可同时订阅设备事件，用主题过滤，互不覆盖。

```cpp
/**
 * @file ievent_source.h
 * @brief Declares the event subscription capacity.
 */

#ifndef DEVICE_IEVENT_SOURCE_H
#define DEVICE_IEVENT_SOURCE_H

#include <cstdint>
#include <functional>
#include <string>
#include "cxx/byte_stream.h"
#include "cxx/cxx_def.h"
#include "device/devicecapacity.h"
#include "device/device_def.h"
#include "device/device_types.h"
#include "io/io_types.h"

namespace Device
{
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

    /**
     * @brief Event subscription capacity.
     */
    class IEventSource : public DeviceCapacity
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IEventSource);

        static constexpr auto IID{"11111111-2222-3333-4444-555555555555"_iid};
        static constexpr Io::Version CURRENT_VERSION{1, 0, 0, 0};

        /**
         * @brief Subscribes to topics matching the filter.
         * @param[in] topicFilter A topic or a prefix ending with '*'.
         * @param[in] callback The callback invoked on matching events.
         * @return The subscription identifier.
         */
        virtual SubscriptionId subscribe(const std::string &topicFilter,
                                         EventCallback callback) = 0;

        /**
         * @brief Cancels a subscription.
         * @param[in] subscriptionId The identifier returned by subscribe.
         * @return The operation result.
         */
        virtual Io::Result unsubscribe(SubscriptionId subscriptionId) = 0;
    };
} // namespace Device

#endif // DEVICE_IEVENT_SOURCE_H
```

字段含义：

| 字段 | 含义 |
| --- | --- |
| `Event::topic` | 事件主题，如 `firmware.progress`、`state.changed` |
| `Event::payload` | 序列化后的事件数据，具体格式按主题约定 |
| `Event::sequence` | 单调递增序号，用于检测丢事件 |
| `Event::timestamp` | 事件发生时间点，复用 `Io::TimePoint` |

线程约束：回调可能在设备的 IO 线程触发；订阅表需加锁；回调中退订必须先复制订阅列表再遍历。

**本步验证**：两个订阅者分别订阅 `firmware.*` 和 `state.changed`，触发事件后各自只收到匹配的事件，互不覆盖。

#### 6.5.2 IFirmwareUpdatable —— 固件升级

状态机模式。固件升级是多步骤、长耗时、可失败可回滚的过程，用状态机表达阶段，用事件上报进度。

```cpp
/**
 * @file ifirmware_updatable.h
 * @brief Declares the firmware update capacity.
 */

#ifndef DEVICE_IFIRMWARE_UPDATABLE_H
#define DEVICE_IFIRMWARE_UPDATABLE_H

#include <cstdint>
#include <string>
#include <vector>
#include "cxx/cxx_def.h"
#include "device/devicecapacity.h"
#include "device/device_def.h"
#include "device/device_types.h"
#include "io/io_types.h"

namespace Device
{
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
} // namespace Device

#endif // DEVICE_IFIRMWARE_UPDATABLE_H
```

要点：

- `listComponents()` 返回的 `currentVersion` 与 `READ_IDENTITY` 返回的 `DeviceInfo::firmwareVersion` 语义一致，插件实现时共用一份数据源。
- 直接烧写 / 缓存后安装 / A/B 分区等策略通过 `install()` 的 `options` 表达，接口不变。
- 进度通过 `transfer()` 的回调与 `IEventSource` 的 `firmware.progress` 事件上报。

**本步验证**：用 StubDevice 实现该能力，按状态机走一遍 Idle → Downloading → Ready → Installing → Verifying → Completed，断言每次状态迁移正确，`cancel()` 能中断。

#### 6.5.3 IDiagnosable —— 诊断与日志

自检与按时间点过滤的日志读取。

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

字段含义：

| 参数 | 含义 |
| --- | --- |
| `selfTest::depth` | 自检深度，数值越大越详细，具体档位由插件定义 |
| `selfTest::report` | 序列化后的自检报告 |
| `readLog::since` | 读取该时间点之后的日志，复用 `Io::TimePoint` |
| `readLog::entries` | 每条日志的序列化字节 |

**本步验证**：StubDevice 返回两条不同时间戳的日志，调用 `readLog(since)` 只拿到 `since` 之后的那条。

### 6.6 第六步：DeviceSet 与插件契约

`device/deviceset.h`：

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

        /**
         * @brief Enumerates available devices.
         * @param[out] descriptors The discovered device descriptors.
         * @return The operation result.
         */
        virtual Io::Result enumerate(std::vector<DeviceDescriptor> &descriptors) = 0;

        /**
         * @brief Gets a device by its logical key, creating it on demand.
         * @param[in] id The host-side logical key.
         * @return The device pointer, or nullptr when not found.
         */
        virtual Device *device(const DeviceId &id) = 0;
    };
} // namespace Device

#endif // DEVICE_DEVICESET_H
```

`device/ideviceplugin.h`：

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

要点：

- `DeviceId` 是宿主侧逻辑键，`Device::id()` 返回的就是它。
- `DeviceSet` 持有设备所有权，调用方不负责释放。
- 插件生命周期顺序：`initial()` → `deviceSet()` → `cleanup()`，与 Io 插件一致。
- 插件侧用 Pluma 三件套：`PLUMA_PROVIDER_SOURCE`、`PLUMA_INHERIT_PROVIDER`、`connector.cpp` 中的 `PLUMA_CONNECTOR bool connect(pluma::Host &)`；ABI 版本握手用版本号对。

**本步验证**：编译一个最小插件 DLL，宿主用 Pluma 加载，`enumerate()` 得到设备，`device(id)` 拿到对象，`open(endpoint)` 成功。

---

## 7. Device 与 Io 的协作机制

### 7.1 一条命令如何走到线上

```mermaid
sequenceDiagram
    participant B as 调用方
    participant D as Device 实现（插件）
    participant L as IoLoop
    participant P as Io 插件

    B->>D: ioctrl(READ_IDENTITY, params, result)
    D->>D: byte_stream 序列化参数
    D->>L: request(id, data, options, handler)
    L->>L: 准入 / 调度 / 超时 / 重传
    L->>P: transport.send(data)
    P-->>L: onData(data)
    L->>L: 解包 / 匹配 RequestId
    L-->>D: handler(RequestId, Result, replyBytes)
    D->>D: byte_stream 反序列化
    D-->>B: result 或 completion 回调
```

要点：

- Device 不自己发字节，也不自己做超时和重传，全部交给 IoLoop。
- `IoRequest::callId` 是调用方给出的关联值，由 Device 的异步回调原样带回；插件内部把它与 Io 生成的 `RequestId` 建立映射。这样调用方的关联语义与 Io 的请求标识互不混淆。
- `IoRequest::timeout` 是应用级总期限。插件把它换算成 Io 的 `RequestOptions`：`NO_TIMEOUT` 时使用 Io 的默认窗口与重试策略，不把 0 直接当作 Io 的单次超时。
- `Io::Result` 从 Io 透传到 Device，中间不转换。

### 7.2 三种通信场景的映射

| Io 场景 | Io 接口 | Device 用途 |
| --- | --- | --- |
| 请求-应答 | `request()` | 读身份、读状态、读参数、查询类命令 |
| 只发不收 | `sendOnly()` | 下发动作、写参数、触发类命令 |
| 只收不发 | `onPush()` | 设备主动上报，转成 `IEventSource` 事件 |

### 7.3 两类扩展的分工

| 类型 | 谁主动 | Device 中的例子 |
| --- | --- | --- |
| 能力 | 调用方查询后主动调用 | 事件订阅、固件升级、诊断、打印、叉取 |
| 命令 | 调用方直接发命令 | 设备特有动作与参数读写 |

设备特有行为优先做成命令；只有"一组相关操作、有状态机或事件、跨厂商复用"才提升为能力，继承 `DeviceCapacity`。

### 7.4 能力发现与版本协商

- `capabilities()` 返回 `Io::CapabilityInfo` 列表，每项含 Iid、版本、家族名。
- `queryInterface(Iid)` 查能力表，未命中返回 nullptr。
- 一个 Iid 发布后冻结，永不修改；演进时发新 Iid，共享 `familyName`。
- 调用方按家族名选自己支持的最高版本；不认识的能力优雅降级。

---

## 8. 业务流程

### 8.1 启动与加载设备插件

1. 宿主创建 Pluma 实例，从 `plugins/device` 目录加载所有插件。
2. 每个插件的 `connect()` 注册 Provider，宿主调用 `initial()` 完成初始化。
3. 宿主调用每个插件的 `deviceSet()` 拿到 `DeviceSet`，按插件 id 缓存。
4. 宿主对每个 `DeviceSet` 调用 `enumerate()`，得到 `DeviceDescriptor` 列表（id 与显示名）。
5. UI 用 `displayName` 展示设备列表；`id` 作为内部查找键，不随语言变化。

### 8.2 打开设备并读取身份

1. 宿主用 `deviceId` 找到对应 `DeviceSet`，调用 `device(deviceId)` 拿到 `Device *`。
2. 宿主按配置构造 `Io::Endpoint`，调用 `device->open(endpoint)`；设备实现内部建立 Io 通道。
3. 宿主构造标准命令请求读取身份：

```cpp
IoRequest request;
request.command = CommandId{COMMAND_DOMAIN_STANDARD, READ_IDENTITY};

cxx::byte_array raw;

const auto result{device->ioctrl(request, raw)};

if (result)
{
    DeviceInfo info;
    cxx::byte_stream stream{raw};
    stream >> info;

    if (stream)
    {
        // 使用 info.serialNumber / model / firmwareVersion 等
    }
}
```

4. 这段代码对任何实现了标准命令的设备都适用，宿主不需要知道插件类型。

### 8.3 读取设备状态

两种方式：

- 轻量方式：`device->state()` 取 `DeviceState` 枚举，无需通信。
- 详细方式：发 domain 0 的 `READ_STATE` 命令，返回更详细的状态字节。

### 8.4 发一个设备特有命令（同步 / 异步）

同步调用（如扫码枪触发扫码）：

```cpp
IoRequest request;
request.command = CommandId{COMMAND_DOMAIN_VENDOR, AGV_FORK_LIFT};

cxx::byte_array params;
cxx::byte_stream out{params};
out << depth << speed;
request.params = params;

cxx::byte_array reply;
const auto status{device->ioctrl(request, reply)};

if (status)
{
    // 解析 reply
}
```

异步调用（如耗时动作）：

```cpp
IoRequest request;
request.command = CommandId{COMMAND_DOMAIN_VENDOR, AGV_FORK_LIFT};
request.callId = 1001;
request.timeout = Io::Duration{5000};

const auto submitted{device->ioctrl(request, reply,
    [](const CallId callId, const Io::Result &result, const cxx::byte_array &data)
    {
        // callId 为 1001，按它关联请求
        // result 判断成败，data 是应答字节
    })};
```

语义：`submitted` 只表示"已提交"；真正结果走回调；超时与重试由 Io 侧管理。

### 8.5 使用设备能力

能力是可选行为，先发现再使用：

```cpp
const auto firmware{queryInterface<IFirmwareUpdatable>(device)};

if (firmware)
{
    std::vector<FirmwareComponent> components;

    if (firmware->listComponents(components))
    {
        // 展示可升级组件
    }
}
else
{
    // 设备不支持升级，UI 隐藏相关入口
}
```

### 8.6 固件升级全流程

1. 通过 `READ_IDENTITY` 读取当前固件版本。
2. `queryInterface<IFirmwareUpdatable>` 取升级能力。
3. `listComponents()` 列出可升级组件。
4. 订阅 `IEventSource` 的 `firmware.progress` 主题，接收进度事件。
5. `transfer(componentId, image, progressCallback)` 传输镜像，底层走 Io 的长任务通道。
6. `install(componentId, options)` 安装，`options` 表达直接装载 / 缓存装载 / A/B 分区。
7. 状态依次进入 `Verifying` → `Completed`。
8. A/B 分区需要确认时调用 `confirm(componentId)`；失败则 `rollback(componentId)`。
9. 过程中任意时刻可调用 `cancel(componentId)`。
10. 升级前的参数备份由插件在升级流程内部实现，不作为通用能力暴露。

### 8.7 事件订阅流程

1. 宿主 `queryInterface<IEventSource>(device)`。
2. 多个模块各自 `subscribe("firmware.*", cb)` 和 `subscribe("state.changed", cb)`。
3. 设备主动上报经 Io 的 `onPush()` 进入插件，转成事件分发给订阅者。
4. 模块退出时 `unsubscribe(subscriptionId)`。

---

## 9. 扩展性设计

### 9.1 新增一个设备（如 3D 打印机）

1. 新建插件工程，实现 `DeviceSet` 与 `Device`。
2. `Device` 实现全部冻结的纯虚函数。
3. 领域能力（如打印）由插件定义 `IPrintable`（新 Iid，继承 `DeviceCapacity`），在 `capabilities()` 声明、`queryInterface()` 返回。
4. 用 Pluma 三件套注册插件，编译 DLL 放到 `plugins/device`。
5. SDK 与 Device 基类不改一行。

### 9.2 新增一个能力（如 IPrintable）

1. 在插件侧定义能力接口，继承 `DeviceCapacity`，分配新的全局唯一 Iid，声明版本。

```cpp
class IPrintable : public DeviceCapacity
{
public:
    DELETE_CLASS_DEFAULT_OPERATION_V(IPrintable);

    static constexpr auto IID{"44444444-5555-6666-7777-888888888888"_iid};
    static constexpr Io::Version CURRENT_VERSION{1, 0, 0, 0};

    virtual Io::Result print(const cxx::byte_array &job) = 0;
    virtual Io::Result printState(cxx::byte_array &state) = 0;
};
```

2. 设备类实现该接口，内部调用 `ioctrl` 发命令，即适配器模式。
3. 在 `capabilities()` 中加一条 `Io::CapabilityInfo{IID, CURRENT_VERSION, "print"}`。
4. 在 `queryInterface(const Iid &iid)` 中判断 Iid，匹配则返回 `this` 转换为 `IPrintable *`。

```cpp
DeviceCapacity *PrintDevice::queryInterface(const Iid &iid)
{
    if (iid == IPrintable::IID)
    {
        return static_cast<IPrintable *>(this);
    }

    return nullptr;
}
```

5. 调用方使用：

```cpp
const auto printable{queryInterface<IPrintable>(device)};

if (printable)
{
    printable->print(job);
}
```

6. 宿主未编译进该能力头文件时，只能看到"有个 print 能力"，返回 nullptr，优雅降级。
7. Device 基类不改。

### 9.3 新增一个命令（如设置信号灯）

1. 插件在自己的 vendor domain 内分配命令码，例如 `SIGNAL_LIGHT_SET = 10`。
2. 调用方按协议用 `byte_stream` 把参数序列化成 `cxx::byte_array`。
3. `ioctrl({COMMAND_DOMAIN_VENDOR, SIGNAL_LIGHT_SET}, params, result)` 发出。
4. 插件在 `ioctrl` 实现里识别该命令，内部调用 IoLoop 发出字节。
5. 不新增接口，不改虚表。

### 9.4 能力演进（IPrintable 从 V1 到 V2）

1. 定义新接口 `IPrintableV2`，分配新 Iid，`familyName` 仍为 `"print"`。
2. 插件同时实现 V1 和 V2，`capabilities()` 返回两条记录。
3. 老调用方按 V1 Iid 查询照常工作；新调用方按 familyName 选最高版本。
4. V1 接口保持不变。

### 9.5 新增一种传输方式

传输方式属于 Io 模块职责：在 `Io::Endpoint::Type` 加枚举值、加子类、加 Io 插件。Device 模块不改任何接口。

---

## 10. 稳定性与 ABI 保证

1. `Device` 的虚函数（含 `DELETE_CLASS_DEFAULT_OPERATION_V` 生成的虚析构）永不增删改、永不改签名、永不改顺序。
2. 已发布能力接口冻结；演进时发新 Iid 的 V2，V1 保持实现。
3. 对外结构体与 Io 保持一致：使用 `Io::Result` / `Io::Iid` / `Io::Version` / `Io::CapabilityInfo` 等已冻结类型，不定义同义类型。
4. 跨模块只返回 `Io::Result`，不抛异常；可能抛异常的库调用由业务层 try-catch 捕获。
5. 全链路一种 Result，无跨层转换。
6. ABI 版本握手用 Pluma 的 `PLUMA_PROVIDER_SOURCE(..., DEVICE_VERSION, DEVICE_LOWEST_VERSION)`。
7. 时间字段复用 `Io::Duration` / `Io::TimePoint`，名字不带单位。
8. 字节操作用 `cxx::byte` / `cxx::byte_array` / `cxx::byte_stream`；单例用 `cxx::singleton`。
9. Device 层纯 C++，不引入 Qt。
10. 线程安全契约写进接口注释：哪些方法可并发、回调在哪个线程。
11. 发布前跑稳定性回归：已发布插件二进制在后续宿主版本上加载成功且接口行为一致；对已发布头文件做哈希比对，改动即构建失败；查询未知能力返回 nullptr 不崩溃。

---

## 11. 编码规范检查清单

依据《C++编码规范.md》（工程 C++17）：

- [ ] 文件头英文 Doxygen，`@file` 只写文件名。
- [ ] 包含保护用宏 `DEVICE_XXX_H`，禁止 `#pragma once`，`#endif` 后写注释。
- [ ] 包含顺序：标准库 → 第三方 → 项目其他 → 自身头文件。
- [ ] 类型 PascalCase，函数/变量 lowerCamelCase，成员 `m_` 前缀，常量 UPPER_SNAKE_CASE（`static constexpr auto`），枚举与枚举值 PascalCase。
- [ ] 接口类用 `DELETE_CLASS_DEFAULT_OPERATION_V` 宏表达虚析构与禁用拷贝。
- [ ] 基础类型按值传，对象用 `const T &`，需修改用 `T &`，指针用 `const T *`。
- [ ] 指针/引用写法 `Type *ptr`、`Type &ref`。
- [ ] `.cpp` 用完全限定名平铺定义，禁止 namespace 块；辅助函数普通全局，不加 static、不用匿名命名空间。
- [ ] 业务失败用返回值，不用异常；容器清理用 `cxx::free`；单例用 `cxx::singleton`。
- [ ] 注释全英文 Doxygen，不机械翻译。
- [ ] 4 空格缩进，花括号独占一行，一行一语句，枚举值一行一个，行宽 <= 120。

---

## 12. 完整接口清单

### 复用的 Io 类型

| 类型 | 定义位置 | 用途 |
| --- | --- | --- |
| `Io::Status` / `Io::Result` | `io/io_types.h` | 状态码与返回值 |
| `Io::Iid` / `Io::Version` / `Io::CapabilityInfo` | `io/io_def.h` / `io/io_types.h` | 能力标识、版本、描述 |
| `Io::Duration` / `Io::TimePoint` | `io/io_def.h` | 时间与时间点 |
| `Io::Id` / `Io::RequestId` | `io/io_def.h` | 通道标识与请求标识 |
| `Io::Endpoint` 及子类 | `io/endpoint.h` | 连接端点 |

### Device 模块

| 类型 | 文件 | 说明 |
| --- | --- | --- |
| `Device::DeviceId` / `CallId` / `Iid` / `IoCallback` / 常量 / `_iid` | `device/device_def.h` | 类型别名、函数类型、常量 |
| `Device::DeviceState` / `CommandId` / `IoRequest` / `DeviceInfo` / `DeviceDescriptor` | `device/device_types.h` | 枚举与纯数据结构体 |
| `Device::DeviceCapacity` | `device/devicecapacity.h` | 能力基类，`queryInterface` 返回类型 |
| `Device::Device` | `device/device.h` | 冻结基类 |
| `Device::queryInterface<T>` | `device/device.h` | 类型安全能力获取 |
| `Device::DeviceSet` | `device/deviceset.h` | 设备查找与创建 |
| `Device::IEventSource` | `device/ievent_source.h` | 事件订阅能力 |
| `Device::IFirmwareUpdatable` | `device/ifirmware_updatable.h` | 固件升级能力 |
| `Device::IDiagnosable` | `device/idiagnosable.h` | 诊断能力 |
| `Device::IDevicePlugin` | `device/ideviceplugin.h` | 插件契约 |

### 领域能力（插件自定义）

`IPrintable`、`IForkable`、`IDroneControl` 等：继承 `DeviceCapacity`，定义 Iid 与接口，通过 `capabilities()` 声明、`queryInterface()` 暴露。

---

## 结语

本设计的核心原则：**冻结最小集合的 Device 核心接口，所有变化通过命令、能力、插件发生；字节收发与公共类型统一交给 Io。**

从 0 到 1 的实现顺序：

1. 基础类型与常量（复用 Io 类型）—— 验证：UUID 字面量解析。
2. 纯数据结构体 —— 验证：`DeviceInfo` 序列化往返。
3. 能力基类与标准命令 —— 验证：`DeviceCapacity` 派生与 `queryInterface<T>` 转换。
4. Device 冻结接口 —— 验证：StubDevice 全方法可跑。
5. 标准能力接口 —— 验证：三个能力各自单测。
6. DeviceSet 与插件 —— 验证：DLL 加载并创建设备。

任何程序员按此顺序实现，每步都有明确产出与独立验证手段；发布后所有扩展都不触碰已冻结接口。
