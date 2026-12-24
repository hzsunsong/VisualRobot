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

沿用架构设计文档的符号表：`N` 在途窗口、`M` 心跳目标数、`T` 单次超时、`K` 重试次数、`W` 时间轮槽数、`Δ` 每拍间隔、`r₁`/`B₁` 业务令牌桶速率/容量、`rₛ` 只发不收令牌桶速率、`Q` 接收队列容量、`Q_h`/`Q_l` 高低水位、`μ` 排出速率、`RTT` 往返时间。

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
│   ├── ioflowcontrol.h         接收背压钩子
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
    ├── tokenbucket.h/.cpp      令牌桶
    ├── receivequeue.h/.cpp     接收队列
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

    static constexpr auto DEFAULT_WINDOW_SIZE{10};
    static constexpr auto DEFAULT_PRIORITY{10};
    static constexpr auto DEFAULT_TIMEOUT{Duration{50}};
    static constexpr auto DEFAULT_MAX_RETRIES{3};
    static constexpr auto DEFAULT_MAX_PENDING{DEFAULT_WINDOW_SIZE * (DEFAULT_MAX_RETRIES + 1)};
    static constexpr auto DEFAULT_MAX_PENDING_BYTES{64 * 1024};
    static constexpr auto DEFAULT_RESUME_PENDING{DEFAULT_MAX_PENDING / 2};
    static constexpr auto DEFAULT_MAX_QUEUE_DELAY{Duration{1000}};
    static constexpr auto DEFAULT_AGING_THRESHOLD{Duration{25}};
    static constexpr auto DEFAULT_URGENT_MARGIN{Duration{10}};
    static constexpr auto DEFAULT_MAX_RX_BUFFER_SIZE{1024 * 1024};
    static constexpr auto DEFAULT_WHEEL_SLOTS{256};
    static constexpr auto DEFAULT_TICK_INTERVAL{Duration{1}};
    static constexpr auto DEFAULT_MAX_TARGETS{10000};
    static constexpr auto DEFAULT_MISS_LIMIT{5};
    static constexpr auto DEFAULT_HEARTBEAT_INTERVAL{Duration{30000}};
    static constexpr auto DEFAULT_TOKEN_RATE{100};
    static constexpr auto DEFAULT_TOKEN_BURST{20};
    static constexpr auto DEFAULT_RX_QUEUE_BYTES{64 * 1024};
    static constexpr auto DEFAULT_RX_HIGH_WATERMARK{80};
    static constexpr auto DEFAULT_RX_LOW_WATERMARK{40};
} // namespace Io
```

### 3.2 io_types.h

```cpp
namespace Io
{
    enum class DomainKind : uint8_t { Byte, Frame };

    /**
     * @brief Describes the resource constraints of one transport category.
     */
    class DomainSpec
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(DomainSpec);

