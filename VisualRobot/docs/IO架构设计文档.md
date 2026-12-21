# IO 模块架构设计文档

## 1. 文档说明

### 1.1 本文档解决什么问题

通信程序的调用方代码，往往和具体的通信技术（WebSocket、TCP、串口）紧紧绑在一起。换一种通信技术，调用方代码就要重写一遍。本文档定义一套 IO 模块，把"字节怎么收发"和"收发之后怎么处理"分开：

- 调用方只面对一套稳定的字节读写接口，不关心底层用的是 WebSocket 还是 TCP。
- 通信技术以插件形式提供，每种插件只用一种通信技术。
- 调度、限流、超时、重传这些共性逻辑集中在核心，所有插件共享。
- 接口一旦发布就冻结，未来增加功能不改动已有接口。

### 1.2 读者与阅读路线

| 读者 | 建议阅读 |
| --- | --- |
| 第一次接触本模块 | 第 2、3、4 章建立整体认知，第 5 章理解核心概念 |
| 实现人员 | 第 6 章看接口定义，第 7 章看运行机制 |
| 评审人员 | 第 8 章看稳定性保证，第 9 章看完整接口清单 |

### 1.3 一句话概括

IO 模块是唯一持有调度逻辑的核心；插件只负责一种通信技术的字节收发；所有扩展通过"钩子"和"能力"两种机制接入，不修改已冻结的接口。

---

## 2. 需求

### 2.1 功能性需求

| 编号 | 需求 |
| --- | --- |
| FR1 | 行业无关的 IO 抽象接口，发布后冻结，后期不修改 |
| FR2 | 每个 IO 插件只使用一种通信技术 |
| FR3 | 支持多 IO 同时操作，每个通道持有一个 IO 对象并独立操作 |
| FR4 | 支持 M 个目标同时维持心跳（M 默认见 2.4），不形成网络风暴 |
| FR5 | 发送限流：在途窗口满时，新数据进入待发送队列；槽位释放后立即补入 |
| FR6 | 待发送队列按优先级调度，数字越小优先级越高；同时保证低优先级请求不被饿死 |
| FR7 | 每包数据可指定超时时间与重试次数，超时自动重传，重传对调用方透明 |
| FR8 | 超时以调用方为基准：从发起请求开始计时，到收到最终结果为止 |
| FR9 | 参数通过 `cxx::byte_array` + `cxx::byte_stream` 序列化传递 |
| FR10 | 支持请求-应答、只发不收、只收不发三种通信场景 |
| FR11 | 支持速率统计，可查询每秒收发字节数与包数 |
| FR12 | 支持在线状态通知，数据正常收发或心跳应答均视为在线 |

### 2.2 非功能性需求

| 编号 | 需求 |
| --- | --- |
| NFR1 | 行业无关：核心不认识任何上层对象，只处理字节 |
| NFR2 | 长期稳定：接口发布后冻结，新增功能不修改已有接口 |
| NFR3 | 可扩展性：新增钩子、能力、传输方式不需要改核心 |
| NFR4 | 可实施性：从 0 到 1 分步实现，每步可独立验证 |
| NFR5 | 性能：M 个目标心跳不阻塞、不风暴；单线程调度无锁 |
| NFR6 | 规范性：C++17，遵循《C++编码规范.md》 |

### 2.3 并发场景约束

| 场景 | 并发规模 | 说明 |
| --- | --- | --- |
| 单通道操作 | 1 个 | 对单个通道发起请求 |
| 批量操作 | 少量并发 | 大包传输等长任务，由调用方限制并发数 |
| 心跳 | M 个（默认见 2.4） | 唯一需要大规模并发的场景 |
| 目标发现 | 渐进增加 | 定时扫描，扫到就加入，从少量增长到 M |

长任务与短超时请求并存是调度的关键考验：大包长任务超时时间长、优先级高，会把在途窗口占满；此时短超时请求必须在自己的预算内得到结果，不能等长任务结束。第 7 章的调度与超时机制专门解决这个问题。

### 2.4 符号约定

文中用符号表达通用规律，默认值写成具体数字并集中定义在 `io_def.h` 的 `DEFAULT_*` 常量中，可修改。`μ`、`RTT`、`D`、`B`、`r` 是运行期推导量，不定义为常量。

| 符号 | 含义 | 默认值常量 | 默认值 |
| --- | --- | --- | --- |
| `N` | 在途窗口大小（`windowSize`） | `DEFAULT_WINDOW_SIZE` | 10 |
| `M` | 维持心跳的目标数量 | `DEFAULT_MAX_TARGETS` | 10000 |
| `T` | 单次发送超时（`timeout`） | `DEFAULT_TIMEOUT` | 50ms |
| `K` | 最大重试次数（`maxRetries`） | `DEFAULT_MAX_RETRIES` | 3 |
| `W` | 时间轮槽数 | `DEFAULT_WHEEL_SLOTS` | 256 |
| `Δ` | 时间轮每拍间隔 | `DEFAULT_TICK_INTERVAL` | 1ms |
| `missLimit` | 心跳离线判定拍数 | `DEFAULT_MISS_LIMIT` | 5 |
| 心跳周期 | 心跳发送周期 | `DEFAULT_HEARTBEAT_INTERVAL` | 30s |
| `μ` | 窗口排出速率 | 运行期推导，见 7.6 节 | — |
| `RTT` | 往返时间 | 运行期实测，见 7.6 节 | — |

---

## 3. 设计目标与原则

### 3.1 目标

1. **通用性**：任何通信设备都能用同一套接口表达。
2. **稳定性**：核心接口发布后冻结，永不增删改。
3. **可扩展性**：新功能通过钩子、能力、新插件接入，不修改已发布接口。
4. **可实施性**：分步实现，每步可独立验证。

### 3.2 核心原则

扩展优先靠加钩子、加能力、加插件，不往冻结接口加纯虚函数。所有设计决策服从这一原则。

### 3.3 设计决策一览

| 项目 | 决策 |
| --- | --- |
| 工程结构 | Io、IoBase、IoFilters、IoCapacities、LibhvPlugin、主工程 |
| 插件机制 | Pluma-1.1 运行时加载 |
| 第一个插件 | LibhvPlugin，基于 libhv 的 WebSocket，暂不实现其它插件 |
| 扩展机制 | 钩子（核心主动调用）与能力（调用方查询调用）两类，各自独立入口 |
| 超时 | 调用方总预算 + 单次尝试超时两个时钟；时间轮检测，不单独线程 |
| 调度 | 分层优先级 + 层内截止期排序 + 老化 + 紧急插队 + 入队准入 |
| 心跳 | 做成能力，显式增删，不单独线程 |
| Filter | 接口在 Io，通用实现在 IoFilters，专用实现在调用方工程 |
| 序列号 | 核心自动分配，通过 `SequenceCodec` 填充与解析 |
| 粘包半包 | 核心不处理，通过 `DataFramer` 交给协议层 |

