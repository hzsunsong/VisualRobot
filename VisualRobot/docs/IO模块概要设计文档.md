# IO 模块概要设计文档

## 目录

1. 文档说明
2. 模块清单与文件组织
3. 公共类型设计
4. 接口设计
5. 核心内部设计
6. 插件公共基类设计
7. 通用扩展实现设计
8. 关键流程设计
9. 状态与生命周期

---

## 1. 文档说明

### 1.1 本文档解决什么问题

架构设计文档确定了"分几层、谁依赖谁"。本文档回答"每一层内部长什么样"：有哪些类、每个类有哪些数据与方法、模块之间怎么协作、关键流程怎么走。

### 1.2 与其它文档的分工

| 文档 | 回答的问题 | 本文包含 |
| --- | --- | --- |
| 需求文档 | 做什么 | 不含 |
| 架构设计文档 | 宏观上怎么做 | 不重复 |
| **概要设计文档（本文）** | **模块内部怎么组织** | **类定义、数据结构、接口签名、流程** |
| 详细设计文档 | 每个函数怎么实现 | 不含 |
| 新手开发教程 | 从 0 到 1 怎么写出来 | 不含 |

本文档给出完整的接口签名与数据结构定义，但**不给出函数体实现**。函数的算法步骤、边界条件处理、伪代码在详细设计文档中。

### 1.3 符号约定

沿用架构设计文档的符号表：`N` 在途窗口、`T` 单次超时、`K` 重试次数、`W` 时间轮槽数、`Δ` 每拍间隔、`P_c` 类别待发队列容量、`L` 单包上限、`B` 每通道接收缓冲容量、`ρ` 低优先级层保底比例、`R` 低优先级层保底名额、`R_h` 高优先级层保底名额、`N_max` 同时在途总量上限、`S` 直发频率上限、`p` 层内业务优先级。

---

## 2. 模块清单与文件组织

### 2.1 文件组织规则

遵循《C++编码规范.md》2.5 节：

| 定义种类 | 放置位置 | 例子 |
| --- | --- | --- |
| 常量、类型别名、函数类型别名 | `module_def.h` | `io/io_def.h` |
| 简单结构体、枚举 | `module_types.h` | `io/io_types.h` |
| 类 | 同名小写文件 | `io/iotransport.h` |

### 2.2 Io 工程文件清单

```
Io/
├── CMakeLists.txt
├── include/Io/
│   ├── io_def.h                常量、类型别名、函数类型别名
│   ├── io_types.h              枚举、纯数据结构体
│   ├── endpoint.h              端点类族
│   ├── iotransport.h           传输对象接口
│   ├── iotransportset.h        传输对象集合接口
│   ├── iofilter.h              字节变换钩子
│   ├── ioobserver.h            事件观察钩子
│   ├── iotask.h                周期任务钩子
│   ├── ioflowcontrol.h         接收缓冲过载钩子
│   ├── sequencecodec.h         序号编解码钩子
│   ├── dataframer.h            字节流分帧钩子
│   ├── iocapability.h          能力基类
│   ├── ioloop.h                主循环接口（冻结）
│   ├── iioplugin.h             插件契约（冻结）
│   └── iopluginset.h           插件加载器
└── src/Io/
    ├── ioloop.cpp              主循环实现
    ├── requestengine.h/.cpp    请求引擎
    ├── timingwheel.h/.cpp      时间轮
    ├── categorytable.h/.cpp    类别队列与容量参数表
    ├── receivebuffer.h/.cpp    接收缓冲
    ├── iopluginset.cpp         插件加载器实现
    └── iioplugin.cpp           插件提供者注册
```

### 2.3 其它工程文件清单

```
IoBase/
├── include/IoBase/
│   ├── basetransport.h
│   ├── basetransportset.h
│   └── iobase_export.h
└── src/IoBase/
    ├── basetransport.cpp
    └── basetransportset.cpp

IoFilters/
├── include/IoFilters/
│   ├── tlsfilter.h
│   └── compressfilter.h
└── src/IoFilters/
    ├── tlsfilter.cpp
    └── compressfilter.cpp

IoCapacities/
├── include/IoCapacities/
│   ├── heartbeat.h
│   └── ratestatistic.h
└── src/IoCapacities/
    ├── heartbeat.cpp
    └── ratestatistic.cpp
```

### 2.4 命名约定

| 类别 | 规则 | 例子 |
| --- | --- | --- |
| 接口类 | 不以 `I` 开头 | `IoTransport`、`IoFilter`、`SequenceCodec` |
| 插件契约 | 以 `I` 开头，全工程唯一 | `IIoPlugin` |
| 能力实现 | 不以 `I` 开头 | `Heartbeat`、`RateStatistic` |
| 上层能力常量 | UPPER_SNAKE_CASE | `DEFAULT_HEARTBEAT_INTERVAL` |
| 成员变量 | `m_` 前缀 + lowerCamelCase | `m_rxBuffer` |
| 常量 | UPPER_SNAKE_CASE | `DEFAULT_WINDOW_SIZE` |
| 文件名 | 全小写 | `iotransport.h` |

---

## 3. 公共类型设计

### 3.1 io_def.h