        Iid m_categoryId{};
        int m_windowSize{0};             // 0 表示采用配置的默认值
        std::size_t m_maxPending{0};     // 0 表示采用配置的默认值
        std::size_t m_resumePending{0};  // 0 表示采用配置的默认值
    };

    /**
     * @brief Describes the resource constraints of a byte-metered category.
     */
    class ByteDomainSpec : public DomainSpec
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(ByteDomainSpec);

        std::size_t m_maxPendingBytes{0};
        int m_tokenRate{0};
        int m_tokenBurst{0};
        Duration m_pacingInterval{};
    };

    /**
     * @brief Describes the resource constraints of a frame-metered category.
     */
    class FrameDomainSpec : public DomainSpec
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(FrameDomainSpec);

        Duration m_frameInterval{};
        bool m_preserveOrder{true};
        std::size_t m_maxBufferedFrames{0};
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
        int priority{DEFAULT_PRIORITY};
    };

    struct IoConfig
    {
        // 全局调度策略：核心里全进程一份
        Duration maxQueueDelay{DEFAULT_MAX_QUEUE_DELAY};
        Duration agingThreshold{DEFAULT_AGING_THRESHOLD};
        Duration urgentMargin{DEFAULT_URGENT_MARGIN};

        // 传输类别资源默认参数：核心创建类别资源约束时采用，
        // 插件声明的类别可覆盖其中的字段
        int defaultWindowSize{DEFAULT_WINDOW_SIZE};
        std::size_t defaultMaxPending{DEFAULT_MAX_PENDING};
        std::size_t defaultResumePending{DEFAULT_RESUME_PENDING};
        std::size_t defaultMaxPendingBytes{DEFAULT_MAX_PENDING_BYTES};
        int defaultTokenRate{DEFAULT_TOKEN_RATE};
        int defaultTokenBurst{DEFAULT_TOKEN_BURST};

        // 通道接收资源默认参数：每个通道的接收缓冲与接收队列
        std::size_t defaultMaxRxBufferSize{DEFAULT_MAX_RX_BUFFER_SIZE};
        std::size_t defaultRxQueueBytes{DEFAULT_RX_QUEUE_BYTES};
        int defaultRxHighWatermark{DEFAULT_RX_HIGH_WATERMARK};   // 占队列容量的百分比
        int defaultRxLowWatermark{DEFAULT_RX_LOW_WATERMARK};     // 占队列容量的百分比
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
| `Timeout` | 超时 | 总预算耗尽、排队年龄超限 |
| `Canceled` | 已取消 | 调用方主动取消 |
| `Disconnected` | 连接断开 | 通道已关闭 |
| `SendFailed` | 发送失败 | 底层发送返回错误 |
| `Backpressure` | 过载拒绝 | 队列超限、准入检查不通过 |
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

**不提供 `isOpen()`**：连接是否就绪由 `open()`、`send()`、`close()` 的 `Result` 表达；在线与离线状态由心跳能力的 `online(id, bool)` 回调统一通知。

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
        virtual const std::vector<const DomainSpec *> &domainSpecs() const = 0;
    };
} // namespace Io
```

`transport(id)` 是懒创建写缓存的非 const 指针例外。`categoryOf(id)` 返回该通道所属传输类别的标识，使核心按类别路由资源约束而不感知具体传输方式。`domainSpecs()` 返回该插件声明的类别描述，每个描述对应一个类别标识；核心据此创建资源约束实例，插件不直接持有实例。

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

        virtual void pause(Id id) = 0;
        virtual void resume(Id id) = 0;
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
        virtual void sendOnly(Id id, const cxx::byte_array &data) = 0;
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
| `transportSets` | `const std::vector<IoTransportSet *> &` | 容器只读，元素指向各插件的传输集合，内部懒创建写缓存 |
| `filter` / `observer` / `task` | 非 const 指针 | 钩子方法会修改自身状态 |
| `codec` / `framer` | `const` 指针 | 两者方法均为 `const`，核心只读调用 |
| `flowControl` | 非 const 指针 | 插件在 `pause`/`resume` 中修改连接状态 |
| `capability` | 非 const 指针 | 能力对象需经非 const 的 `queryInterface` 取回 |
| `endpoint` | `const Endpoint &` | 只读 |

`open(id, endpoint)` 在全部 `transportSets` 中按 `Id` 定位所属传输集合并打开通道，返回 `Io::Result`；`close(id)` 关闭该通道并返回 `Io::Result`。一个 `Id` 对应一个独立的 `IoTransport`，同一上层对象可持有多个 `Id`。

`request()` 返回值约定：入队成功返回包含有效 `requestId` 的 `std::optional`；入队被准入检查拒绝时，立即通过 `handler` 回调 `Backpressure`，返回空值。返回值不占用任何具体编号作为无效标记。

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
    TimePoint enqueueTime{};
    TimePoint sendTime{};         // 本次发出时刻，用于采集 RTT

    RequestOptions options{};
    CompletionHandler handler{};

    RequestState state{RequestState::Pending};
};
```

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
| `inflight` | `std::vector<RequestContext>`，长度不超过 `N` | 从发出到结束 |
| `pending` | 按优先级分层的队列 | 从入队到发出 |

`orders` 只维护一张。清理时按 `requestId` 遍历删除所有匹配项，最坏 `N × (K + 1)` 条，遍历成本可忽略。

### 5.3 待发队列的分层结构

```mermaid
flowchart TB
    P0["优先级层 0（最高）<br/>按 requestDeadline 升序"] --> P1["优先级层 1"]
    P1 --> P2["优先级层 2"]
    P2 --> PN["优先级层 N-1（最低）"]
```