---

## 4. 总体架构

### 4.1 分层结构

```mermaid
flowchart TB
    subgraph MAIN["主工程"]
        BIZ["调用方代码<br/>通道管理 / 长任务 / 短命令"]
        BF["专用 Filter<br/>编译期注入"]
        CAPB["心跳 / 统计能力<br/>按需注册"]
    end

    subgraph PLUGIN["LibhvPlugin（运行时 DLL）"]
        LIOP["LibhvIoPlugin<br/>IIoPlugin 实现"]
        LSET["LibhvTransportSet"]
        LTR["LibhvTransport<br/>WebSocket 收发"]
    end

    subgraph BASE["IoBase（动态库）"]
        BT["BaseTransport<br/>状态 + 接收缓冲 + 解包"]
        BTS["BaseTransportSet<br/>按 id 缓存"]
    end

    subgraph FILTERS["IoFilters（静态库）"]
        TLS["TlsFilter"]
        CMP["CompressFilter"]
    end

    subgraph CAPS["IoCapacities（静态库）"]
        HB["Heartbeat"]
        RS["RateStatistic"]
    end

    subgraph CORE["Io（核心动态库）"]
        LOOP["IoLoop<br/>线程 + 队列 + 时间轮 + 三张表 + 令牌桶"]
        PS["IoPluginSet<br/>插件加载器"]
        RE["RequestEngine<br/>请求应答 + 重传 + 调度"]
        TW["超时时间轮"]
        HOOK["钩子注册<br/>Filter / Observer / Task / Codec / Framer"]
        CAP["能力注册与查询<br/>addCapability / queryInterface"]
    end

    subgraph COMMON["公共基础"]
        CXX["cxx<br/>byte_array / byte_stream"]
    end

    BIZ --> LOOP
    BF --> HOOK
    CAPB --> CAP
    CAPB --> HOOK
    LOOP --> CAP
    LOOP --> HOOK
    LOOP --> RE
    LOOP --> TW
    LOOP --> PS
    PS --> LIOP
    LIOP --> LSET
    LSET --> LTR
    LTR --> BT
    LSET --> BTS
    TLS --> HOOK
    CMP --> HOOK
    HB --> CAP
    HB --> HOOK
    RS --> CAP
    RS --> HOOK
    BT --> CXX
    LOOP --> CXX
```

### 4.2 依赖方向

```
主工程 → IoFilters → Io → cxx
主工程 → IoCapacities → Io → cxx
主工程 → IoBase → Io → cxx
主工程 → LibhvPlugin(DLL) → IoBase → Io → cxx
```

依赖严格单向，内层不感知外层。Io 模块自包含，只引入 Io 即可完成 IO 操作。

### 4.3 工程职责

| 工程 | 产出 | 加载方式 | 职责 |
| --- | --- | --- | --- |
| `Io` | 动态库 | 运行时链接 | 冻结接口、调度引擎、超时、限流 |
| `IoBase` | 动态库 | 运行时链接 | 所有插件共用的状态管理与接收缓冲 |
| `IoFilters` | 静态库 | 编译期链接 | 通用 Filter：TLS 加解密、压缩解压 |
| `IoCapacities` | 静态库 | 编译期链接 | 通用能力：心跳、速率统计 |
| `LibhvPlugin` | DLL | 运行时加载 | libhv WebSocket 插件 |
| 主工程 | 可执行程序 | — | 组装与调用 |

### 4.4 插件部署

插件 DLL 在构建后由 `POST_BUILD` 复制到 `plugins/io` 目录，由 `IoPluginSet` 运行时扫描加载。插件目录按类型划分子目录，IO 插件统一放在 `io` 子目录，与其它类型插件互不干扰。

---

## 5. 核心概念

理解下面四组概念，就理解了整个模块的设计。

### 5.1 三个标识

用快递物流做类比：

```mermaid
flowchart LR
    A["id<br/>收货地址<br/>通道号"] --> B["一个 id 对应一个 IoTransport"]
    C["requestId<br/>订单号<br/>核心生成并返回"] --> D["调用方用 requestId 关联回调与取消"]
    E["wire_seq<br/>快递单号<br/>核心自动分配"] --> F["每次发送都不同，对端只认它"]
```

| 标识 | 比喻 | 生成者 | 对外可见 | 作用 |
| --- | --- | --- | --- | --- |
| `id` | 收货地址 | 通道列表 | 是（接口参数） | 定位 IO 通道 |
| `requestId` | 订单号 | 核心 | 是（返回值） | 关联回调、取消请求 |
| `wire_seq` | 快递单号 | 核心 | 否（藏在内部） | 线上序列号，对端匹配用 |

序列号不通过接口参数传递。核心分配后用 `SequenceCodec::encode` 写入数据；收到数据后用 `SequenceCodec::decode` 解析。序列号格式（二进制定长、变长、JSON 字段）只有协议层知道，由协议层实现这两个方法。

### 5.2 三种通信场景

| 场景 | 接口 | 进 Inflight | 等 ACK | 有超时重传 | 数据出口 |
| --- | --- | --- | --- | --- | --- |
| 请求-应答 | `request()` | 是 | 是 | 是 | `CompletionHandler` 的 `data` 参数 |
| 只发不收 | `sendOnly()` | 否 | 否 | 否 | 无 |
| 只收不发 | `onPush()` | 否 | 否 | 否 | `DataHandler` 的 `data` 参数 |

`request()` 适合"下发命令并等待对端确认"的场景；`sendOnly()` 适合"通知类消息，发了就算"；`onPush()` 适合"对端主动上报"。

### 5.3 两个时钟

超时机制用两个时钟，分别服务调用方和核心内部。这是理解超时与重传的关键。

| 时钟 | 起点 | 长度 | 作用 | 是否变化 |
| --- | --- | --- | --- | --- |
| `requestDeadline` | 调用 `request()` 的时刻 | `T × (K + 1)` | 调用方的总预算，决定最晚什么时候拿到结果 | 全程不变 |
| `attemptDeadline` | 每次实际发送的时刻 | `T` | 单次发送尝试的超时，决定是否重传 | 每次重传重新计算 |

