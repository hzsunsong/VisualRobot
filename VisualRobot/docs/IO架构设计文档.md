# IO 架构设计文档

> 项目：VisualRobot
> 阶段：设计完成，尚未实现
> 适用范围：IO 模块、IoBase 模块、IoFilters 模块、LibhvPlugin 插件
> 配套文档：`docs/IO模块分步实施文档.md`

---

## 1. 文档说明

### 1.1 目的

本文档定义一套**行业无关、长期稳定、可插件扩展**的 IO 模块架构。IO 模块对外暴露冻结的接口，隐藏底层通信技术差异，使业务层只面向统一的字节读写接口编程。

### 1.2 读者

- 第一次接触本模块的开发人员：第 2、3、4 章建立整体认知。
- 实现人员：第 5、6、7 章给出接口与机制细节。
- 评审人员：第 8、9 章给出稳定性与规范性保证。

### 1.3 一句话概括

**IO 模块是唯一持有调度逻辑的核心；插件只负责一种通信技术的字节收发；所有未来扩展都通过"能力"发生，不修改已冻结的接口。**

---

## 2. 需求

### 2.1 功能性需求

| 编号 | 需求 |
| --- | --- |
| FR1 | 设计一套行业无关的 IO 抽象接口，发布后冻结，后期不修改 |
| FR2 | 每个 IO 插件只使用一种 IO 通信技术，例如 LibhvPlugin 只用 libhv |
| FR3 | 支持多 IO 同时操作，每台设备持有一个 IO 对象并独立操作 |
| FR4 | 支持一万台设备同时维持心跳，不能形成网络风暴 |
| FR5 | 发送限流：在途窗口满时，新数据进入待发送队列；槽位释放后立即补入 |
| FR6 | 待发送队列支持优先级，数字越小优先级越高 |
| FR7 | 每包数据可指定超时时间与超时次数，超时自动重传，重传对业务透明 |
| FR8 | 参数通过 `cxx::byte_array` + `cxx::byte_stream` 序列化传递 |
| FR9 | 支持请求-应答、只发不收、只收不发三种通信场景 |
| FR10 | 支持速率统计，可查询每秒收发字节数与包数 |
| FR11 | 支持在线状态通知，数据正常收发或心跳应答均视为在线 |

### 2.2 非功能性需求

| 编号 | 需求 |
| --- | --- |
| NFR1 | 行业无关：核心不认识任何业务对象，只处理字节 |
| NFR2 | 长期稳定：接口发布后冻结，新增功能不修改已有接口 |
| NFR3 | 可扩展性：新增能力、Filter、传输方式不需要改核心 |
| NFR4 | 可实施性：从 0 到 1 分步实现，每步可独立验证 |
| NFR5 | 性能：一万台设备心跳不阻塞、不风暴；单线程调度无锁 |
| NFR6 | 规范性：C++17，遵循《C++编码规范.md》 |

### 2.3 业务场景约束

| 场景 | 并发规模 | 说明 |
| --- | --- | --- |
| 单设备操作 | 1 台 | 点击列表中的设备进入操作页面 |
| 批量操作 | 最多 5 台 | 固件升级、文件传输等，业务层强制限制 |
| 心跳 | 10000 台 | 唯一需要万台并发的场景 |
| 设备发现 | 渐进增加 | 定时扫描，扫到就加入，从 10 台逐步增长到万台 |

---

## 3. 设计目标与原则

### 3.1 目标

1. **通用性**：任何通信设备都能用同一套接口表达。
2. **稳定性**：核心接口发布后冻结，永不增删改。
3. **可扩展性**：新功能通过能力、Filter、新插件接入，不修改已发布接口。
4. **可实施性**：分步实现，每步可独立验证。

### 3.2 核心原则

**扩展优先靠加能力、加 Filter、加插件，绝不往核心接口加纯虚函数。**

所有设计决策服从这一原则。

### 3.3 已确定的关键决策