层数由 `priority` 取值范围决定。层内用小顶堆按 `requestDeadline` 排序。

出队选择顺序：

1. 从最高非空层取队首；
2. 若该层队首等待超过 `agingThreshold`，提升到上一层；
3. 若任一层队首满足 `requestDeadline - now < urgentMargin`，直接取它。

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

### 5.5 令牌桶

```cpp
class TokenBucket
{
public:
    TokenBucket(int rate, int burst);

    bool tryAcquire(std::size_t count, TimePoint now);
    void refill(TimePoint now);

private:
    int m_rate{0};
    int m_burst{0};
    double m_tokens{0.0};
    TimePoint m_lastRefill{};
};
```

令牌桶由字节流域持有，各类别独立计时与补充；核心另持有一个心跳桶（速率按活跃数与周期动态设定）。只发不收使用所属类别的配额，与请求-应答隔离。

### 5.6 接收队列

```cpp
class ReceiveQueue
{
public:
    explicit ReceiveQueue(std::size_t capacity);

    void push(const cxx::byte_array &data);
    bool pop(cxx::byte_array &data);
    std::size_t size() const;
    bool overHighWatermark(int highPercent) const;
    bool underLowWatermark(int lowPercent) const;

private:
    std::size_t m_capacity{0};
    std::deque<cxx::byte_array> m_items;
    std::size_t m_bytes{0};
};
```

溢出策略：队列满时丢弃最旧的一条，保留最新。

### 5.7 主循环的内部成员

| 成员 | 类型 | 用途 |
| --- | --- | --- |
| `m_thread` | `std::thread` | 核心线程 |
| `m_mutex` / `m_cond` | `std::mutex` / `std::condition_variable` | 任务队列同步 |
| `m_tasks` | `std::queue<std::function<void()>>` | 跨线程任务投递 |
| `m_running` | `std::atomic<bool>` | 运行标志 |
| `m_config` | `IoConfig` | 配置副本 |
| `m_transportSets` | `std::vector<IoTransportSet *>` | 各插件的传输对象集合 |
| `m_domains` | `std::map<Iid, TrafficDomain *>` | 传输类别对应的资源约束实例表 |
| `m_orders` | `std::map<WireSeq, RequestId>` | 序号映射表 |
| `m_inflight` | `std::vector<RequestContext>` | 在途请求 |
| `m_pending` | `std::map<Iid, 分层队列>` | 按传输类别划分的待发请求 |
| `m_contexts` | `std::unordered_map<RequestId, RequestContext>` | 请求上下文索引 |
| `m_wheel` | `TimingWheel` | 时间轮 |
| `m_heartbeatBucket` | `TokenBucket` | 心跳令牌桶 |
| `m_filters` | `std::vector<IoFilter *>` | Filter 链 |
| `m_observers` | `std::vector<IoObserver *>` | 观察者列表 |
| `m_tasks_hooks` | `std::vector<IoTask *>` | 周期任务列表 |
| `m_codec` / `m_framer` | `const SequenceCodec *` / `const DataFramer *` | 单实例钩子 |
| `m_flowControl` | `IoFlowControl *` | 背压控制器 |
| `m_capabilities` | `std::map<Iid, IoCapability *>` | 能力表 |
| `m_nextRequestId` / `m_nextWireSeq` | `std::atomic<RequestId>` / `std::atomic<WireSeq>` | 编号生成器 |
| `m_pushHandler` | `PushHandler` | 推送回调，携带 `Id` 与数据 |
| `m_rttSamples` | `std::deque<Duration>` | 最近的 RTT 采样，用于估算排出速率 |

### 5.8 传输类别与资源约束域

传输类别是插件声明的资源分组标识。同一类别内的全部通道共享一套资源约束，不同类别的配额相互独立。类别标识用 `Iid` 表示，核心只维护"类别标识 → 资源约束实例"的映射，不解释标识的含义。

插件通过 `DomainSpec` 声明类别与计量方式，并可覆盖部分参数；核心据此创建资源约束实例，未被覆盖的参数采用 `IoConfig` 中的类别资源默认参数。这样参数集中可配，插件也不必重复实现配额逻辑。