调用方发起请求，关心的总等待时间是 `requestDeadline`。核心内部为了把一次请求拆成 `K + 1` 次发送尝试，还需要 `attemptDeadline`。用符号表示：`requestDeadline = T × (K + 1)`，四次尝试的 `attemptDeadline` 依次为 `T`、`2T`、`3T`、`4T`；代入默认值 `T = 50ms`、`K = 3`，得到总预算 200ms，四次尝试的截止时刻依次为 50ms、100ms、150ms、200ms。

两个时钟的关系：

- `requestDeadline` 是最终期限，无论请求处在排队还是在途，一旦到达就结束请求并回调超时。
- `attemptDeadline` 驱动重传，每次发送重新计算，但不会越过 `requestDeadline`。
- 请求在排队阶段的计时靠 `requestDeadline`——请求还没发出，`attemptDeadline` 尚不存在，但调用方的等待已经开始，所以排队时间计入总预算。这保证了一个排队中的请求不会因为窗口长期被占而无限等待。

### 5.4 两类扩展

模块提供两类扩展机制，区分标准是"谁主动调用谁"。

| 类型 | 谁主动 | 语义 | 典型例子 | 注册入口 |
| --- | --- | --- | --- | --- |
| 钩子 | 核心主动调用扩展 | 核心在流程的特定节点调用钩子的方法 | Filter、Observer、Task、Codec、Framer | `addFilter` / `addObserver` / `addTask` / `addSequenceCodec` / `addDataFramer` |
| 能力 | 调用方主动查询扩展 | 调用方取回能力对象后自己调用其方法 | 心跳、速率统计 | `addCapability` + `queryInterface` |

用工厂流水线类比：钩子是流水线上的工位，产品经过时自动被加工，核心决定什么时候调用；能力是服务台，调用方需要时主动去取服务。

一个对象可以同时扮演两种角色。例如心跳能力既是能力（调用方查询后调用 `addTarget`），内部又需要周期执行（核心每拍调用它的 `tick`）。这类对象同时实现 `IoCapability` 和对应的钩子接口，注册时分别走两个入口。

钩子接口与服务型能力是两套独立机制。钩子接口不继承 `IoCapability`，各自有独立的注册入口。

---

## 6. 接口设计

### 6.1 基础类型

定义按文件分工：常量与类型别名放 `io_def.h`，简单结构体与枚举放 `io_types.h`，类各自单独建文件，遵循《C++编码规范.md》2.5 节。

`io/io_def.h`：类型别名、函数类型、全部常量。

```cpp
namespace Io
{
    using Id = std::uint64_t;
    using RequestId = std::uint64_t;
    using WireSeq = std::uint64_t;
    using Duration = std::chrono::milliseconds;
    using TimePoint = std::chrono::steady_clock::time_point;
    using Iid = std::array<cxx::byte, 16>;

    using CompletionHandler = std::function<void(RequestId, const Result &, const cxx::byte_array &)>;
    using DataHandler = std::function<void(const cxx::byte_array &)>;

    static constexpr auto IO_PLUGIN_VERSION{1};
    static constexpr auto IO_PLUGIN_LOWEST_VERSION{0};
    static constexpr auto DEFAULT_WINDOW_SIZE{10};
    static constexpr auto DEFAULT_PRIORITY{10};
    static constexpr auto DEFAULT_TIMEOUT{Duration{50}};
    static constexpr auto DEFAULT_MAX_RETRIES{3};
    static constexpr auto DEFAULT_MAX_PENDING{DEFAULT_WINDOW_SIZE * 16};
    static constexpr auto DEFAULT_MAX_PENDING_BYTES{64 * 1024};
    static constexpr auto DEFAULT_RESUME_PENDING{DEFAULT_WINDOW_SIZE * 12};
    static constexpr auto DEFAULT_MAX_QUEUE_DELAY{Duration{1000}};
    static constexpr auto DEFAULT_AGING_THRESHOLD{Duration{25}};
    static constexpr auto DEFAULT_URGENT_MARGIN{Duration{10}};
    static constexpr auto DEFAULT_MAX_RX_BUFFER_SIZE{1024 * 1024};
    static constexpr auto DEFAULT_WHEEL_SLOTS{256};
    static constexpr auto DEFAULT_TICK_INTERVAL{Duration{1}};
    static constexpr auto DEFAULT_MAX_TARGETS{10000};
    static constexpr auto DEFAULT_MISS_LIMIT{5};
    static constexpr auto DEFAULT_HEARTBEAT_INTERVAL{Duration{30000}};
    static constexpr auto INVALID_REQUEST_ID{0};
} // namespace Io
```

`io/io_types.h`：状态码枚举与纯数据结构体。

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
        int windowSize{DEFAULT_WINDOW_SIZE};
        std::size_t maxPending{DEFAULT_MAX_PENDING};
        std::size_t maxPendingBytes{DEFAULT_MAX_PENDING_BYTES};
        std::size_t resumePending{DEFAULT_RESUME_PENDING};
        Duration maxQueueDelay{DEFAULT_MAX_QUEUE_DELAY};
        Duration agingThreshold{DEFAULT_AGING_THRESHOLD};
        Duration urgentMargin{DEFAULT_URGENT_MARGIN};
        std::size_t maxRxBufferSize{DEFAULT_MAX_RX_BUFFER_SIZE};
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

字段说明：

- `RequestOptions::timeout` 是单次发送尝试的超时时间；`maxRetries` 是首次之外的重试次数，总发送次数 = `K + 1`；调用方总预算 = `T × (K + 1)`。
- `priority` 数字越小优先级越高，默认 `DEFAULT_PRIORITY`。
- `agingThreshold` 控制低优先级请求提升层级的等待门槛；`urgentMargin` 控制紧急插队的剩余时间门槛。两者的取值依据见 7.5 节。
- 所有时间字段用 `std::chrono`，变量名不带单位后缀。
- `maxPending`、`maxPendingBytes`、`resumePending`、`maxQueueDelay` 的取值依据见 7.6 节。

### 6.2 应答数据放在哪里

`Result` 只描述处理结果（状态码、细节码、说明），**不承载应答数据**。应答数据长度可变且只在成功场景出现，放在回调参数里：

- `request()` 的 `CompletionHandler` 第三个参数 `const cxx::byte_array &data` 是对端返回的应答字节。
- `onPush()` 的 `DataHandler` 参数 `const cxx::byte_array &data` 是对端主动上报的字节。