| 项目 | 决策 |
| --- | --- |
| 工程结构 | Io、IoBase、IoFilters、LibhvPlugin、App 五个工程 |
| 插件机制 | Pluma-1.1，参照现有 Device 模块 |
| 第一个插件 | LibhvPlugin，基于 libhv 的 WebSocket，不实现其它插件 |
| 扩展机制 | `IoCapability` + `Iid` + `queryInterface`，参照 Device 能力机制 |
| 心跳 | 做成能力，显式 add/remove，不单独线程 |
| 超时 | 时间轮，在 IoLoop 线程内检测，不单独线程 |
| Filter | 接口在 Io，通用实现在 IoFilters 静态库，业务专用在业务工程 |
| 序列号 | 核心自动分配，通过 `ISequenceCodec` 填充与解析 |
| 粘包半包 | 核心不处理，通过 `IDataFramer` 交给业务协议层 |

---

## 4. 总体架构

### 4.1 分层结构

```mermaid
flowchart TB
    subgraph APP["App 宿主程序"]
        BIZ["业务层<br/>设备列表 / 固件升级 / 文件传输"]
        BF["业务专用 Filter<br/>（可选，编译期注入）"]
        HB["心跳能力 / 统计能力<br/>（按需注册）"]
    end

    subgraph PLUGIN["LibhvPlugin（运行时 DLL）"]
        LIOP["LibhvIoPlugin<br/>IIoPlugin 实现"]
        LSET["LibhvTransportSet"]
        LTR["LibhvTransport<br/>WebSocket 收发"]
    end

    subgraph BASE["IoBase（静态库）"]
        BT["BaseTransport<br/>状态 + 接收缓冲 + 解包"]
        BTS["BaseTransportSet<br/>按 id 缓存"]
    end

    subgraph FILTERS["IoFilters（静态库）"]
        TLS["TlsFilter"]
        CMP["CompressFilter"]
    end

    subgraph CORE["Io（核心静态库）"]
        LOOP["IoLoop<br/>线程 + 队列 + 时间轮 + 三张表 + 令牌桶"]
        PS["IoPluginSet<br/>Pluma 加载器"]
        RE["RequestEngine<br/>请求-应答 + 重传"]
        HB2["超时时间轮"]
        CAP["能力机制<br/>addCapability / queryInterface"]
    end

    subgraph COMMON["公共基础"]
        CXX["cxx<br/>byte_array / byte_stream"]
    end

    BIZ --> LOOP
    BF --> CAP
    HB --> CAP
    LOOP --> CAP
    LOOP --> RE
    LOOP --> HB2
    LOOP --> PS
    PS --> LIOP
    LIOP --> LSET
    LSET --> LTR
    LTR --> BT
    LSET --> BTS
    TLS --> CAP
    CMP --> CAP
    BT --> CXX
    LOOP --> CXX
```

### 4.2 依赖方向

```
App → IoFilters → Io → cxx
App → IoBase → Io → cxx
App → LibhvPlugin(DLL) → IoBase → Io → cxx
```

依赖严格单向，内层不感知外层。Io 模块自包含，任何项目只引入 Io 即可完成 IO 操作。

### 4.3 工程职责

| 工程 | 产出 | 加载方式 | 职责 |
| --- | --- | --- | --- |
| `Io` | 静态库 | 编译期链接 | 冻结接口 + 全部核心操作 |
| `IoBase` | 静态库 | 编译期链接 | 所有插件的公共行为 |
| `IoFilters` | 静态库 | 编译期链接 | 通用 Filter（TLS、压缩等） |
| `LibhvPlugin` | DLL | Pluma 运行时加载 | libhv WebSocket 插件 |
| `App` | 可执行程序 | — | 组装与业务 |

### 4.4 插件部署

插件 DLL 由 `POST_BUILD` 复制到 `Application/plugins/io`，由 `IoPluginSet` 运行时扫描加载，与现有 Device 插件的 `plugins/device` 机制一致。

---

## 5. 核心概念

### 5.1 三个标识

用快递物流做类比：

```mermaid
flowchart LR
    A["id<br/>收货地址<br/>设备通道号"] --> B["一个 id 对应一个 IoTransport"]
    C["requestId<br/>订单号<br/>核心生成并返回"] --> D["业务用 requestId 关联回调与取消"]
    E["wire_seq<br/>快递单号<br/>核心自动分配"] --> F["每次发送都不同，设备只认它"]
```

| 标识 | 比喻 | 生成者 | 是否对外可见 | 作用 |
| --- | --- | --- | --- | --- |
| `id` | 收货地址 | 设备列表 | 是（接口参数） | 定位 IO 通道 |
| `requestId` | 订单号 | 核心 | 是（返回值） | 关联回调、取消请求 |
| `wire_seq` | 快递单号 | 核心 | 否（藏在内部） | 线上序列号，设备匹配用 |