```cpp
namespace Io
{
    // 三种标识的位数由业务协议决定，修改以下别名即可适配不同协议。
    // 示例：线上序号按既有协议为 2 字节，定义为 uint16_t。
    using Id = std::uint64_t;         // 通道编号
    using RequestId = std::uint64_t;  // 请求编号
    using WireSeq = std::uint16_t;    // 线上序号

    using Duration = std::chrono::milliseconds;
    using TimePoint = std::chrono::steady_clock::time_point;
    using Iid = std::array<cxx::byte, 16>;

    using CompletionHandler = std::function<void(RequestId, const Result &, const cxx::byte_array &)>;
    using DataHandler = std::function<void(const cxx::byte_array &)>;
    using PushHandler = std::function<void(Id, const cxx::byte_array &)>;

    static constexpr auto IO_PLUGIN_VERSION{1};
    static constexpr auto IO_PLUGIN_LOWEST_VERSION{0};

    // 窗口与时间轮
    static constexpr auto DEFAULT_WINDOW_SIZE{10};
    static constexpr auto DEFAULT_TIMEOUT{Duration{50}};
    static constexpr auto DEFAULT_MAX_RETRIES{3};
    static constexpr auto DEFAULT_PRIORITY{10};
    static constexpr auto DEFAULT_WHEEL_SLOTS{256};
    static constexpr auto DEFAULT_TICK_INTERVAL{Duration{1}};
    static constexpr auto DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT{DEFAULT_WINDOW_SIZE / 2};

    // 类别待发队列容量（包），按传输类别分别定义
    static constexpr auto DEFAULT_NETWORK_MAX_PENDING{1024};
    static constexpr auto DEFAULT_CAN_MAX_PENDING{1024};
    static constexpr auto DEFAULT_SERIAL_MAX_PENDING{512};
    static constexpr auto DEFAULT_USB_MAX_PENDING{512};

    // 单包上限（字节），按传输方式分别定义
    static constexpr auto DEFAULT_TCP_MAX_PACKET_BYTES{64 * 1024};
    static constexpr auto DEFAULT_UDP_MAX_PACKET_BYTES{1200};
    static constexpr auto DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES{8};
    static constexpr auto DEFAULT_CAN_FD_MAX_PACKET_BYTES{64};
    static constexpr auto DEFAULT_SERIAL_MAX_PACKET_BYTES{1024};
    static constexpr auto DEFAULT_USB_MAX_PACKET_BYTES{4 * 1024};

    // 每通道接收缓冲容量（字节），按传输类别分别定义
    static constexpr auto DEFAULT_NETWORK_RX_BUFFER_BYTES{64 * 1024};
    static constexpr auto DEFAULT_CAN_RX_BUFFER_BYTES{8 * 1024};
    static constexpr auto DEFAULT_SERIAL_RX_BUFFER_BYTES{16 * 1024};
    static constexpr auto DEFAULT_USB_RX_BUFFER_BYTES{16 * 1024};

    // 保底比例：低优先级层的保底名额与待发队列容量占比
    static constexpr auto DEFAULT_LOW_TIER_RESERVE_RATIO{0.4};
    // 直发频率上限（次/秒/通道），0 表示不限制
    static constexpr auto DEFAULT_DIRECT_SEND_MAX_PER_SECOND{2};
} // namespace Io
```

### 3.2 io_types.h

```cpp
namespace Io
{
    enum class PriorityTier : uint8_t
    {
        High = 0,   // 高优先级层：由调用方指定
        Low = 1     // 低优先级层：默认层
    };

    enum class Status : uint32_t
    {
        Ok = 0,
        InvalidArgument,
        NotSupported,
        Busy,
        Timeout,
        Canceled,
        Disconnected,
        SendFailed,
        Backpressure,
        PermissionDenied,
        IoError,
        ProtocolError,
        VendorBase = 0x80000000
    };

    struct Result
    {
        explicit operator bool() const
        {
            return Status::Ok == status;
        }

        Status status{Status::Ok};
        uint32_t detail{};
        std::string message;
    };

    struct RequestOptions
    {
        Duration timeout{DEFAULT_TIMEOUT};
        int maxRetries{DEFAULT_MAX_RETRIES};
        int priority{DEFAULT_PRIORITY};              // 层内业务优先级，越小越优先
        PriorityTier tier{PriorityTier::Low};        // 优先级层，由调用方指定
    };

    struct IoConfig
    {
        // 各类别在途窗口与待发队列容量（包）
        int windowSize{DEFAULT_WINDOW_SIZE};
        std::size_t networkMaxPending{DEFAULT_NETWORK_MAX_PENDING};
        std::size_t canMaxPending{DEFAULT_CAN_MAX_PENDING};
        std::size_t serialMaxPending{DEFAULT_SERIAL_MAX_PENDING};
        std::size_t usbMaxPending{DEFAULT_USB_MAX_PENDING};
        std::size_t singleChannelInflightLimit{DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT};

        // 各传输方式单包上限（字节）
        std::size_t tcpMaxPacketBytes{DEFAULT_TCP_MAX_PACKET_BYTES};
        std::size_t udpMaxPacketBytes{DEFAULT_UDP_MAX_PACKET_BYTES};
        std::size_t canClassicMaxPacketBytes{DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES};
        std::size_t canFdMaxPacketBytes{DEFAULT_CAN_FD_MAX_PACKET_BYTES};
        std::size_t serialMaxPacketBytes{DEFAULT_SERIAL_MAX_PACKET_BYTES};
        std::size_t usbMaxPacketBytes{DEFAULT_USB_MAX_PACKET_BYTES};

        // 各类别每通道接收缓冲容量（字节）
        std::size_t networkRxBufferBytes{DEFAULT_NETWORK_RX_BUFFER_BYTES};
        std::size_t canRxBufferBytes{DEFAULT_CAN_RX_BUFFER_BYTES};
        std::size_t serialRxBufferBytes{DEFAULT_SERIAL_RX_BUFFER_BYTES};
        std::size_t usbRxBufferBytes{DEFAULT_USB_RX_BUFFER_BYTES};

        // 低优先级层保底比例
        double lowTierReserveRatio{DEFAULT_LOW_TIER_RESERVE_RATIO};

        // 直发频率上限（次/秒/通道），0 表示不限制
        int directSendMaxPerSecond{DEFAULT_DIRECT_SEND_MAX_PER_SECOND};
    };

    struct Version
    {
        uint16_t major{};
        uint16_t minor{};
        uint16_t patch{};
        uint16_t build{};
    };

    struct CapabilityInfo
    {
        Iid iid{};
        Version version{};
        std::string familyName;
    };
} // namespace Io
```

### 3.3 状态码语义

| 状态码 | 含义 | 触发场景 |
| --- | --- | --- |
| `Ok` | 成功 | 收到应答、打开成功、发送成功 |
| `InvalidArgument` | 参数非法 | 通道编号为 0、配置项越界 |
| `NotSupported` | 不支持 | 插件不提供该能力 |
| `Busy` | 资源忙 | 插件正在初始化 |
| `Timeout` | 超时 | 总预算耗尽 |
| `Canceled` | 已取消 | 调用方主动取消 |
| `Disconnected` | 连接断开 | 通道已关闭 |
| `SendFailed` | 发送失败 | 底层发送返回错误 |
| `Backpressure` | 过载拒绝 | 待发队列已满、单包超限 |
| `PermissionDenied` | 权限不足 | 插件拒绝访问 |
| `IoError` | 其它 IO 错误 | 兜底 |
| `ProtocolError` | 协议错误 | 序号解析失败、帧格式非法 |

---

## 4. 接口设计

### 4.1 Endpoint 类族

`io/endpoint.h`：虚基类 + 中间抽象层 + 具体子类。业务代码通过 `dynamic_cast` 取具体类型。