调用方拿到 `data` 后，用自己的协议反序列化：

```mermaid
flowchart LR
    A["核心 completion(data)"] --> B["cxx::byte_array<br/>原始应答字节"]
    B --> C["调用方协议层<br/>反序列化"]
    C --> D["结构化对象"]
```

`CompletionHandler` 的回调约定：

| 结果 | `Result::status` | `data` |
| --- | --- | --- |
| 收到应答 | `Ok` | 应答数据 |
| 总预算耗尽 | `Timeout` | 空 |
| 调用方取消 | `Canceled` | 空 |
| 底层发送失败 | `SendFailed` | 空 |
| 入队被拒 | `Backpressure` | 空 |

### 6.3 Endpoint

`io/endpoint.h`：虚基类 + 子类，调用方通过 `dynamic_cast` 取具体类型。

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

### 6.4 IoTransport 与 IoTransportSet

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

不提供 `isOpen()`：连接是否就绪由 `open()`、`send()`、`close()` 的 `Result` 表达；在线与离线状态由心跳能力的 `online(id, bool)` 回调统一通知，数据正常收发、心跳应答都视为在线。

`send()` 的返回值直接反映底层发送是否成功。返回失败时，核心立即回调 `SendFailed`，不走重传——重传只处理"已成功发出但没收到应答"的情况。

`io/iotransportset.h`：按 id 懒创建并缓存传输对象。

```cpp
namespace Io
{
    class IoTransportSet
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoTransportSet);

        virtual IoTransport *transport(Id id) = 0;
    };
} // namespace Io
```

`transport(id)` 是懒创建写缓存的非 const 指针例外：首次访问时创建并缓存。

### 6.5 钩子接口

钩子由核心在流程节点主动调用，全部不继承 `IoCapability`。

`io/iofilter.h`：数据变换，输入字节、输出字节。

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
} // namespace Io
```

`onSend` 在发送链调用，`onReceive` 在接收链调用。两者都是有状态操作，必须在 IoLoop 线程执行。

`io/ioobserver.h`：事件观察。

```cpp
namespace Io
{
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
} // namespace Io
```

`IoObserver` 只做数据采集，供 `RateStatistic` 这类能力订阅，不承载在线状态。在线与离线状态由心跳能力的 `online(id, bool)` 回调通知，两者职责分离。

`io/iotask.h`：周期任务，由 IoLoop 每拍调用。

```cpp
namespace Io
{
    class IoTask
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoTask);

        virtual void tick(const TimePoint &now) = 0;
    };
} // namespace Io
```

`io/sequencecodec.h` 与 `io/dataframer.h`：协议层钩子，含协议语义，由协议层实现。

```cpp
namespace Io
{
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

`encode` 把序列号写入数据，`decode` 从数据读出序列号；`split` 把字节流切成完整帧，返回帧列表与消费字节数。两者都是单实例钩子：一个协议只有一个编码器与一个分帧器。两者的方法都是 `const`，注册入口相应使用 `const` 指针。

### 6.6 能力接口

`io/iocapability.h`：能力基类。基类自身含虚析构并禁用拷贝，用统一宏表达。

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

能力的描述信息 `CapabilityInfo` 与 `Version` 定义在 `io_types.h`。能力自带 Iid、版本号与家族名，调用方通过 `queryInterface` 按 Iid 取回能力对象。能力的演进规则见 8.3 节。

### 6.7 IoLoop 冻结接口

`io/ioloop.h`。方法顺序：初始化 → 钩子注册 → 能力注册 → 业务操作 → 运行控制 → 清理。

```cpp
namespace Io
{
    class IoLoop
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoLoop);

        // 初始化
        virtual Io::Result initial(const IoConfig &config, IoTransportSet *transportSet) = 0;

        // 钩子注册：核心在流程中主动调用这五个入口注入的对象
        virtual void addFilter(IoFilter *filter) = 0;
        virtual void addObserver(IoObserver *observer) = 0;
        virtual void addTask(IoTask *task) = 0;
        virtual void addSequenceCodec(const SequenceCodec *codec) = 0;
        virtual void addDataFramer(const DataFramer *framer) = 0;

        // 能力注册：调用方查询后主动调用的对象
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
    T *queryInterface(IoLoop *loop)
    {
        return static_cast<T *>(loop->queryInterface(T::IID));
    }
} // namespace Io
```

参数传递说明：

- `queryInterface` 返回 `IoCapability *`，不是 `void *`，保证类型安全。
- `addSequenceCodec`、`addDataFramer` 用 `const` 指针：两者的接口方法均为 `const`，核心只读调用。
- `transportSet`、`filter`、`observer`、`task`、`capability` 用非 const 指针，原因注释在头文件对应声明处：`transport(id)` 懒创建写缓存；钩子对象的方法会修改自身状态；能力对象需经非 const 的 `queryInterface` 取回。
- 心跳、统计等具体能力不在 `IoLoop` 上堆方法，全部通过能力机制接入。

`request()` 的返回值约定：入队成功返回有效 `requestId`；入队被准入检查拒绝时，立即通过 `handler` 回调 `Backpressure`，并返回 `INVALID_REQUEST_ID`（0）。

### 6.8 IIoPlugin 插件契约

整个 IO 工程只有插件契约类以 `I` 开头。

`io/iioplugin.h`：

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

---

## 7. 关键机制

### 7.1 序列号与幂等

对端要求每次序列号唯一，重复序列号丢弃；ACK 只回序列号。核心用一张 `orders` 表把序列号翻译回请求。

```mermaid
sequenceDiagram
    participant B as 调用方
    participant C as 核心引擎
    participant D as 对端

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

只维护一张 `orders` 表：全局窗口 `N`（默认 10），每包最多发 `K + 1` 次（默认 4 次），`orders` 最多 `N × (K + 1)` 条（默认 40 条）。完成或最终超时时，删除所有 value 等于该 `requestId` 的项。迟到的 ACK 查不到对应项，被丢弃，回调只触发一次。

### 7.2 请求-应答完整流程

一次 `request()` 从发起到结束，经历入队准入、排队、发送、超时重传、完成几个阶段。

```mermaid
flowchart TD
    A["request() 入口<br/>记 requestDeadline<br/>生成 requestId"] --> B{"入队准入<br/>预估排队时间<br/>< 剩余预算?"}
    B -- 否 --> B1["handler 回调 Backpressure<br/>返回 INVALID_REQUEST_ID"]
    B -- 是 --> C["入队 Pending<br/>写时间轮<br/>按优先级分层 + 层内按 deadline 排序"]
    C --> D{"有空闲槽位<br/>且令牌足够?"}
    D -- 否 --> C
    D -- 是 --> E["出队<br/>检查 now ≥ requestDeadline ?"]
    E -- 是 --> E1["判 Timeout<br/>回调，不发送"]
    E -- 否 --> F["分配 wire_seq<br/>记入 orders<br/>encode 填序列号"]
    F --> G["Filter::onSend"]
    G --> H{"再次检查<br/>now ≥ requestDeadline ?"}
    H -- 是 --> H1["判 Timeout<br/>回调，不发送"]
    H -- 否 --> I["transport.send(data)"]
    I -- 失败 --> I1["清理 orders、释放槽位<br/>立即回调 SendFailed，不重传"]
    I -- 成功 --> J["记 attemptDeadline<br/>进 Inflight<br/>更新时间轮"]
    J --> K{"时间轮到期?"}
    K -- 否 --> L{"收到 ACK?"}
    L -- 是 --> M["decode 解析序列号<br/>查 orders → 完成<br/>回调成功"]
    L -- 否 --> K
    K -- 是 --> N{"到 requestDeadline<br/>或重传次数用尽?"}
    N -- 是 --> N1["最终 Timeout<br/>回调，清理"]
    N -- 否 --> O["wire_seq+1<br/>retryCount+1<br/>重算 attemptDeadline<br/>重新编码发送"]
    O --> J
```

几个关键点的说明：

**计时起点**。计时从 `request()` 入口开始，调用方点击按钮的那一刻就计入等待时间。这是调用方超时语义：调用方关心的是"从点击到拿到结果"的总时间，而不是"包发出去之后"的时间。排队、编码、加密、发送、网络往返、对端处理，全部计入总预算。

**两次 deadline 检查**。出队后、发送前检查两次：出队后立即检查一次，`encode` 与 `Filter::onSend` 之后再检查一次。原因是编码和加密也要消耗时间，如果这些操作做完已经超时，就不必再发——避免白发。

**发送失败立即通知**。`transport.send()` 返回失败时，立即同步回调 `SendFailed`，不进入重传流程。发送失败是本地错误（连接已断、发送缓冲已满），重传只针对"已成功发出但没收到应答"的情况，两者语义不同。

**重传对调用方透明**。调用方只收到一次成功回调或一次超时回调，中间的序列号变化、重传次数累加全部在核心内部完成。

### 7.3 超时检测：时间轮

不使用单独的超时检测线程。所有超时判断在 IoLoop 线程内完成，与请求处理共用同一个线程，无锁、无空转。

**用旋转信箱转盘理解时间轮**。想象一个圆形转盘，分成 `W` 个格子（默认 256），一根指针每 `Δ`（默认 1ms）走一格，走完一圈再从头开始。每个需要超时的请求是一封信，信封上写着"在第 X 拍检查我"：

- 投递时，把信放进 `(当前格 + 需要经过的拍数) % W` 号格子；如果超过一圈，在信封上记下"还要转几圈"。
- 指针转到某格时，把该格的信取出来看：圈数没走完就圈数减一、留在原格等下一圈；圈数走完就处理这封信。
- 投递只看格子编号，检查只看指针当前格，都不用遍历全部请求。

**格子编号怎么算**。设当前格为 `c`，某请求要在 `p` 拍后检查，`W = 256`：

```
目标格 = (c + p) % W
圈数   = p / W
```

例如 `p = 300`、`W = 256`：只有当前格 `c = 0` 时目标格才是 `(0 + 300) % 256 = 44`；若 `c = 10`，目标格是 `(10 + 300) % 256 = 54`。圈数都是 `300 / 256 = 1`。目标格依赖当前格，不能固定成某个数字。

**一个完整超时例子**。`T = 50ms`、`K = 3`、`Δ = 1ms`，一次请求从发起到最终超时：

```mermaid
sequenceDiagram
    participant L as IoLoop
    participant W as 时间轮
    participant D as 对端