**序列号不通过接口参数传递**。核心分配后用 `ISequenceCodec::encode` 写入数据；收到数据后用 `ISequenceCodec::decode` 解析。序列号格式（二进制定长、变长、JSON 字段）只有业务协议层知道，由业务协议层实现这两个方法。

### 5.2 三种通信场景

```mermaid
flowchart TB
    subgraph S1["请求-应答 request()"]
        A1["分配 wire_seq<br/>记入 orders"] --> A2["进入 Inflight<br/>等 ACK"]
        A2 --> A3["ACK 到达<br/>完成 + 回调"]
    end
    subgraph S2["只发不收 sendOnly()"]
        B1["分配 wire_seq<br/>不记 orders"] --> B2["直接发出<br/>不等 ACK"]
    end
    subgraph S3["只收不发 onPush()"]
        C1["收到 Push 消息"] --> C2["不进 Inflight<br/>直接回调 handler"]
    end
```

| 场景 | 接口 | 进 Inflight | 等 ACK |
| --- | --- | --- | --- |
| 请求-应答 | `request()` | 是 | 是 |
| 只发不收 | `sendOnly()` | 否 | 否 |
| 只收不发 | `onPush()` | 否 | 否 |

### 5.3 能力（Capability）

能力是"扩展不加纯虚函数"的落地手段。每个能力有全局唯一 Iid、版本号，通过 `addCapability` 注册、`queryInterface` 获取。

```mermaid
flowchart LR
    A["业务 new 一个能力对象"] --> B["loop.addCapability(cap)"]
    B --> C{"核心按基类分流"}
    C -->|IoFilter| D["Filter 链"]
    C -->|IIoObserver| E["观察者列表"]
    C -->|IIoTask| F["周期任务 tick 列表"]
    C -->|其它| G["能力表<br/>供 queryInterface 取"]
```

核心只认识 3 个冻结基类（`IoFilter`、`IIoObserver`、`IIoTask`），具体能力接口可以无限多。

### 5.4 Filter

Filter 是字节变换，输入字节、输出字节，不关心协议语义。

| 放 IoFilters | 放业务工程 |
| --- | --- |
| TLS 加解密 | `ISequenceCodec` 实现 |
| 压缩/解压 | `IDataFramer` 实现 |
| 校验/日志 | 依赖业务协议的特殊 Filter |

**边界**：IoFilters 只放不依赖业务协议的字节变换。`ISequenceCodec` 和 `IDataFramer` 含协议语义，放业务协议层，不走 Filter 链。

---

## 6. 接口设计

### 6.1 基础类型

`io/result.h`：全工程统一的返回值语义，Device 模块复用。

```cpp
namespace Io
{
    enum class Status : uint32_t
    {
        Ok = 0,
        InvalidArgument,
        NotSupported,
        Busy,
        Timeout,
        Canceled,
        Disconnected,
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
} // namespace Io
```

`io/io_def.h`：

```cpp
namespace Io
{
    using Id = std::uint64_t;
    using RequestId = std::uint64_t;
    using WireSeq = std::uint64_t;
    using Duration = std::chrono::milliseconds;
    using TimePoint = std::chrono::steady_clock::time_point;
    using Iid = std::array<cxx::byte, 16>;

    static constexpr auto IO_PLUGIN_VERSION{1};
    static constexpr auto IO_PLUGIN_LOWEST_VERSION{0};
    static constexpr auto DEFAULT_WINDOW_SIZE{10};
    static constexpr auto DEFAULT_PRIORITY{10};
    static constexpr auto NO_TIMEOUT{Duration{0}};

    struct RequestOptions
    {
        Duration timeout{50};
        int maxRetries{3};
        int priority{DEFAULT_PRIORITY};
    };

    struct IoConfig
    {
        int windowSize{DEFAULT_WINDOW_SIZE};
        std::size_t maxPending{DEFAULT_WINDOW_SIZE * 16};
        std::size_t maxPendingBytes{64 * 1024};
        std::size_t resumePending{DEFAULT_WINDOW_SIZE * 12};
        Duration maxQueueDelay{1000};
        std::size_t maxRxBufferSize{1024 * 1024};
    };
} // namespace Io
```