```mermaid
classDiagram
    class Endpoint {
        <<abstract>>
        +Type type
    }
    class NetworkEndpoint {
        <<abstract>>
        +uint16_t port
    }
    class Ipv4Endpoint {
        +string address
    }
    class Ipv6Endpoint {
        +string address
        +uint32_t scopeId
    }
    class WebSocketEndpoint {
        +string host
        +string path
        +bool secure
    }
    class SerialEndpoint {
        +string path
        +uint32_t baudRate
    }
    Endpoint <|-- NetworkEndpoint
    Endpoint <|-- SerialEndpoint
    NetworkEndpoint <|-- Ipv4Endpoint
    NetworkEndpoint <|-- Ipv6Endpoint
    NetworkEndpoint <|-- WebSocketEndpoint
```

新增传输方式 = 加一个枚举值 + 一个子类，不改任何虚函数。

### 4.2 传输接口

`io/iotransport.h`，方法顺序按生命周期：回调注入 → 启用 → 发送 → 关闭。

```cpp
namespace Io
{
    class IoTransport
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoTransport);

        virtual void onData(const DataHandler &handler) = 0;
        virtual Io::Result open(const Endpoint &endpoint) = 0;
        virtual Io::Result send(const cxx::byte_array &data) = 0;
        virtual Io::Result close() = 0;
    };
} // namespace Io
```

**不提供 `isOpen()`**：连接是否就绪由 `open()`、`send()`、`close()` 的 `Result` 表达；在线与离线状态由上层在线状态能力的 `online(id, bool)` 回调统一通知。

`io/iotransportset.h`：

```cpp
namespace Io
{
    class IoTransportSet
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoTransportSet);

        virtual IoTransport *transport(Id id) = 0;
        virtual Iid categoryOf(Id id) const = 0;
        virtual std::size_t maxPacketBytes(Id id) const = 0;
    };
} // namespace Io
```

`transport(id)` 是懒创建写缓存的非 const 指针例外。`categoryOf(id)` 返回该通道所属传输类别的标识，使核心按类别路由队列与窗口而不感知具体传输方式。`maxPacketBytes(id)` 返回该传输方式的单包上限，核心在入口校验提交数据长度。

### 4.3 六个钩子接口

```cpp
namespace Io
{
    class IoFilter
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoFilter);

        virtual cxx::byte_array onSend(const cxx::byte_array &data) = 0;
        virtual cxx::byte_array onReceive(const cxx::byte_array &data) = 0;
    };

    class IoObserver
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoObserver);

        virtual void onSent(Id id, std::size_t bytes) = 0;
        virtual void onReceived(Id id, std::size_t bytes) = 0;
        virtual void onRetried(Id id, WireSeq seq) = 0;
        virtual void onTimeout(Id id, RequestId requestId) = 0;
        virtual void onBackpressure(Id id) = 0;
    };

    class IoTask
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoTask);

        virtual void tick(const TimePoint &now) = 0;
    };

    class IoFlowControl
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoFlowControl);

        virtual void onOverload(Id id) = 0;
    };

    class SequenceCodec
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(SequenceCodec);

        virtual bool encode(cxx::byte_array &data, WireSeq seq) const = 0;
        virtual bool decode(const cxx::byte_array &data, WireSeq &seq) const = 0;
    };

    class DataFramer
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(DataFramer);

        virtual std::size_t split(const cxx::byte_array &buffer,
                                  std::vector<cxx::byte_array> &frames,
                                  std::size_t &consumed) const = 0;
    };
} // namespace Io
```

### 4.4 能力基类

`io/iocapability.h`：

```cpp
namespace Io
{
    class IoCapability
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoCapability);
    };
} // namespace Io
```

宏已含虚析构与拷贝禁用，不重复写虚析构。

### 4.5 IoLoop 冻结接口

`io/ioloop.h`。方法顺序：初始化 → 钩子注册 → 能力注册 → 业务操作 → 运行控制 → 清理。

```cpp
#include <optional>
#include <vector>

#include "io/endpoint.h"
#include "io/io_def.h"
#include "io/io_types.h"

namespace Io
{
    class IoLoop
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoLoop);

        // 初始化
        virtual Io::Result initial(const IoConfig &config,
                                   const std::vector<IoTransportSet *> &transportSets) = 0;

        // 钩子注册：核心在流程中主动调用这六个入口注入的对象
        virtual void addFilter(IoFilter *filter) = 0;
        virtual void addObserver(IoObserver *observer) = 0;
        virtual void addTask(IoTask *task) = 0;
        virtual void addSequenceCodec(const SequenceCodec *codec) = 0;
        virtual void addDataFramer(const DataFramer *framer) = 0;
        virtual void addFlowControl(IoFlowControl *flowControl) = 0;

        // 能力注册：调用方查询后主动调用的对象
        virtual bool addCapability(IoCapability *capability) = 0;
        virtual bool removeCapability(IoCapability *capability) = 0;
        virtual IoCapability *queryInterface(const Iid &iid) = 0;
        virtual const IoCapability *queryInterface(const Iid &iid) const = 0;

        // 业务操作：通道生命周期与三种通信场景
        virtual Io::Result open(Id id, const Endpoint &endpoint) = 0;
        virtual Io::Result close(Id id) = 0;
        virtual std::optional<RequestId> request(Id id, const cxx::byte_array &data,
                                                 const RequestOptions &options,
                                                 const CompletionHandler &handler) = 0;
        // 提交单向数据：进入所属传输类别的待发队列，与业务数据同一条队列。
        // 受队列容量保护，队列满时丢弃；不占用在途名额，不等待应答。
        virtual void sendOnly(Id id, const cxx::byte_array &data) = 0;
        // 直发数据：不进入任何待发队列、不占用在途名额，立即交给传输层发出。
        // 用于保活探针、订阅握手等低频且不需要确认的报文。
        // 每通道受直发频率上限约束，超出即丢弃并返回过载拒绝。
        // 与 sendOnly 的差别：sendOnly 排队发送、有队列容量保护；
        // sendDirect 立即发送、无排队保护，因此必须低频使用。
        virtual Io::Result sendDirect(Id id, const cxx::byte_array &data) = 0;
        virtual void onPush(const PushHandler &handler) = 0;
        virtual void cancel(RequestId requestId) = 0;

        // 运行控制
        virtual void run() = 0;
        virtual void stop() = 0;
        virtual bool isRunning() const = 0;

        // 清理
        virtual Io::Result cleanup() = 0;
    };

    template <typename T>
    T *queryInterface(IoLoop *loop)
    {
        return static_cast<T *>(loop->queryInterface(T::IID));
    }
} // namespace Io
```