    Note over L: t=0 request() 入口<br/>requestDeadline=200ms，入轮（Total）
    L->>L: 出队，第 1 次发送
    L->>W: attemptDeadline=50ms，入轮（Attempt）
    Note over W: t=50ms 到期，retryCount=0 < K
    W->>L: 触发重传
    L->>D: 第 2 次发送（wire_seq+1）
    L->>W: attemptDeadline=100ms，重新入轮
    Note over W: t=100ms 到期，retryCount=1 < K
    W->>L: 触发重传
    L->>D: 第 3 次发送（wire_seq+1）
    L->>W: attemptDeadline=150ms，重新入轮
    Note over W: t=150ms 到期，retryCount=2 < K
    W->>L: 触发重传
    L->>D: 第 4 次发送（wire_seq+1）
    L->>W: attemptDeadline=200ms，重新入轮
    Note over W: t=200ms 到期<br/>retryCount=3 已用尽，且到达 requestDeadline
    W->>L: 最终 Timeout，回调
```

**为什么需要代次**。一个请求在一生中会多次向时间轮登记：入队时登记一次（总预算），发出时登记一次（单次超时），每次重传再登记一次。每次登记产生一个新条目，落到轮子的格子上；旧条目不主动删除，因为环形数组里逐个删除代价高。

这就带来一个问题：请求收到 ACK 提前完成后，轮子里那些旧条目还留着。游标转到它们时若照常处理，就会对一个已经结束的请求再回调一次超时。

解决办法是给每个请求一个**代次**，相当于版本号：

- 每登记一次新条目，请求的代次加 1，新条目带上这个新值；
- 请求对象自己记住"当前是第几代"；
- 从轮子里取出条目时，比对条目上的代次与请求当前的代次：一致说明是最新登记，有效；不一致说明它已被后来的登记取代，直接丢弃。

用闹钟类比：先后设了 8:00、8:30、9:00 三个闹钟，旧的没删，但每个都标了"第 1 版、第 2 版、第 3 版"，心里记着"现在是第 3 版"。闹钟响时先看标签，不是第 3 版就不理会。这种方式叫**惰性失效**——不主动删旧条目，等它被取出时再判断作废。

时间轮条目结构：

```cpp
struct TimerEntry
{
    TimePoint deadline;       // 当前生效的到期时刻
    TimerKind kind;           // Total（总预算）或 Attempt（单次尝试）
    RequestId requestId;
    WireSeq wireSeq;
    uint32_t rounds;          // 还需经过的整圈数
    uint32_t generation;      // 登记时的代次，用于识别过期条目
};
```

条目的生命周期：

1. **入队时**：登记 `requestDeadline`，类型 `Total`，代次加 1。这保证排队中的请求也会在总预算到达时超时——这是解决"长任务占满窗口时短请求等不到结果"的关键。
2. **发出时**：登记 `attemptDeadline`（`now + T`，且不超过 `requestDeadline`），类型 `Attempt`，代次再加 1。
3. **重传时**：重新计算 `attemptDeadline`，登记新条目，代次再加 1。
4. **完成或取消时**：请求进入终态，代次再加 1，使轮中所有旧条目失效。
5. **取出时**：条目代次与请求当前代次一致才处理，不一致则丢弃。

到期处理：

| 条目类型 | 条件 | 动作 |
| --- | --- | --- |
| `Total` | 请求未完成 | 最终 `Timeout`，清理状态，回调 |
| `Attempt` | `retryCount < K` | 重传：分配新 `wire_seq`、`retryCount+1`、重算 `attemptDeadline`、更新条目 |
| `Attempt` | `retryCount >= K` | 最终 `Timeout`，清理状态，回调 |

排队中的请求，条目类型是 `Total`。它尚未发出，不触发重传，只在总预算到达时结束。

时间轮在 IoLoop 线程内运行，复用核心线程，单线程无锁，检测精度由 `Δ` 决定。

### 7.4 三张表与三层限流

核心用三张表管理请求状态：

| 表 | 结构 | 内容 |
| --- | --- | --- |
| `orders` | `map<WireSeq, RequestId>` | 序列号到请求的翻译，用于 ACK 匹配与幂等 |
| `Inflight` | 槽位数组，最多 `N` 个 | 已发出未完成的请求 |
| `Pending` | 分层优先队列 | 等待窗口槽位的请求 |

三层限流各自控制不同维度：

```mermaid
flowchart TB
    subgraph L1["第一层：窗口（并发数）"]
        A1["全局窗口 N，默认 10"]
        A2["每会话上限 max(1, N/activeCount)"]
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
| 全局窗口 | 同时在途包数 | `N`，可通过配置修改 |
| 每会话上限 | 单目标不超过 `max(1, N/activeCount)` | 动态计算 |
| 业务令牌桶 | 整体发送速率 | 按配置 |
| 心跳令牌桶 | 心跳发送速率 | 活跃数 / 心跳周期 |

用**进站乘车**理解令牌桶：进站必须凭一张车票，没有票就得等。核心每发一个包，先花掉一张"车票"；没有车票，包就得等。这里**令牌不是数据，而是一张"发包车票"**。把车票机制对应到 IO 模块：

| 车票机制 | 在 IO 模块里对应什么 |
| --- | --- |
| 售票机按速率 `r` 出票 | 系统按速率 `r` 持续生成令牌（车票） |
| 一张车票 | 一个令牌，即一次发包许可 |
| 票夹最多装 `B` 张票 | 桶的容量 `B`，最多囤 `B` 个令牌 |
| 进站花一张票 | 每发一个包消耗一个令牌 |
| 票夹满了，新出的票丢掉 | 桶满，新生成的令牌丢弃 |
| 没票，等售票机出票 | 桶空，包要等新令牌生成 |

```mermaid
flowchart LR
    SELLER["售票机<br/>速率 r 张/秒<br/>持续出票"] -->|放入| WALLET["票夹<br/>容量 B<br/>最多囤 B 张票"]
    WALLET -->|取 1 张票进站| PACKET["发送一个包"]
    WALLET -->|票夹满| OVERFLOW["新票丢弃"]
    PACKET -->|没票| WAIT["等售票机出票"]
    WAIT --> WALLET
```

这样设计同时满足两个目标：长期平均速率由售票机出票速率 `r` 决定，发得再快也快不过出票速度；短时间突发由票夹里囤的票支持，最多连发 `B` 个。

举例：设 `r₁ = 100 张/秒`、`B = 20`。平稳运行时每秒发 100 个包；若前面空闲、票夹囤满 20 张票，此时突然来 30 个包，可立即发 20 个（用囤的票），剩下 10 个按每秒 100 个的速率补发。

业务令牌桶与心跳令牌桶是两个独立的票夹，票不能互相挪用：

```mermaid
flowchart TB
    subgraph BIZ_BUCKET["业务令牌桶"]
        BA["售票机速率 r₁，按包/字节计数"]
        BB["重传也花一张票，防止重传风暴"]
    end
    subgraph HB_BUCKET["心跳令牌桶"]
        HA["售票机速率 r₂ = 活跃数 / 心跳周期"]
        HB["票只供心跳，不与业务互相挤占"]
    end
```

心跳售票机速率 `r₂ = 活跃数 / 心跳周期`，例如活跃数 `M = 10000`、周期 30 秒，则约每秒出 333 张心跳票，分散到每拍生成，避免瞬时风暴。

### 7.5 Pending 队列的调度

Pending 队列要解决一个矛盾：既要让高优先级请求优先，又不能让低优先级的短超时请求被高优先级的长任务饿死。

调度采用四条规则，优先级仍是主导：

**规则一：分层**。按优先级把请求分成若干层，默认总是从最高非空层取队首。

**规则二：层内按截止期排序**。同一层内按 `requestDeadline` 升序排列，截止期早的先发。

**规则三：老化**。低优先级层的队首如果等待超过 `agingThreshold`，就提升到上一层，逐级提升直到能被调度。这防止高优先级长任务持续占满窗口时，低优先级请求永远轮不到。

**规则四：紧急插队**。任何层的队首如果满足 `requestDeadline - now < urgentMargin`，无视优先级直接排到队首——因为它再不发就到总预算了，发出去也来不及。

**入队准入**。入队前先估算排队时间：

```
预估排队时间 = 当前 Pending 长度 / μ
```

其中 `μ` 是窗口排出速率，见 7.6 节。若 `now + 预估排队时间 ≥ requestDeadline`，说明这个请求排到队也来不及了，直接在入口拒绝，通过 `handler` 回调 `Backpressure`，返回 `INVALID_REQUEST_ID`。这避免为注定要超时的请求白白占用队列空间。

参数取值：

```
agingThreshold = T / 2
urgentMargin   = max(Δ × 10, T / 5)
```

代入默认值 `T = 50ms`、`Δ = 1ms`：`agingThreshold = 25ms`，`urgentMargin = 10ms`。这两个参数写在 `IoConfig` 中，可按实测调整。

**长任务场景推演**：假设大包长任务（优先级高、超时时间长）占满 `N` 个窗口，一个短命令（优先级低、`T = 50ms`、`K = 3`、总预算 `T × (K + 1) = 200ms`）发起请求：

- 入队时准入检查：预估排队时间若超过 200ms，直接回调 `Backpressure`，调用方立即知道结果。
- 若准入通过，请求进入低优先级层。等待超过 `agingThreshold`（默认 25ms）后逐级提升层级。
- 剩余时间小于 `urgentMargin`（默认 10ms）时触发紧急插队，排到队首。
- 排队期间 `requestDeadline` 在时间轮上计时，到 200ms 时无论如何都会结束请求、回调超时。

三条路径都保证短命令在 200ms 内得到结果，不用等长任务结束。

### 7.6 Pending 队列容量

**先理解 RTT**。`RTT`（Round-Trip Time，往返时间）指一个包从发出到收到对端应答所经历的时间，类似寄信到收到回信的时长。它衡量链路快慢：RTT 越小，同样时间内能完成的往返越多。

**排出速率**。窗口里有 `N` 个包在途，每过一个 `RTT` 这 `N` 个包就完成一轮，所以窗口每秒能排出的包数是：

```
μ = N / RTT        排出速率（包/秒）
```

**队列深度**。按 Little's Law：队列中的平均请求数 = 排出速率 × 平均等待时间。把"可接受的排队延迟"记为 `D`：

```
maxPending = μ × D
```

`D` 取最短 `T`：调用方从发起请求开始计时，一个请求最多活 `T × (K + 1)`。排在队列里的请求，等待时间不能超过总预算，否则排到队也来不及。因此排队延迟的上限由最短超时决定。

代入默认值 `N = 10`、`RTT = 50ms`、`T = 50ms`：

```
μ = 10 / 0.05 = 200 包/秒
maxPending = 200 × 0.05 = 10 包
```

容量取以下三者的最小值：

| 限制 | 计算 | 作用 |
| --- | --- | --- |
| 包数上限 | `μ × D` | 控制调度开销 |
| 字节上限 | `maxPendingBytes`，默认 `DEFAULT_MAX_PENDING_BYTES` | 控制内存，取 Netty 高水位经验值 |
| 突发吸收 | `λ_peak × D_burst` | 吸收瞬时突发流量 |

默认值 `DEFAULT_MAX_PENDING = N × 16` 为包数上限提供一个宽松的安全边界，实际容量取三者最小值。

任一限制触发即返回 `Backpressure`；降到 `resumePending`（`N × 12`）才恢复接收，避免阈值在临界点反复抖动。

出队时检查排队年龄：`now - enqueueTime > maxQueueDelay` 的包直接判 `Timeout`、不发送，避免白发。

队列效率与时间轮解耦：入队时就把 `requestDeadline` 写入时间轮，到期直接拿到超时请求，不需要遍历 Pending 队列。因此队列大小不影响 IoLoop 的超时检测开销。

### 7.7 心跳能力

心跳做成能力 `Heartbeat`，由调用方显式管理目标列表。

```mermaid
flowchart TB
    A["调用方"] -->|addTarget| B["心跳目标列表"]
    A -->|removeTarget| B
    A -->|长任务开始| R["removeTarget<br/>停止该目标心跳<br/>不报离线"]
    A -->|长任务结束| R2["addTarget<br/>恢复心跳"]
    B --> C["时间轮分槽<br/>slot=hash(id)%槽数"]
    C --> D["每拍逐目标判断 missed[id]"]
    D --> E{"missed >= missLimit?"}
    E -- 是 --> F["回调在线状态 handler(id,false)"]
    E -- 否 --> G["发心跳<br/>missed[id]+1"]
    G --> H{"收到心跳 ACK?"}
    H -- 是 --> I["missed[id]=0<br/>回调 handler(id,true)"]
```

要点：

- `Heartbeat` 同时实现 `IoCapability`（调用方查询后调用 `addTarget`/`removeTarget`）和 `IoTask`（核心每拍调用 `tick`）。注册时分别走 `addCapability` 和 `addTask` 两个入口。
- 默认关闭，`enabled(false)` 时不启用心跳。
- 槽数 = `心跳周期 / Δ`，动态计算，不写死。
- 每批包数 = `ceil(活跃目标数 / 槽数)`，随目标增加动态变化。
- 连续 `missLimit`（默认 5）拍无 ACK 判离线。
- `removeTarget` 只停止心跳，不触发离线回调——目标在忙，不是掉线。
- 在线状态统一走 `handler(id, bool)`：数据正常收发、心跳 ACK 都回调在线。
- 心跳不进业务窗口、不进业务令牌桶、不进三张表；有独立令牌桶，双保险防风暴。

### 7.8 粘包与半包

核心不认识协议帧格式。每个 IoTransport 持有一个接收缓冲区，收到数据后追加、调用 `DataFramer::split` 解包，可能解出多包或零包。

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

`DataFramer` 通过 `addDataFramer` 单实例注册。

- 解出 0 帧且 `consumed=0` → 半包，缓冲区保留。
- 解出多帧 → 逐帧处理。
- `maxRxBufferSize` 限制缓冲区上限，防止对端只发半包导致内存无限增长。
- WebSocket 自带消息边界，一帧即一包，但接口统一保留，便于后续接入 TCP 插件。

### 7.9 钩子注册与服务查询

钩子和服务型能力走完全不同的入口，核心不会对能力对象做类型判断和分流。

```mermaid
flowchart TB
    subgraph HOOKS["钩子：核心主动调用"]
        H1["addFilter"] --> D1["Filter 链"]
        H2["addObserver"] --> D2["观察者列表"]
        H3["addTask"] --> D3["周期任务列表"]
        H4["addSequenceCodec"] --> D4["序列号编解码器"]
        H5["addDataFramer"] --> D5["分帧器"]
    end
    subgraph CAPS["能力：调用方查询调用"]
        C1["addCapability(cap)"] --> C2["能力表<br/>以 Iid 为键"]
        C2 --> C3["queryInterface&lt;T&gt;(loop) 取回"]
    end
```

五个钩子入口各自对应一个明确的调用点：

| 钩子 | 调用点 |
| --- | --- |
| `IoFilter` | 发送链 `onSend`、接收链 `onReceive` |
| `IoObserver` | 发送/接收/重试/超时/背压事件（供速率统计采集） |
| `IoTask` | IoLoop 每拍 `tick` |
| `SequenceCodec` | 发包前 `encode`、收包后 `decode` |
| `DataFramer` | 接收缓冲 `split` |

能力注册与查询：

- `addCapability(IoCapability *)` 只接受服务型能力，以 Iid 为键存入能力表。
- `queryInterface(Iid)` 查能力表，未命中返回 nullptr。
- 心跳、速率统计是典型的服务型能力，实现位于 IoCapacities。

### 7.10 Filter 链

```mermaid
flowchart LR
    subgraph TX["发送方向"]
        T1["调用方 data"] --> T2["IoFilter::onSend<br/>加密/压缩"]
        T2 --> T3["IoTransport::send"]
    end
    subgraph RX["接收方向"]
        R1["IoTransport 收到"] --> R2["post → handleData"]
        R2 --> R3["IoFilter::onReceive<br/>解密/解压"]
        R3 --> R4["framer.split + codec.decode"]
    end
```

- `onReceive` 在 `handleData` 调用，不在 `onData` 调用——Filter 有状态，必须在 IoLoop 线程操作。
- 通用 Filter（TLS、压缩）在 IoFilters 静态库，编译期通过 `addFilter` 注册。
- 专用 Filter 在调用方工程，编译期通过 `addFilter` 注册。

### 7.11 线程模型

```mermaid
sequenceDiagram
    participant B as 调用方线程
    participant L as IoLoop 线程
    participant P as 插件线程

    B->>L: request() → post
    L->>L: 准入检查、调度、超时扫描、Filter、回调
    L->>P: transport.send(data)
    P->>P: WebSocket 异步发送
    P->>L: onData(data) → post
    L->>L: handleData → 解包 → 路由
```

IoLoop 线程是唯一的状态修改者。外部线程（调用方、插件）通过 `post` 把任务投递进来，不直接修改核心状态。核心的队列、三张表、时间轮、令牌桶全部单线程访问，无锁。

发送失败的同步回调也在 IoLoop 线程内执行。调用方在回调里再次调用 `request()` 是安全的——`request()` 内部走 `post`，不会重入核心状态。

---

## 8. 稳定性与扩展性保证

### 8.1 冻结接口

`IoLoop`、`IoTransport`、`IoTransportSet`、五个钩子接口（`IoFilter`、`IoObserver`、`IoTask`、`SequenceCodec`、`DataFramer`）、`IIoPlugin` 的虚函数发布后冻结：永不增删改、永不改签名、永不改顺序。

冻结前必须确认钩子入口齐全。核心流程中会主动调用扩展的点，全部已列为五个钩子入口；其它可能的扩展点通过能力或配置解决，不占用冻结接口。

### 8.2 扩展途径

新功能通过三种途径接入，都不修改冻结接口：

1. **钩子实现**：新的 Filter、Observer、Task、Codec、Framer，实现对应接口后注册。
2. **能力**：新的服务型能力实现 `IoCapability`，用新 Iid 注册，调用方通过 `queryInterface` 取用。
3. **新插件**：新的通信技术以插件 DLL 形式提供。

### 8.3 能力演进规则

- 一个 Iid 发布后冻结，永不修改。
- 能力升级发新 Iid，共享 `familyName`；老 Iid 继续实现。
- 不认识的能力返回 nullptr，优雅降级。

### 8.4 其它保证

1. 跨模块只返回 `Io::Result`，不抛异常；可能抛异常的库调用由调用方 try-catch 捕获。
2. ABI 版本握手用 Pluma 的 `PLUMA_PROVIDER_SOURCE(..., IO_PLUGIN_VERSION, IO_PLUGIN_LOWEST_VERSION)`。
3. 时间字段一律 `std::chrono`，名字不带单位。
4. 字节操作一律 `cxx::byte` / `cxx::byte_array` / `cxx::byte_stream`。
5. 插件只使用一种 IO 技术，LibhvPlugin 内不许出现 asio、Qt 等其它库。
6. 发布前跑稳定性回归：旧版插件二进制交给新版宿主，加载成功且旧版方法正常；对已发布头文件做哈希比对，改动即构建失败。

---

## 9. 完整接口清单

### Io 模块

| 类型 | 文件 | 说明 |
| --- | --- | --- |
| `Io::Status` / `Io::Result` | `io/io_types.h` | 状态码与返回值 |
| `Io::RequestOptions` / `IoConfig` / `Version` / `CapabilityInfo` | `io/io_types.h` | 纯数据结构体 |
| `Io::Id` / `RequestId` / `WireSeq` / `Iid` / `Duration` / 全部常量 | `io/io_def.h` | 类型别名与常量 |
| `Io::Endpoint` 及子类 | `io/endpoint.h` | 连接端点 |
| `Io::IoTransport` | `io/iotransport.h` | 字节传输接口 |
| `Io::IoTransportSet` | `io/iotransportset.h` | 传输查找与创建 |
| `Io::IoFilter` | `io/iofilter.h` | 数据变换钩子 |
| `Io::IoObserver` | `io/ioobserver.h` | 事件观察钩子 |
| `Io::IoTask` | `io/iotask.h` | 周期任务钩子 |
| `Io::SequenceCodec` | `io/sequencecodec.h` | 序列号编解码钩子 |
| `Io::DataFramer` | `io/dataframer.h` | 数据帧切分钩子 |
| `Io::IoCapability` | `io/iocapability.h` | 能力基类 |
| `Io::IoLoop` | `io/ioloop.h` | 主接口（冻结） |
| `Io::IIoPlugin` | `io/iioplugin.h` | 插件契约 |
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

### IoCapacities 模块

| 类型 | 文件 | 说明 |
| --- | --- | --- |
| `Io::Heartbeat` | `iocapacities/heartbeat.h` | 心跳能力，显式增删 + 在线回调，同时实现 `IoTask` |
| `Io::RateStatistic` | `iocapacities/ratestatistic.h` | 速率统计能力，采集 + 查询，同时实现 `IoObserver` |

### LibhvPlugin 插件

| 类型 | 说明 |
| --- | --- |
| `LibhvIoPlugin` | 插件入口 |
| `LibhvTransportSet` | 传输集合 |
| `LibhvTransport` | WebSocket 传输实现 |

---

## 结语

本架构的核心原则：冻结最小集合的核心接口，所有变化通过钩子、能力、插件发生。超时以调用方为基准，调度在优先级与公平之间取平衡，扩展在核心主动调用与调用方主动查询之间清晰分工。