说明：

- `RequestOptions::timeout` 是本包超时时间，`maxRetries` 是首次之外的重试次数，总发送次数 = `maxRetries + 1`。
- `priority` 数字越小优先级越高，默认 10。
- 不设 `deadline`，靠 `timeout + maxRetries` 判定最终失败。
- 所有时间字段用 `std::chrono`，变量名不带单位后缀。
- `maxPending`、`maxPendingBytes`、`resumePending`、`maxQueueDelay` 的取值依据见 7.4 节。

### 6.2 Endpoint

`io/endpoint.h`：虚基类 + 子类，`dynamic_cast` 取具体类型。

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

### 6.3 IoTransport 与 IoTransportSet

`io/iotransport.h`，方法顺序按生命周期：回调注入 → 启用 → 状态 → 发送 → 关闭。

```cpp
namespace Io
{
    using DataHandler = std::function<void(const cxx::byte_array &)>;

    class IoTransport
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoTransport);

        virtual void onData(const DataHandler &handler) = 0;
        virtual Io::Result open(const Endpoint &endpoint) = 0;
        virtual bool isOpen() const = 0;
        virtual Io::Result send(const cxx::byte_array &data) = 0;
        virtual Io::Result close() = 0;
    };
} // namespace Io
```

### 6.4 IoCapability 与能力接口

```cpp
namespace Io
{
    class IoCapability
    {
    public:
        virtual ~IoCapability() = default;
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

### 6.5 IIoLoop 冻结接口

方法顺序：初始化 → 能力注册 → 业务操作 → 运行控制 → 清理。

```cpp
namespace Io
{
    class IIoLoop
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IIoLoop);

        // 初始化
        virtual Io::Result initial(const IoConfig &config, IoTransportSet *transportSet) = 0;

        // 能力注册：两个固定介入点 + 一个统一能力入口
        virtual void addFilter(IoFilter *filter) = 0;
        virtual void addObserver(IIoObserver *observer) = 0;
        virtual bool addCapability(IoCapability *capability) = 0;
        virtual bool removeCapability(IoCapability *capability) = 0;
        virtual IoCapability *queryInterface(const Iid &iid) = 0;
        virtual const IoCapability *queryInterface(const Iid &iid) const = 0;

        // 业务操作：三种场景
        virtual RequestId request(Id id, const cxx::byte_array &data,
                                  const RequestOptions &options,
                                  const CompletionHandler &handler) = 0;
        virtual void sendOnly(Id id, const cxx::byte_array &data) = 0;
        virtual void onPush(const DataHandler &handler) = 0;
        virtual void cancel(RequestId requestId) = 0;

        // 运行控制
        virtual void run() = 0;
        virtual void stop() = 0;
        virtual bool isRunning() const = 0;

        // 清理
        virtual Io::Result cleanup() = 0;
    };

    template <typename T>
    T *queryInterface(IIoLoop *loop)
    {
        return static_cast<T *>(loop->queryInterface(T::IID));
    }
} // namespace Io
```

说明：

- `queryInterface` 返回 `IoCapability *`，不是 `void *`，类型安全。
- `IoTransportSet *` 与 `IoFilter *` 是非 const 指针的合理例外：`transport(id)` 是懒创建写缓存，`IoFilter` 的 `onSend/onReceive` 是有状态操作。
- 心跳、统计、限流策略全部是能力，不在 `IIoLoop` 上堆方法。

### 6.6 协议层扩展接口

```cpp
namespace Io
{
    class ISequenceCodec
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(ISequenceCodec);