参数传递说明：

| 参数 | 传递方式 | 原因 |
| --- | --- | --- |
| `config` | `const IoConfig &` | 只读 |
| `options` | `const RequestOptions &` | 只读 |
| `transportSets` | `const std::vector<IoTransportSet *> &` | 容器只读，元素指向各插件的传输集合，内部懒创建写缓存 |
| `filter` / `observer` / `task` | 非 const 指针 | 钩子方法会修改自身状态 |
| `codec` / `framer` | `const` 指针 | 两者方法均为 `const`，核心只读调用 |
| `flowControl` | 非 const 指针 | 插件在 `onOverload` 中处理本通道过载事件 |
| `capability` | 非 const 指针 | 能力对象需经非 const 的 `queryInterface` 取回 |
| `endpoint` | `const Endpoint &` | 只读 |

`open(id, endpoint)` 在全部 `transportSets` 中按 `Id` 定位所属传输集合并打开通道，返回 `Io::Result`；`close(id)` 关闭该通道并返回 `Io::Result`。一个 `Id` 对应一个独立的 `IoTransport`，同一上层对象可持有多个 `Id`。

`request()` 返回值约定：入队成功返回包含有效 `requestId` 的 `std::optional`；单包超限或所属类别待发队列已满时，立即通过 `handler` 回调 `Backpressure`，返回空值。返回值不占用任何具体编号作为无效标记。

`onPush(PushHandler)` 注册的回调携带 `Id` 与数据字节。核心在注册 `IoTransport::onData(DataHandler)` 时捕获所属 `Id`，收到推送后调用 `PushHandler(id, data)`。`DataHandler` 保持原签名，供插件层使用。

### 4.6 插件契约

`io/iioplugin.h`，全工程唯一以 `I` 开头的类：

```cpp
namespace Io
{
    class IIoPlugin
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IIoPlugin);

        virtual std::string id() const = 0;
        virtual Io::Result initial() = 0;
        virtual IoTransportSet *transportSet() = 0;
        virtual Io::Result cleanup() = 0;
    };

    PLUMA_PROVIDER_HEADER(IIoPlugin)
} // namespace Io
```

插件生命周期：`initial()` → `transportSet()` → `cleanup()`。

### 4.7 插件加载器

`io/iopluginset.h`：

```cpp
namespace Io
{
    class IoPluginSet
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoPluginSet);

        virtual Io::Result load(const std::string &folder) = 0;
        virtual void unload() = 0;
        virtual std::vector<std::string> pluginIds() const = 0;
    };
} // namespace Io
```

---

## 5. 核心内部设计

### 5.1 请求上下文

核心用统一结构体描述一个请求的生命周期：

```cpp
struct RequestContext
{
    RequestId requestId{};
    Id id{0};
    WireSeq wireSeq{0};
    int retryCount{0};
    uint32_t generation{0};

    TimePoint requestDeadline{};   // 总预算
    TimePoint attemptDeadline{};  // 单次尝试

    RequestOptions options{};
    CompletionHandler handler{};

    PriorityTier tier{PriorityTier::Low};
    bool awaitsReply{true};   // 是否等待应答；只发不收为 false
    RequestState state{RequestState::Pending};
};
```

`awaitsReply` 区分两种进入队列的请求：请求-应答为 `true`，参与总预算判定、占用在途名额、登记序号与超时条目；只发不收为 `false`，不判超时、不占名额、不登记序号。

`PriorityTier` 枚举：

| 值 | 含义 |
| --- | --- |
| `High` | 高优先级层，由调用方在提交时指定 |
| `Low` | 低优先级层，默认层 |

默认层为 `PriorityTier::Low`。业务需要在某次提交上提高优先级时，把 `RequestOptions::tier` 设为 `PriorityTier::High` 即可，例如固件升级、批量传输这类希望尽快跑满带宽的请求。

优先级层由调用方指定，默认低优先级层。核心不依据超时长短代为判定：优先级高低是业务判断，固件升级、批量传输这类请求由业务层显式标为高优先级层即可。将来若需要中间优先级层，在此处增加取值、为该层配置一档保底名额，并在派发顺序中插入一层即可，核心的调度规则不变。

`RequestState` 枚举：

| 值 | 含义 |
| --- | --- |
| `Pending` | 排队中，尚未发出 |
| `Inflight` | 已发出，等待应答 |
| `Completed` | 已收到应答，正常结束 |
| `Timeout` | 总预算耗尽 |
| `Canceled` | 调用方取消 |
| `SendFailed` | 底层发送失败 |

### 5.2 三张状态表

| 表 | 结构 | 生命周期 |
| --- | --- | --- |
| `orders` | `std::map<WireSeq, RequestId>` | 请求存续期间存在 |
| `inflight` | `std::vector<RequestContext>`，长度不超过 `N + R` | 从发出到结束 |
| `pending` | `std::map<Iid, CategoryQueues>` | 从入队到发出，按传输类别分组，类别内分短长两个队列 |

`orders` 只维护一张。清理时按 `requestId` 遍历删除所有匹配项，最坏 `N × (K + 1)` 条，遍历成本可忽略。

### 5.3 待发队列结构

每个传输类别维护两个优先队列，分别存放低优先级层与高优先级层的请求。队列容量按保底比例拆分该类别的待发容量。

```mermaid
flowchart LR
    Q1["网络类：低优先级 410 包<br/>高优先级 614 包"] --> D["按类别轮流派发<br/>先高优先级队列"]
    Q2["CAN 类：低优先级 410 包<br/>高优先级 614 包"] --> D
    Q3["串口类：低优先级 205 包<br/>高优先级 307 包"] --> D
    Q4["USB 类：低优先级 205 包<br/>高优先级 307 包"] --> D
```

队列用小顶堆实现，排序键为业务优先级与总预算截止时刻的组合：业务优先级数值越小越靠前，优先级相同时先截止的靠前。

```cpp
struct PendingComparator
{
    bool operator()(const RequestContext &left, const RequestContext &right) const
    {
        if (left.options.priority != right.options.priority)
        {
            return left.options.priority > right.options.priority;
        }
        return left.requestDeadline > right.requestDeadline;
    }
};

class CategoryQueues
{
public:
    explicit CategoryQueues(std::size_t maxPending, double lowTierRatio);

    bool push(const RequestContext &ctx);
    bool peek(PriorityTier tier, RequestContext &ctx) const;
    bool pop(PriorityTier tier, RequestContext &ctx);
    std::size_t pending(PriorityTier tier) const;

private:
    std::size_t m_maxPending{0};
    std::size_t m_lowCapacity{0};
    std::size_t m_highCapacity{0};
    std::priority_queue<RequestContext,
                        std::vector<RequestContext>,
                        PendingComparator> m_lowQueue;
    std::priority_queue<RequestContext,
                        std::vector<RequestContext>,
                        PendingComparator> m_highQueue;
};
```