资源约束域按计量方式形成两层继承结构。基类只含所有域共有的成员，子类各自封闭本类特有的资源约束。

```mermaid
classDiagram
    class TrafficDomain {
        <<abstract>>
        +id() const Iid
        +kind() const DomainKind
        +costOf(data) size_t
        +tryAcquire(size, now) bool
        +onSent(size, now) void
        +onCompleted(size, now) void
        +onReceive(data, now) void
        +onEnqueued() void
        +onDequeued() void
        #m_id Iid
        #m_windowSize int
        #m_inflight size_t
        #m_maxPending size_t
        #m_pendingCount size_t
        #m_resumePending size_t
        #m_overloaded bool
    }
    class ByteStreamDomain {
        -m_bucket TokenBucket
        -m_maxPendingBytes size_t
        -m_pendingBytes size_t
        -m_rxBytes size_t
        -m_pacingInterval Duration
        -m_lastSent TimePoint
    }
    class FrameDomain {
        -m_frameInterval Duration
        -m_lastSent TimePoint
        -m_preserveOrder bool
        -m_maxBufferedFrames size_t
    }
    TrafficDomain <|-- ByteStreamDomain
    TrafficDomain <|-- FrameDomain
```

```cpp
namespace Io
{
    class TrafficDomain
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(TrafficDomain);

        TrafficDomain(const Iid &id, int windowSize, std::size_t maxPending,
                      std::size_t resumePending);

        const Iid &id() const { return m_id; }

        virtual DomainKind kind() const = 0;
        virtual std::size_t costOf(const cxx::byte_array &data) const = 0;
        virtual bool tryAcquire(std::size_t size, TimePoint now) = 0;
        virtual void onSent(std::size_t size, TimePoint now) = 0;
        virtual void onCompleted(std::size_t size, TimePoint now) = 0;
        virtual void onReceive(const cxx::byte_array &data, TimePoint now) = 0;

        void onEnqueued();
        void onDequeued();

    protected:
        bool acquireWindow(std::size_t size, TimePoint now);

        Iid m_id{};
        int m_windowSize{0};
        std::size_t m_inflight{0};
        std::size_t m_maxPending{0};
        std::size_t m_pendingCount{0};
        std::size_t m_resumePending{0};
        bool m_overloaded{false};
    };

    class ByteStreamDomain : public TrafficDomain
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(ByteStreamDomain);

        ByteStreamDomain(const Iid &id, int windowSize, std::size_t maxPending,
                         std::size_t resumePending,
                         int tokenRate, int tokenBurst,
                         std::size_t maxPendingBytes,
                         Duration pacingInterval);

        DomainKind kind() const override;
        std::size_t costOf(const cxx::byte_array &data) const override;
        bool tryAcquire(std::size_t size, TimePoint now) override;
        void onSent(std::size_t size, TimePoint now) override;
        void onCompleted(std::size_t size, TimePoint now) override;
        void onReceive(const cxx::byte_array &data, TimePoint now) override;

    private:
        TokenBucket m_bucket;
        std::size_t m_maxPendingBytes{0};
        std::size_t m_pendingBytes{0};
        std::size_t m_rxBytes{0};
        Duration m_pacingInterval{};
        TimePoint m_lastSent{};
    };

    class FrameDomain : public TrafficDomain
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(FrameDomain);

        FrameDomain(const Iid &id, int windowSize, std::size_t maxPending,
                    std::size_t resumePending,
                    Duration frameInterval, bool preserveOrder,
                    std::size_t maxBufferedFrames);

        DomainKind kind() const override;
        std::size_t costOf(const cxx::byte_array &data) const override;
        bool tryAcquire(std::size_t size, TimePoint now) override;
        void onSent(std::size_t size, TimePoint now) override;
        void onCompleted(std::size_t size, TimePoint now) override;
        void onReceive(const cxx::byte_array &data, TimePoint now) override;

    private:
        Duration m_frameInterval{};
        TimePoint m_lastSent{};
        bool m_preserveOrder{true};
        std::size_t m_maxBufferedFrames{0};
    };
}
```