        virtual bool encode(cxx::byte_array &data, WireSeq seq) const = 0;
        virtual bool decode(const cxx::byte_array &data, WireSeq &seq) const = 0;
    };

    class IDataFramer
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IDataFramer);

        virtual std::size_t split(const cxx::byte_array &buffer,
                                  std::vector<cxx::byte_array> &frames,
                                  std::size_t &consumed) const = 0;
    };
} // namespace Io
```

`encode` 把序列号写入数据，`decode` 从数据读出序列号；`split` 把字节流切成完整帧，返回帧列表与消费字节数。两者由业务协议层实现，通过 `addCapability` 注册。

### 6.7 观察者接口

```cpp
namespace Io
{
    class IIoObserver
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IIoObserver);

        virtual void onSent(Id id, std::size_t bytes) = 0;
        virtual void onReceived(Id id, std::size_t bytes) = 0;
        virtual void onRetried(Id id, WireSeq seq) = 0;
        virtual void onTimeout(Id id, RequestId requestId) = 0;
        virtual void onBackpressure(Id id) = 0;
        virtual void onConnected(Id id) = 0;
        virtual void onDisconnected(Id id) = 0;
    };
} // namespace Io
```

### 6.8 IIoPlugin（Pluma 契约）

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

插件生命周期与现有 Device 插件一致：`initial()` → `transportSet()` → `cleanup()`。

---

## 7. 关键机制

### 7.1 序列号与幂等

设备要求每次序列号唯一，重复序列号丢弃；ACK 只回序列号。核心用一张 `orders` 表把序列号翻译回业务请求。

```mermaid
sequenceDiagram
    participant B as 业务层
    participant C as 核心引擎
    participant D as 设备

    B->>C: request(id=1, data, options) 生成 requestId=5
    C->>C: wire_seq=10 → orders{10:5}
    C->>D: data(含 seq=10)
    Note over C: 超时，maxRetries 未用完
    C->>C: wire_seq=11 → orders{11:5}
    C->>D: data(含 seq=11)
    D-->>C: ACK(seq=11)
    C->>C: 查 orders → requestId=5 → 回调成功
    C->>C: 遍历 orders 删除所有 value=5 的项
    D-->>C: 迟到 ACK(seq=10)
    C->>C: orders 查不到 → 丢弃，不回调
```

**为什么只用一张表**：全局窗口 10，每包最多发 `maxRetries+1` 次（默认 4 次），`orders` 最多 40 条。清理时遍历 40 条的成本可忽略，不需要第二张反向表。删除所有 value 相同的项后，迟到 ACK 自然查不到，业务回调只触发一次。

### 7.2 请求-应答与重传

```mermaid
flowchart TD
    A["request() 入队 Pending"] --> B{"空闲槽位>0<br/>且令牌足够?"}
    B -- 否 --> C["等待"]
    B -- 是 --> D["分配 wire_seq<br/>encode 填序列号<br/>send 发出"]
    D --> E["记录 deadline=now+timeout<br/>进 Inflight + 时间轮"]
    E --> F{"时间轮到期?"}
    F -- 否 --> G["等 ACK"]
    F -- 是 --> H{"retryCount < maxRetries?"}
    H -- 是 --> I["wire_seq+1<br/>retryCount+1<br/>重新编码发送"]
    I --> E
    H -- 否 --> J["回调 Timeout<br/>释放槽位<br/>补入新请求"]
    G --> K{"收到 ACK?"}
    K -- 是 --> L["decode 解析序列号<br/>查 orders<br/>完成 + 回调"]
    L --> M["清理 orders<br/>释放槽位<br/>补入新请求"]
```

重传对业务透明：业务只收到一次成功回调或一次超时回调，中间的序列号变化、重传次数累加全部在核心内部完成。

### 7.3 超时检测（时间轮）

不使用单独的超时检测线程。发包时记录绝对截止时间 `deadline = now + timeout`，放入时间轮；IoLoop 每轮扫描时间轮处理到期包。

```mermaid
flowchart LR
    A["发包<br/>deadline=now+timeout"] --> B["放入时间轮槽位"]
    C["IoLoop 每轮"] --> D["扫描时间轮"]
    D --> E{"有到期包?"}
    E -- 是 --> F["检查 retryCount"]
    E -- 否 --> G["继续其它任务"]
    F --> H{"可重试?"}
    H -- 是 --> I["重传 + 重新入轮"]
    H -- 否 --> J["超时失败"]
```

| 方案 | 线程 | 同步 | 精度 |
| --- | --- | --- | --- |
| 独立检测线程 + 轮询算差 | 额外一个 | 需加锁保护发送表 | 轮询间隔决定 |
| 时间轮（本方案） | 复用 IoLoop | 单线程无锁 | tick 间隔决定 |

### 7.4 限流（三层）

```mermaid
flowchart TB
    subgraph L1["第一层：窗口（并发数）"]
        A1["全局窗口 10<br/>RFC 6928 默认值"]
        A2["每会话上限<br/>max(1, 10/activeCount)"]
        A3["会话轮询派发"]
    end
    subgraph L2["第二层：令牌桶（业务速率）"]
        B1["按包/字节计数"]
        B2["重传也消耗令牌"]
    end
    subgraph L3["第三层：心跳令牌桶"]
        C1["独立桶，速率=活跃数/周期"]
        C2["与业务隔离"]
    end
    L1 --> L2 --> L3