入队时若队列已满，直接拒绝新数据；请求-应答场景回调 `Backpressure`，只发不收场景静默丢弃。派发时从堆顶取出，检查总预算后进入发送流程。请求被取消时把状态置为 `Canceled`，出队时跳过并丢弃，不做中途删除。

### 5.4 时间轮

```cpp
enum class TimerKind : uint8_t
{
    Total,    // 总预算到期
    Attempt   // 单次尝试到期
};

struct TimerEntry
{
    TimePoint deadline{};
    TimerKind kind{TimerKind::Total};
    RequestId requestId{};
    WireSeq wireSeq{0};
    uint32_t rounds{0};
    uint32_t generation{0};
};

class TimingWheel
{
public:
    explicit TimingWheel(std::size_t slots, Duration tick);

    void add(const TimerEntry &entry);
    std::vector<TimerEntry> poll(TimePoint now);

private:
    std::size_t m_slots{0};
    Duration m_tick{};
    TimePoint m_epoch{};
    std::size_t m_cursor{0};
    std::vector<std::vector<TimerEntry>> m_buckets;
};
```

| 成员 | 含义 |
| --- | --- |
| `m_slots` | 槽数 `W` |
| `m_tick` | 每拍间隔 `Δ` |
| `m_epoch` | 转盘起点的时刻基准 |
| `m_cursor` | 当前指针位置 |
| `m_buckets` | 环形数组，每格一个条目列表 |

**代次机制**：条目带 `generation`，与请求上下文的 `generation` 比对。一致才有效，不一致说明请求已更新或已结束，丢弃。

### 5.5 类别参数表

```cpp
struct CategoryQuota
{
    Iid categoryId{};
    int windowSize{0};                            // 在途窗口大小，本类别全部通道共享
    std::size_t singleChannelInflightLimit{0};   // 单通道在途上限
    std::size_t maxPending{0};                    // 待发队列容量（包，短长两个队列之和）
    std::size_t maxRxBufferBytes{0};              // 每通道接收缓冲容量（字节）
    std::size_t lowTierReserve{0};                // 低优先级层保底名额
    std::size_t highTierReserve{0};               // 高优先级层保底名额
    std::size_t maxInflightTotal{0};              // 同时在途总量上限
    CategoryQueues pending;                       // 短长两个优先队列
    std::size_t lowTierInflight{0};               // 低优先级层在途数
    std::size_t highTierInflight{0};              // 高优先级层在途数
};

class CategoryTable
{
public:
    explicit CategoryTable(const IoConfig &config);

    const CategoryQuota &quota(const Iid &categoryId) const;
    void registerCategory(const Iid &categoryId, std::size_t maxPending,
                          std::size_t maxRxBufferBytes);

    std::size_t availableLow(const Iid &categoryId) const;
    std::size_t availableHigh(const Iid &categoryId) const;
    std::size_t inflightTotal(const Iid &categoryId) const;
    bool canSend(const Iid &categoryId, Id channelId) const;
    void onSent(const Iid &categoryId, Id channelId, PriorityTier tier);
    void onCompleted(const Iid &categoryId, Id channelId, PriorityTier tier);

private:
    std::map<Iid, CategoryQuota> m_quotas;
};
```

核心按类别标识建立同构的参数条目，容量来自 `IoConfig` 的具名变量；不区分计量方式，也不维护速率桶或水位。参数条目在初始化阶段按插件声明建立，也可由 `quota()` 在类别首次被使用时兜底建立，两种时机得到的条目内容相同。

### 5.6 接收缓冲

```cpp
class ReceiveBuffer
{
public:
    explicit ReceiveBuffer(std::size_t capacity);

    bool append(const cxx::byte_array &data);
    void consume(std::size_t bytes);
    std::size_t size() const;

private:
    std::size_t m_capacity{0};
    cxx::byte_array m_buffer;
};
```

每个 `IoTransport` 持有一个独立实例，容量取自所属类别的 `maxRxBufferBytes`，且不小于该传输方式的单包上限。追加数据时若超出容量，则丢弃本次到达的数据，保持已有内容不变。

### 5.7 主循环的内部成员

| 成员 | 类型 | 用途 |
| --- | --- | --- |
| `m_thread` | `std::thread` | 核心线程 |
| `m_mutex` / `m_cond` | `std::mutex` / `std::condition_variable` | 任务队列同步 |
| `m_tasks` | `std::queue<std::function<void()>>` | 跨线程任务投递 |
| `m_running` | `std::atomic<bool>` | 运行标志 |
| `m_config` | `IoConfig` | 配置副本 |
| `m_transportSets` | `std::vector<IoTransportSet *>` | 各插件的传输对象集合 |
| `m_categories` | `CategoryTable` | 各类别的待发容量与接收缓冲容量 |
| `m_orders` | `std::map<WireSeq, RequestId>` | 序号映射表 |
| `m_inflight` | `std::vector<RequestContext>` | 在途请求；请求终结时归还所属类别的在途名额 |
| `m_pending` | `std::map<Iid, CategoryQueues>` | 按传输类别划分的待发请求，类别内分短长两个优先队列 |
| `m_contexts` | `std::unordered_map<RequestId, RequestContext>` | 请求上下文索引 |
| `m_wheel` | `TimingWheel` | 时间轮 |
| `m_filters` | `std::vector<IoFilter *>` | Filter 链 |
| `m_observers` | `std::vector<IoObserver *>` | 观察者列表 |
| `m_tasks_hooks` | `std::vector<IoTask *>` | 周期任务列表 |
| `m_codec` / `m_framer` | `const SequenceCodec *` / `const DataFramer *` | 单实例钩子 |
| `m_flowControl` | `IoFlowControl *` | 接收缓冲过载通知钩子 |
| `m_capabilities` | `std::map<Iid, IoCapability *>` | 能力表 |
| `m_nextRequestId` / `m_nextWireSeq` | `std::atomic<RequestId>` / `std::atomic<WireSeq>` | 编号生成器 |
| `m_pushHandler` | `PushHandler` | 推送回调，携带 `Id` 与数据 |
| `m_directCounters` | `std::map<Id, DirectCounter>` | 每通道直发计数，用于频率上限判定 |