`TrafficDomain` 的 `costOf` 由子类解释：字节流域返回数据字节数，帧域恒返回 1。待发队列本身在核心侧（`m_pending` 以类别标识为键），域只持有待发**计数** `m_pendingCount`；核心在入队与出队时分别调用 `onEnqueued()` 与 `onDequeued()` 更新计数，使配额判定与队列状态同源。域实例由核心按类别标识持有：同一类别标识由多个插件声明时复用先创建的实例，实现同类通道共享配额；计量方式不同的类别标识不得共用实例，注册时校验并拒绝。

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
        const std::vector<const Io::DomainSpec *> &domainSpecs() const override;

    protected:
        virtual Io::IoTransport *createTransport(Io::Id id) = 0;

        void addCategory(Io::Id id, const Io::Iid &categoryId);
        void addDomainSpec(const Io::DomainSpec *spec);

    private:
        std::map<Io::Id, std::unique_ptr<Io::IoTransport>> m_transports;
        std::map<Io::Id, Io::Iid> m_categories;
        std::vector<const Io::DomainSpec *> m_domainSpecs;
    };
} // namespace IoBase
```

---

## 7. 通用扩展实现设计

### 7.1 Heartbeat

```cpp
namespace Io
{
    class Heartbeat : public IoCapability, public IoTask
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(Heartbeat);

        void enabled(bool value);
        void interval(const Duration &value);
        void missLimit(int value);
        void addTarget(Id id, const Endpoint &endpoint);
        void removeTarget(Id id);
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

        bool m_enabled{false};
        Duration m_interval{DEFAULT_HEARTBEAT_INTERVAL};
        int m_missLimit{DEFAULT_MISS_LIMIT};
        std::vector<Target> m_targets;
        std::function<void(Id, bool)> m_onlineHandler;
    };
} // namespace Io
```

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
    A["request() 入口<br/>记 requestDeadline<br/>生成 requestId"] --> B{"入队准入<br/>预估排队时间<br/>< 剩余预算?"}
    B -- 否 --> B1["handler 回调 Backpressure<br/>/返回空 optional"]
    B -- 是 --> C["入队所属类别的 pending<br/>写时间轮（Total）"]
    C --> D{"所属类别的<br/>窗口与配额是否足够?"}
    D -- 否 --> C
    D -- 是 --> E["出队<br/>检查 now ≥ requestDeadline ?"]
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
    A["插件线程收到字节"] --> B["追加到该通道的接收队列"]
    B --> C{"队列字节 ≥ 容量 × 高水位?"}
    C -- 是 --> D["调 pause(id) 暂停读取"]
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
    O --> Q{"队列 ≤ 低水位?"}
    P --> Q
    Q -- 是 --> R["调 resume(id) 恢复读取"]
```

### 8.4 心跳的分批发送

```mermaid
flowchart TD
    A["每拍 tick"] --> B["槽数 = 心跳周期 / Δ"]
    B --> C["batchSize = ceil(活跃数 / 槽数)"]
    C --> D["按 slot = hash(id) % 槽数 分组"]
    D --> E["取本拍的分组"]
    E --> F["逐目标判断 missed[id]"]
    F --> G{"missed ≥ missLimit?"}
    G -- 是 --> H["回调 handler(id, false)<br/>标记离线"]
    G -- 否 --> I["取心跳令牌并发心跳<br/>missed[id] += 1"]
    I --> J{"收到心跳 ACK?"}
    J -- 是 --> K["missed[id] = 0<br/>回调 handler(id, true)"]
```

### 8.5 插件加载流程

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

### 8.6 通道打开与关闭流程

```mermaid
flowchart TD
    A["open(id, endpoint)"] --> B["遍历 transportSets<br/>按 Id 找到所属集合并 transport(id)"]
    B --> C["transport->open(endpoint)"]
    C --> D{"打开成功?"}
    D -- 是 --> E["按 categoryOf(id) 绑定资源约束域<br/>注册 onData 捕获 id，转调 PushHandler(id, data)"]
    D -- 否 --> F["返回失败 Result"]

    G["close(id)"] --> H["按 Id 找到所属集合与类别"]
    H --> I["transport->close()"]
    I --> J["释放该通道的接收队列与背压状态<br/>其它通道与类别不受影响"]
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
| 令牌 | 令牌桶 | 桶销毁时消失 |