```

| 机制 | 控制什么 | 默认值 |
| --- | --- | --- |
| 全局窗口 | 同时在途包数 | 10，可通过配置修改 |
| 每会话上限 | 单设备不超过 `max(1, 10/activeCount)` | 动态计算 |
| 业务令牌桶 | 业务发送速率 | 按配置 |
| 心跳令牌桶 | 心跳发送速率 | 活跃数 / 心跳周期 |

### 7.4.1 超时计时起点

RTO 从**数据包真正发出的时刻**开始计算，不从入队时刻计算。这与 TCP、QUIC、KCP 一致：只有发出去的包才存在"未收到应答"，排队期间没有应答可等；若把排队时间计入 RTO，会把本地排队慢误判成网络超时，RTT 采样也会失真。

发包时记录 `deadline = now + timeout` 并放进时间轮；每次重传重新计算 `deadline`。排队时间由 7.4.2 节的队列约束单独控制。

### 7.4.2 Pending 队列容量

队列大小按 Little's Law 推导：

```
排出速率 = windowSize / RTT
队列深度 = 排出速率 × 可接受排队延迟
```

以窗口 10、RTT 50ms、可接受排队延迟 1 秒为例：排出速率 = 10 / 0.05 = 200 包/秒，队列深度 = 200 包。默认取 `maxPending = windowSize × 16 = 160`（约 0.8 秒排队延迟），保守一档。

采用三重限制，不只用包数：

| 限制 | 默认值 | 作用 |
| --- | --- | --- |
| `maxPending` | `windowSize × 16` | 包数上限，控制调度开销 |
| `maxPendingBytes` | 64KB（Netty 高水位默认值） | 字节上限，控制内存 |
| `maxQueueDelay` | 1 秒 | 排队年龄上限，防止包在队列里 indefinitely 等待 |

任一限制触发即返回 `Backpressure`；降到 `resumePending`（`windowSize × 12`）才恢复接收，避免阈值抖动。

出队时检查排队年龄：`now - enqueueTime > maxQueueDelay` 的包直接判 `Timeout`、不发送，避免白发。

队列效率与时间轮解耦：入队时把 deadline 写入时间轮，到期直接拿到超时请求，**不需要遍历 Pending 队列**，因此队列大小不影响 IoLoop 的超时检测开销。

### 7.5 心跳能力

心跳做成能力 `IHeartbeat`（继承 `IIoTask` + `IoCapability`），由业务显式管理设备列表。

```mermaid
flowchart TB
    A["业务层"] -->|addTarget| B["心跳设备列表"]
    A -->|removeTarget| B
    A -->|固件升级开始| R["removeTarget<br/>停止该设备心跳<br/>不报离线"]
    A -->|固件升级结束| R2["addTarget<br/>恢复心跳"]
    B --> C["时间轮分槽<br/>slot=hash(id)%槽数"]
    C --> D["每拍逐台判断 missed[id]"]
    D --> E{"missed >= missLimit?"}
    E -- 是 --> F["回调在线状态 handler(id,false)"]
    E -- 否 --> G["发心跳<br/>missed[id]+1"]
    G --> H{"收到心跳 ACK?"}
    H -- 是 --> I["missed[id]=0<br/>回调 handler(id,true)"]
```

要点：

- 默认关闭，`enabled(false)` 时不启用心跳。
- 槽数 = `heartbeatInterval / tick间隔`，动态计算，不写死。
- 每批包数 = `ceil(活跃设备数 / 槽数)`，随设备增加动态变化。
- 连续 `missLimit`（默认 5）拍无 ACK 判离线。
- `removeTarget` 只停止心跳，**不触发离线回调**——设备在忙，不是掉线。
- 在线状态统一走 `handler(id, bool)`：数据正常收发、心跳 ACK 都回调在线。
- 心跳不进业务窗口、不进业务令牌桶、不进三张表；有独立令牌桶，双保险防风暴。

### 7.6 粘包与半包

核心不认识协议帧格式。每个 `IoTransport` 持有一个接收缓冲区，收到数据后追加、调用 `IDataFramer::split` 解包，可能解出多包或零包。

```mermaid
flowchart TD
    A["插件线程收到字节"] --> B["onData(data) → post 到 IoLoop"]
    B --> C["追加到 m_rxBuffer"]
    C --> D["framer.split(m_rxBuffer, frames, consumed)"]
    D --> E["erase 已消费字节"]
    E --> F{"解出帧数"}
    F -- 0 帧 --> G["半包，等下次数据"]
    F -- 1 或多帧 --> H["逐帧 decode 提取序列号"]
    H --> I["查 orders → 完成 / 丢弃 / Push"]