### 5.8 传输类别与单包上限

传输类别是插件声明的资源分组标识。同一类别内的全部通道共享一套待发队列与在途窗口，不同类别的配额相互独立。类别标识用 `Iid` 表示，核心只维护"类别标识 → 容量参数"的映射，不解释标识的含义。

| 类别 | 待发队列（包） | 在途窗口（包） | 每通道接收缓冲（字节） |
| --- | --- | --- | --- |
| 网络类 | `DEFAULT_NETWORK_MAX_PENDING` = 1024 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_NETWORK_RX_BUFFER_BYTES` = 65536 |
| CAN 类 | `DEFAULT_CAN_MAX_PENDING` = 1024 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_CAN_RX_BUFFER_BYTES` = 8192 |
| 串口类 | `DEFAULT_SERIAL_MAX_PENDING` = 512 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_SERIAL_RX_BUFFER_BYTES` = 16384 |
| USB 类 | `DEFAULT_USB_MAX_PENDING` = 512 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_USB_RX_BUFFER_BYTES` = 16384 |

单包上限由插件通过 `IoTransportSet::maxPacketBytes(Id)` 声明，核心在入口校验，超出则拒绝：

| 传输方式 | 单包上限常量 | 值 |
| --- | --- | --- |
| TCP / WebSocket | `DEFAULT_TCP_MAX_PACKET_BYTES` | 65536 B |
| UDP / ICMP | `DEFAULT_UDP_MAX_PACKET_BYTES` | 1200 B |
| 经典 CAN | `DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES` | 8 B |
| CAN FD | `DEFAULT_CAN_FD_MAX_PACKET_BYTES` | 64 B |
| 串口 | `DEFAULT_SERIAL_MAX_PACKET_BYTES` | 1024 B |
| USB | `DEFAULT_USB_MAX_PACKET_BYTES` | 4096 B |

上表数值均为工程折中值，集中定义在 `io_def.h` 中，可按现场实测调整。同一类别标识由多个插件声明时复用先创建的队列与参数条目，实现同类通道共享配额。

类别内再按优先级层划分名额，保底名额与总量上限由配置推导：

```
lowTierReserve  = round(windowSize × lowTierReserveRatio)     // 默认 4
highTierReserve = windowSize - lowTierReserve                // 默认 6
maxInflightTotal = windowSize + lowTierReserve               // 默认 14
```

派发时按下列规则计算本类别当前可发名额：

```
lowInUse   = 低优先级层在途数
highInUse  = 高优先级层在途数
lowQueued  = 低优先级层排队数
highQueued = 高优先级层排队数

lowAvailable  = max(0, lowTierReserve - lowInUse)
              + max(0, (windowSize - lowTierReserve) - highInUse - highQueued)
highAvailable = max(0, highTierReserve - highInUse)
              + max(0, lowTierReserve - lowInUse - lowQueued)
```

第一项取 `max(0, ...)` 是必要的：本层借用了对方的名额时，在途数可能已经超过自身保底，此时自身保底可用为 0，不能出现负数。

对方没有排队需求时，本层可借用对方的空闲名额，因而可以占满整个窗口；对方有排队需求时，本层退回自己的保底池。同时在途总量不超过 `maxInflightTotal`，超出时两层都停止发送。保底名额是"至少可用的名额数"，不是从窗口里预先划出的固定位置。

### 5.9 直发通道

直发不经过待发队列，也不占用在途名额，核心只做三件事：校验单包长度、检查每通道频率上限、交给传输层。

```cpp
struct DirectCounter
{
    TimePoint windowStart{};
    int count{0};
};
```

频率上限判定采用固定窗口计数：窗口起点为当前秒，窗口内计数达到上限后丢弃本次直发并回调 `onBackpressure(id)`；上限配置为 0 表示不限制。

直发与只发不收的差别在于是否排队：只发不收进入类别待发队列，随业务数据一起派发；直发绕过队列立即发出，因此不受业务拥塞影响。

---

## 6. 插件公共基类设计

### 6.1 BaseTransport

`iobase/basetransport.h`：

```cpp
namespace IoBase
{
    class BaseTransport : public Io::IoTransport
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(BaseTransport);

        void onData(const Io::DataHandler &handler) override;
        void notifyData(const cxx::byte_array &data);

        void setFramer(const Io::DataFramer *framer);

    protected:
        bool m_opened{false};
        Io::DataHandler m_handler{};
        cxx::byte_array m_rxBuffer;
        const Io::DataFramer *m_framer{nullptr};
    };
} // namespace IoBase
```

派生类只需实现 `open`、`send`、`close`。

### 6.2 BaseTransportSet

```cpp
namespace IoBase
{
    class BaseTransportSet : public Io::IoTransportSet
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(BaseTransportSet);

        Io::IoTransport *transport(Io::Id id) override;
        Io::Iid categoryOf(Io::Id id) const override;
        std::size_t maxPacketBytes(Io::Id id) const override;

    protected:
        virtual Io::IoTransport *createTransport(Io::Id id) = 0;

        void addCategory(Io::Id id, const Io::Iid &categoryId, std::size_t maxPacketBytes);

    private:
        std::map<Io::Id, std::unique_ptr<Io::IoTransport>> m_transports;
        std::map<Io::Id, Io::Iid> m_categories;
        std::map<Io::Id, std::size_t> m_maxPacketBytes;
    };
} // namespace IoBase
```

---

## 7. 通用扩展实现设计

### 7.1 在线状态能力

在线状态能力属于上层业务，实现放在 `IoCapacities` 工程中，核心不内置任何心跳代码。核心只提供四类积木：收发事件通知、周期任务回调、能力注册与查询、直发通道。

心跳相关的常量随之放在上层：`DEFAULT_HEARTBEAT_INTERVAL`（探活周期，默认 1000 ms）、`DEFAULT_HEARTBEAT_MISS_LIMIT`（判离线次数，默认 3）、`HEARTBEAT_TIMEOUT_RATIO`（0.6）、`HEARTBEAT_TIMEOUT_MIN`（200 ms）、`HEARTBEAT_TIMEOUT_MAX`（3000 ms）。核心的 `io_def.h` 不再包含任何心跳常量。

能力内部把"如何探活"做成可插拔策略，"如何判定在线"由能力统一承担：

```cpp
namespace Io
{
    struct HeartbeatTiming
    {
        Duration timeout{};      // 应答超时
        Duration tolerance{};    // 离线容忍窗口
        int directSendLimit{0};  // 每通道每秒直发上限
    };

    HeartbeatTiming deriveHeartbeatTiming(Duration interval, int missLimit);

    class HeartbeatProbe
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(HeartbeatProbe);

        void setEvidenceHandler(std::function<void(Id, const TimePoint &)> handler);

        virtual void start(Id id, const Endpoint &endpoint) = 0;
        virtual void stop(Id id) = 0;
        virtual void probe(Id id, const TimePoint &now) = 0;

    protected:
        void reportEvidence(Id id, const TimePoint &now);

    private:
        std::function<void(Id, const TimePoint &)> m_evidenceHandler;
    };

    class Heartbeat : public IoCapability, public IoTask
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(Heartbeat);

        void interval(Duration value);
        void missLimit(int value);
        void addTarget(Id id, const Endpoint &endpoint);
        void removeTarget(Id id);
        void setProbe(std::unique_ptr<HeartbeatProbe> probe);
        void online(const std::function<void(Id, bool)> &handler);

        void tick(const TimePoint &now) override;

    private:
        struct Target
        {
            Id id{0};
            Endpoint endpoint{};
            int missed{0};
            bool online{true};
        };

        Duration m_interval{DEFAULT_HEARTBEAT_INTERVAL};
        int m_missLimit{DEFAULT_HEARTBEAT_MISS_LIMIT};
        HeartbeatTiming m_timing{deriveHeartbeatTiming(DEFAULT_HEARTBEAT_INTERVAL,
                                                      DEFAULT_HEARTBEAT_MISS_LIMIT)};
        std::vector<Target> m_targets;
        std::unique_ptr<HeartbeatProbe> m_probe;
        std::function<void(Id, bool)> m_onlineHandler;
    };
} // namespace Io
```

`deriveHeartbeatTiming(interval, missLimit)` 是上层唯一的参数推导入口，三个输出来自两个业务输入：

| 输出 | 推导方式 | 作用 |
| --- | --- | --- |
| `timeout` | `0.6 × 周期`，限幅在 200 ms ~ 3000 ms，且严格小于周期 | 判定单次探针的应答是否有效 |
| `tolerance` | `周期 × 判离线次数` | 判定多久没有存活证据算掉线 |
| `directSendLimit` | `2 × 每秒基准次数`，基准为 `1000 / 周期` | 限制本通道的直发速率 |

三种内置探活策略：

| 策略 | 做法 | 存活证据 |
| --- | --- | --- |
| 请求-应答式 | 按周期直发探针 | 收到该通道的应答数据 |
| 订阅推送式 | 订阅一次，之后被动接收 | 服务端定时推送的数据 |
| 周期扫描式 | 周期发起查询或枚举 | 查询成功返回结果 |

策略只负责产生存活证据：它通过 `reportEvidence(id, now)` 把证据交回能力，能力据此清零该目标的漏答计数；连续 `missLimit` 次没有证据则判定离线，统一通过 `online(id, bool)` 通知。`probe(id, now)` 每次只处理一个目标，策略因此不需要知道目标总数与槽位。
### 7.2 RateStatistic

```cpp
namespace Io
{
    class RateStatistic : public IoCapability, public IoObserver
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(RateStatistic);

        void onSent(Id id, std::size_t bytes) override;
        void onReceived(Id id, std::size_t bytes) override;
        void onRetried(Id id, WireSeq seq) override;
        void onTimeout(Id id, RequestId requestId) override;
        void onBackpressure(Id id) override;

        std::size_t sentPacketsPerSecond() const;
        std::size_t receivedPacketsPerSecond() const;
        std::size_t sentBytesPerSecond() const;
        std::size_t receivedBytesPerSecond() const;
        std::size_t retryCount() const;
        std::size_t timeoutCount() const;
        std::size_t backpressureCount() const;

    private:
        std::size_t m_sentPackets{0};
        std::size_t m_receivedPackets{0};
        std::size_t m_sentBytes{0};
        std::size_t m_receivedBytes{0};
        std::size_t m_retryCount{0};
        std::size_t m_timeoutCount{0};
        std::size_t m_backpressureCount{0};
        TimePoint m_windowStart{};
    };
} // namespace Io
```

### 7.3 TlsFilter 与 CompressFilter

```cpp
namespace Io
{
    class TlsFilter : public IoFilter
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(TlsFilter);

        cxx::byte_array onSend(const cxx::byte_array &data) override;
        cxx::byte_array onReceive(const cxx::byte_array &data) override;
    };

    class CompressFilter : public IoFilter
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(CompressFilter);

        cxx::byte_array onSend(const cxx::byte_array &data) override;
        cxx::byte_array onReceive(const cxx::byte_array &data) override;
    };
} // namespace Io
```

---

## 8. 关键流程设计

### 8.1 请求-应答完整流程

```mermaid
flowchart TD
    A["request() 入口<br/>记 requestDeadline<br/>生成 requestId"] --> B{"单包超限或<br/>该类别该预算队列已满?"}
    B -- 是 --> B1["handler 回调 Backpressure<br/>/返回空 optional"]
    B -- 否 --> C["取业务指定的优先级层<br/>入队所属类别的对应优先队列<br/>写时间轮（Total）"]
    C --> D{"该类别当前可发名额<br/>是否足够?"}
    D -- 否 --> C
    D -- 是 --> E["出队（先高优先级队列）<br/>检查 now ≥ requestDeadline ?"]
    E -- 是 --> E1["判 Timeout<br/>回调，不发送"]
    E -- 否 --> F["分配 wire_seq<br/>记入 orders<br/>encode 填序号"]
    F --> G["Filter::onSend"]
    G --> H{"再次检查<br/>now ≥ requestDeadline ?"}
    H -- 是 --> H1["判 Timeout<br/>回调，不发送"]
    H -- 否 --> I["transport.send(data)"]
    I -- 失败 --> I1["清理 orders、释放槽位<br/>立即回调 SendFailed，不重传"]
    I -- 成功 --> J["记 attemptDeadline<br/>进 inflight<br/>更新时间轮（Attempt）"]
    J --> K{"时间轮到期?"}
    K -- 否 --> L{"收到 ACK?"}
    L -- 是 --> M["decode 解析序号<br/>查 orders → 完成<br/>回调成功"]
    L -- 否 --> K
    K -- 是 --> N{"到 requestDeadline<br/>或重试次数用尽?"}
    N -- 是 --> N1["最终 Timeout<br/>回调，清理"]
    N -- 否 --> O["wire_seq+1<br/>retryCount+1<br/>重算 attemptDeadline<br/>重新编码发送"]
    O --> J
```

### 8.2 两次发送前的超时检查