```

- 解出 0 帧且 `consumed=0` → 半包，缓冲区保留。
- 解出多帧 → 逐帧处理。
- `maxRxBufferSize` 限制缓冲区上限，防止对端只发半包导致内存无限增长。
- WebSocket 自带消息边界，一帧即一包，但接口统一保留，便于后续接入 TCP 插件。

### 7.7 能力发现与扩展

```mermaid
flowchart TB
    A["业务创建一个能力对象"] --> B["loop.addCapability(cap)"]
    B --> C["按 dynamic_cast 分流"]
    C -->|IoFilter| D1["Filter 链"]
    C -->|IIoObserver| D2["观察者列表"]
    C -->|IIoTask| D3["周期任务列表"]
    C -->|其它| D4["能力表"]
    D4 --> E["业务 queryInterface&lt;T&gt;(loop) 取回"]
```

能力演进规则：

- 一个 Iid 发布后冻结，永不修改。
- 能力升级发新 Iid，共享 `familyName`；老 Iid 继续实现。
- 不认识的能力返回 nullptr，优雅降级。

### 7.8 Filter 链

```mermaid
flowchart LR
    subgraph TX["发送方向"]
        T1["业务 data"] --> T2["IoFilter::onSend<br/>加密/压缩"]
        T2 --> T3["IoTransport::send"]
    end
    subgraph RX["接收方向"]
        R1["IoTransport 收到"] --> R2["post → handleData"]
        R2 --> R3["IoFilter::onReceive<br/>解密/解压"]
        R3 --> R4["framer.split + codec.decode"]
    end
```

- `onReceive` 在 `handleData` 调用，不在 `onData` 调用——Filter 有状态，必须在 IoLoop 线程操作。
- 通用 Filter（TLS、压缩）在 IoFilters 静态库，编译期注册。
- 业务专用 Filter 在业务工程，编译期注册。

### 7.9 线程模型

```mermaid
sequenceDiagram
    participant B as 业务线程
    participant L as IoLoop 线程
    participant P as 插件线程

    B->>L: request() → post
    L->>L: 派发、超时扫描、Filter、回调
    L->>P: transport.send(data)
    P->>P: WebSocket 异步发送
    P->>L: notifyData(data) → post
    L->>L: handleData → 解包 → 路由
```

**IoLoop 线程是唯一的状态修改者**。外部线程（业务、插件）通过 `post` 把任务投递进来，不直接修改核心状态。核心的队列、三张表、时间轮、令牌桶全部单线程访问，无锁。

---

## 8. 稳定性与扩展性保证

1. `IIoLoop`、`IoTransport`、`IoTransportSet`、`IoFilter`、`IIoPlugin` 的虚函数发布后冻结，永不增删改、永不改签名、永不改顺序。
2. 新功能通过能力、Filter、新插件接入，不修改已发布接口。
3. 能力演进发新 Iid，老 Iid 继续实现，共享 `familyName`。
4. 跨模块只返回 `Io::Result`，不抛异常；可能抛异常的库调用由业务层 try-catch 捕获。
5. ABI 版本握手用 Pluma 的 `PLUMA_PROVIDER_SOURCE(..., IO_PLUGIN_VERSION, IO_PLUGIN_LOWEST_VERSION)`。
6. 时间字段一律 `std::chrono`，名字不带单位。
7. 字节操作一律 `cxx::byte` / `cxx::byte_array` / `cxx::byte_stream`。
8. 插件只使用一种 IO 技术，LibhvPlugin 内不许出现 asio、Qt 等其它库。
9. 发布前跑稳定性回归：v1 插件二进制交给 v2 宿主，加载成功且 v1 方法正常；对已发布头文件做哈希比对，改动即构建失败。

---

## 9. 编码规范检查清单

依据《C++编码规范.md》（C++17）：

- [ ] 文件头英文 Doxygen，`@file` 只写文件名。
- [ ] 包含保护用宏 `IO_XXX_H`，禁止 `#pragma once`，`#endif` 后写注释。
- [ ] 包含顺序：标准库 → 第三方 → 项目其他 → 自身头文件。
- [ ] 类型 PascalCase，函数/变量 lowerCamelCase，成员 `m_` 前缀，常量 UPPER_SNAKE_CASE（`static constexpr auto`）。
- [ ] getter/setter 不用 get/set 前缀。
- [ ] 五法则逐一确认，含资源句柄的对象禁用拷贝。
- [ ] 基础类型按值传，对象用 `const T &`，需修改用 `T &`，指针用 `const T *`（合理例外注明原因）。
- [ ] 指针/引用写法 `Type *ptr`、`Type &ref`。
- [ ] `.cpp` 用完全限定名平铺定义，禁止 namespace 块；辅助函数普通全局，不加 static、不用匿名命名空间。
- [ ] 业务失败用返回值，不用异常；容器清理用 `cxx::free`。
- [ ] 注释全英文 Doxygen，不机械翻译。
- [ ] 4 空格缩进，花括号独占一行，一行一语句，枚举值一行一个，行宽 ≤ 120。

---

## 10. 完整接口清单

### Io 模块

| 类型 | 文件 | 说明 |
| --- | --- | --- |
| `Io::Status` / `Io::Result` | `io/result.h` | 统一状态码与返回值 |
| `Io::Id` / `RequestId` / `WireSeq` / `Iid` / `Duration` | `io/io_def.h` | 基础类型 |
| `Io::RequestOptions` / `IoConfig` | `io/io_def.h` | 请求选项与全局配置 |
| `Io::Endpoint` 及子类 | `io/endpoint.h` | 连接端点 |
| `Io::IoTransport` | `io/iotransport.h` | 字节传输接口 |
| `Io::IoTransportSet` | `io/iotransportset.h` | 传输查找与创建 |
| `Io::IoCapability` / `Version` / `CapabilityInfo` | `io/iocapability.h` | 能力基类与描述 |
| `Io::IoFilter` | `io/iofilter.h` | 数据变换接口 |
| `Io::IIoObserver` | `io/iobserver.h` | 事件观察接口 |
| `Io::IIoTask` | `io/iitask.h` | 周期任务接口 |
| `Io::ISequenceCodec` | `io/isequencecodec.h` | 序列号编解码 |
| `Io::IDataFramer` | `io/idataframer.h` | 数据帧切分 |
| `Io::IIoLoop` | `io/ioloop.h` | 业务主接口（冻结） |
| `Io::IIoPlugin` | `io/iioplugin.h` | Pluma 插件契约 |
| `Io::IoPluginSet` | `io/iopluginset.h` | 插件加载器 |

### IoBase 模块

| 类型 | 文件 | 说明 |
| --- | --- | --- |
| `IoBase::BaseTransport` | `iobase/basetransport.h` | 状态、handler、接收缓冲、解包 |
| `IoBase::BaseTransportSet` | `iobase/basetransportset.h` | 按 id 缓存 |

### IoFilters 模块

| 类型 | 文件 | 说明 |
| --- | --- | --- |
| `Io::TlsFilter` | `iofilters/tlsfilter.h` | TLS 加解密 |
| `Io::CompressFilter` | `iofilters/compressfilter.h` | 压缩解压 |

### 能力接口

| 类型 | 说明 |
| --- | --- |
| `IHeartbeat` | 心跳能力，显式 add/remove + 在线回调 |
| `IRateStatistic` | 速率统计能力，采集 + 查询 |

### LibhvPlugin 插件

| 类型 | 说明 |
| --- | --- |
| `LibhvIoPlugin` | 插件入口 |
| `LibhvTransportSet` | 传输集合 |
| `LibhvTransport` | WebSocket 传输实现 |

---

## 结语

本架构的核心原则只有一句：**核心接口永远冻结的最小集合，所有变化都通过能力、Filter、插件发生。**

按配套文档《IO模块分步实施文档.md》从 0 到 1 实现，每步独立验证，最终达成长期稳定的目标。