出队后检查一次、`Filter::onSend` 之后再检查一次。原因是编码与加密会消耗时间，若这些操作做完已经超时，就不必再发——避免白发。

### 8.3 收到数据的处理流程

```mermaid
flowchart TD
    A["插件线程收到字节"] --> B["追加到该通道的 ReceiveBuffer"]
    B --> C{"超出该通道接收缓冲容量?"}
    C -- 是 --> D["丢弃本次到达的数据<br/>调 onOverload(id)"]
    C -- 否 --> E["批量投递到任务队列"]
    D --> E
    E --> F["IoLoop 取出字节"]
    F --> G["追加到 m_rxBuffer"]
    G --> H["framer.split(m_rxBuffer, frames, consumed)"]
    H --> I["erase 已消费字节"]
    I --> J{"解出帧数"}
    J -- 0 帧 --> K["半包，保留缓冲"]
    J -- 1 或多帧 --> L["逐帧 Filter::onReceive"]
    L --> M["codec.decode 提取序号"]
    M --> N{"查 orders"}
    N -- 命中 --> O["完成请求，回调成功"]
    N -- 未命中 --> P["当作推送数据，回调 onPush(id, data)"]
```

### 8.4 直发流程

```mermaid
flowchart TD
    A["sendDirect(id, data)"] --> B{"通道有效且已打开?"}
    B -- 否 --> C["返回失败 Result"]
    B -- 是 --> D{"单包 ≤ maxPacketBytes(id)?"}
    D -- 否 --> E["返回过载拒绝"]
    D -- 是 --> F{"本通道本秒直发次数<br/>未达上限?"}
    F -- 否 --> G["计数加一并回调 onBackpressure(id)<br/>返回过载拒绝"]
    F -- 是 --> H["计数加一<br/>直接交给 transport.send(data)"]
    H --> I{"发送成功?"}
    I -- 否 --> J["返回发送失败"]
    I -- 是 --> K["返回成功"]
```

直发不进入任何待发队列，也不占用在途名额，因此业务拥塞时探活报文仍能发出。

### 8.5 上层探活的分批发送

在线状态能力由上层实现，它用核心的直发通道发送探针，并把大量目标按槽摊平到每一拍：

```mermaid
flowchart TD
    A["每拍 tick"] --> B["槽数 = 探活周期 / Δ"]
    B --> C["batchSize = ceil(活跃数 / 槽数)"]
    C --> D["目标列表变化时预建分组<br/>按 slot = hash(id) % 槽数"]
    D --> E["取本拍的分组"]
    E --> F["逐目标判断 missed[id]"]
    F --> G{"missed ≥ missLimit?"}
    G -- 是 --> H["回调 handler(id, false)<br/>标记离线"]
    G -- 否 --> I["sendDirect 发探针<br/>missed[id] += 1"]
    I --> J{"超时窗口内收到存活证据?"}
    J -- 是 --> K["missed[id] = 0<br/>回调 handler(id, true)"]
```

### 8.6 插件加载流程

```mermaid
flowchart TD
    A["IoPluginSet::load(folder)"] --> B["扫描目录中的动态库"]
    B --> C{"逐个加载"}
    C --> D["实例化提供者"]
    D --> E{"id 重复?"}
    E -- 是 --> F["拒绝后加载者"]
    E -- 否 --> G["initial()"]
    G --> H{"成功?"}
    H -- 否 --> I["cleanup() 并卸载<br/>记录原因"]
    H -- 是 --> J["加入插件表"]
```

### 8.7 通道打开与关闭流程

```mermaid
flowchart TD
    A["open(id, endpoint)"] --> B["遍历 transportSets<br/>按 Id 找到所属集合并 transport(id)"]
    B --> C["transport->open(endpoint)"]
    C --> D{"打开成功?"}
    D -- 是 --> E["按 categoryOf(id) 绑定类别队列与参数<br/>注册 onData 捕获 id，转调 PushHandler(id, data)"]
    D -- 否 --> F["返回失败 Result"]

    G["close(id)"] --> H["按 Id 找到所属集合与类别"]
    H --> I["transport->close()"]
    I --> J["释放该通道的接收缓冲<br/>其它通道与类别不受影响"]
```

---

## 9. 状态与生命周期

### 9.1 请求状态迁移

```mermaid
stateDiagram-v2
    [*] --> Pending: 入队成功
    [*] --> Timeout: 准入拒绝
    Pending --> Timeout: 总预算耗尽
    Pending --> SendFailed: 发送失败
    Pending --> Canceled: 调用方取消
    Pending --> Inflight: 发出成功
    Inflight --> Completed: 收到应答
    Inflight --> Inflight: 超时重传
    Inflight --> Timeout: 总预算耗尽
    Inflight --> SendFailed: 发送失败
    Inflight --> Canceled: 调用方取消
    Completed --> [*]
    Timeout --> [*]
    SendFailed --> [*]
    Canceled --> [*]
```

### 9.2 通道状态

```mermaid
stateDiagram-v2
    [*] --> Closed: 首次访问
    Closed --> Open: IoLoop::open(id, endpoint) 成功
    Open --> Closed: IoLoop::close(id) 成功
    Open --> Open: send() 成功
    Open --> Closed: send() 失败（连接已断）
```

每个 `Io::Id` 独立维护上述通道状态。同一上层对象持有多个 `Io::Id` 时，各通道状态互不关联，关闭其中一个不影响其它通道。

### 9.3 核心生命周期

| 阶段 | 调用 | 状态 |
| --- | --- | --- |
| 构造 | — | 未初始化 |
| 初始化 | `initial(config, transportSets)` | 已配置，未启动 |
| 启动 | `run()` | 运行中，核心线程已启动 |
| 运行中 | — | 处理任务、调度、超时扫描 |
| 停止 | `stop()` | 线程已退出 |
| 清理 | `cleanup()` | 资源已释放 |

`initial()` 必须在 `run()` 之前调用，`stop()` 必须在 `cleanup()` 之前调用。

### 9.4 各对象的生命周期归属

| 对象 | 所有者 | 生命周期 |
| --- | --- | --- |
| 钩子对象 | 调用方 | 由调用方创建与销毁，核心只借用 |
| 能力对象 | 调用方 | 同上；核心在能力表中登记指针 |
| 传输对象 | 传输对象集合 | 集合销毁时一并销毁 |
| 请求上下文 | 核心 | 请求结束时销毁 |
| 时间轮条目 | 时间轮 | 取出或失效后销毁 |
| 类别参数条目 | 核心 | 核心销毁时消失 |
