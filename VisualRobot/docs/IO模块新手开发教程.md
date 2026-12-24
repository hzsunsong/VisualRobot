# IO 模块新手开发教程

> 面向第一次接触本模块的开发者。会写 C++、用过线程即可，不需要任何通信库背景。
> 按顺序读完，每章解决一个问题，每章都能独立编译验证。

---

## 目录

**第一篇 理解这个模块**

- [第 1 章 一个通信程序会遇到哪些麻烦](#第-1-章-一个通信程序会遇到哪些麻烦)
- [第 2 章 分层：把麻烦事集中到一处](#第-2-章-分层把麻烦事集中到一处)
- [第 3 章 三个编号](#第-3-章-三个编号)
- [第 4 章 两个时钟](#第-4-章-两个时钟)
- [第 5 章 钩子与能力](#第-5-章-钩子与能力)
- [第 6 章 线程模型](#第-6-章-线程模型)

**第二篇 搭起能编译的骨架**

- [第 7 章 工程骨架](#第-7-章-工程骨架)
- [第 8 章 公共类型](#第-8-章-公共类型)
- [第 9 章 钩子接口](#第-9-章-钩子接口)
- [第 10 章 传输接口与插件契约](#第-10-章-传输接口与插件契约)
- [第 11 章 主接口](#第-11-章-主接口)

**第三篇 让数据真正流动**

- [第 12 章 插件的公共基类](#第-12-章-插件的公共基类)
- [第 13 章 核心线程](#第-13-章-核心线程)
- [第 14 章 注册钩子与能力](#第-14-章-注册钩子与能力)
- [第 15 章 加载插件](#第-15-章-加载插件)
- [第 16 章 WebSocket 收发](#第-16-章-websocket-收发)

**第四篇 实现完整功能**

- [第 17 章 请求-应答引擎](#第-17-章-请求-应答引擎)
- [第 18 章 解包与序号](#第-18-章-解包与序号)
- [第 19 章 心跳能力](#第-19-章-心跳能力)
- [第 20 章 限流与统计](#第-20-章-限流与统计)
- [第 21 章 过滤器](#第-21-章-过滤器)

**第五篇 吃透难点**

- [第 22 章 时间轮](#第-22-章-时间轮)
- [第 23 章 令牌桶](#第-23-章-令牌桶)
- [第 24 章 待发调度](#第-24-章-待发调度)
- [第 25 章 接收背压](#第-25-章-接收背压)
- [第 26 章 一个设备多个通道](#第-26-章-一个设备多个通道)
- [第 27 章 传输类别：让各种 IO 互不影响](#第-27-章-传输类别让各种-io-互不影响)

**附录**

- [附录 A 常见问题](#附录-a-常见问题)
- [附录 B 文件清单](#附录-b-文件清单)

---

# 第一篇 理解这个模块

## 第 1 章 一个通信程序会遇到哪些麻烦

### 写一段通信代码，看看它会长什么样

```cpp
void sendCommand(const std::string &cmd)
{
    ws_.send(cmd);
}
```

这段代码有三个说不清的地方。

**说不清一：换一种通信方式要重写吗？**

设备从 WebSocket 换成 TCP 或串口，`ws_.send` 就得换成别的，业务逻辑要不要跟着改？答案应该是"不用"，但怎么保证？

**说不清二：发失败了怎么办？**

连接断了、对方没回、对方回了但太慢——三种情况要分别处理。每个项目都会写一遍，写法还各不相同，出了 bug 很难查。

**说不清三：一万台设备同时发心跳会怎样？**

每台设备一个定时器，到点就发。一万台设备加上业务流量，网卡被打满，正常的控制命令发不出去。

### 这个模块要解决什么

| 麻烦 | 模块的做法 |
| --- | --- |
| 换通信方式要改业务 | 通信技术做成插件，业务只面对一套固定接口 |
| 失败处理各写各的 | 超时、重传、限流、调度统一放在核心里 |
| 上万台设备互相拖累 | 在途窗口、令牌桶、优先级调度一起管 |

### 一个可以验证的判断标准

搭出来的模块应该满足：

- 业务代码里搜不到 `ws_`、`socket`、`connect` 这类词；
- 业务代码里搜不到自己写的重试循环；
- 加一种新的通信技术，只新增一个插件目录，不动其它任何文件。

### 本章小结

- 通信程序的三类麻烦：换技术难、失败处理乱、多目标互相拖累。
- IO 模块把这三类麻烦集中到核心，通信技术退化成插件。
- 判断做得好不好，看业务代码里还剩多少通信细节。

---

## 第 2 章 分层：把麻烦事集中到一处

### 三层结构

```mermaid
flowchart TB
    subgraph APP["调用方"]
        BIZ["业务代码"]
    end
    subgraph CORE["IO 核心"]
        ENG["请求引擎<br/>超时 / 重传 / 限流 / 调度"]
        LOOP["核心线程"]
    end
    subgraph PLUG["通信插件"]
        TRANS["传输对象<br/>真正收发字节"]
    end
    BIZ -->|统一接口| LOOP
    LOOP --> ENG
    ENG -->|插件契约| TRANS
```

### 每层的职责与禁令

| 层 | 负责 | 禁止 |
| --- | --- | --- |
| 调用方 | 业务逻辑、报文格式 | 出现通信库调用；自己写重试循环 |
| 核心 | 调度、超时、重传、限流 | 出现任何具体通信库；出现任何报文格式 |
| 插件 | 一种通信库的封装，可提供多种传输实现并声明其传输类别 | 自己判断超时；自己做限流 |

核心层有两条硬边界，违反了就等于把模块做废了：

**第一条**：核心代码里不能出现把对象转型成具体通信技术类型、具体报文类型的代码。只要核心需要 `dynamic_cast` 到某个具体类型，就说明抽象漏了一层。

**第二条**：插件代码里不能出现超时、重传、限流的判断逻辑。插件只回答两个问题：这个字节发出去成功了吗？收到字节了吗？

### 一个具体例子

假设协议规定报文格式是"2 字节序号 + 4 字节长度 + 载荷"，序号宽度与 `WireSeq` 的定义一致。

- 协议层（调用方工程）实现一个 `SequenceCodec`，负责往报文里写序号、从报文里读序号。
- 核心在发送前调 `codec.encode(data, seq)`，收到后调 `codec.decode(data, seq)`。
- 核心完全不知道报文的这 8 个字节是什么意思。

换一个协议（改成 JSON），只需换一个 `SequenceCodec` 实现，核心和插件一个字都不用改。

### 本章小结

- 三层：调用方 → 核心 → 插件。
- 核心不认识通信技术，也不认识报文格式。
- 插件不做超时重传限流，只做收发。

---

## 第 3 章 三个编号

模块里有三个编号，最容易混。先看它们的分工：

| 编号 | 谁给的 | 用在哪 | 代码类型 | 作用 |
| --- | --- | --- | --- | --- |
| `id` | 调用方 | 每次通信 | `Id` | 跟哪个通道说话 |
| `requestId` | 核心 | `request()` 的返回值 | `RequestId` | 认领"这一单的回调" |
| `wireSeq` | 核心 | 藏在报文里 | `WireSeq` | 对端识别"这是第几次发送" |

三种编号的**位数由业务协议决定**，代码中用类型别名定义。例如线上序号按既有协议为 2 字节，就写 `using WireSeq = std::uint16_t;`。换一种协议只需改别名，不用改使用它的代码。

### 用快递打比方

```mermaid
flowchart LR
    A["id<br/>收货地址"] --> B["跟谁说话"]
    C["requestId<br/>订单号"] --> D["这一单的结果找谁"]
    E["wireSeq<br/>快递单号"] --> F["这是第几次寄"]
```

### 为什么必须有 wireSeq

设想你和朋友约定：每条消息都带编号，朋友收到重复编号就丢弃。

你的第一条消息超时了（朋友没收到，或者回了但你这边网络卡了）。重发时如果还用原编号，朋友会以为你重复发，直接丢掉——你就永远收不到回应。

所以重发必须换新编号。`wireSeq` 就是这个编号，核心每次发送都换一个。

### 核心怎么知道应答属于哪个请求

核心内部有一张表：

```mermaid
flowchart LR
    S1["wireSeq=10"] --> R5["requestId=5"]
    S2["wireSeq=11"] --> R5
```

收到应答时，核心从报文里读出 `wireSeq`，查表得到 `requestId`，就知道该回调哪个业务请求。

**这张表必须一次删干净。** 一次请求重传过几次，就有几个 `wireSeq` 指向同一个 `requestId`。请求结束时要把它们全部删掉。如果只删当前那一个，迟到的旧应答还能查到，就会给同一个请求触发第二次回调。

### 本章小结

- `id` 是通道，`requestId` 是请求，`wireSeq` 是每次发送的序号。
- 三种编号的位数由业务决定，代码中用 `Id`、`RequestId`、`WireSeq` 三个类型别名定义。
- 重传必须换新的 `wireSeq`。
- 核心用一张表把 `wireSeq` 翻译回 `requestId`，结束时按 `requestId` 批量清理。

---

## 第 4 章 两个时钟

超时最容易出错的地方是"从什么时候开始算"。

### 一个真实的困惑

用户点击按钮，程序发一条命令。业务层最关心的是：**从我点击到看到结果，一共等了多久**。

如果超时只从"包发出去那一刻"算，那么用户点击后如果包在队列里排了 3 秒，这 3 秒就不算在超时里。用户早就该看到"超时"提示了。

### 模块用两个时钟分开管

| 时钟 | 从哪开始算 | 多长 | 管什么 |
| --- | --- | --- | --- |
| 总预算 | 调用方发起请求那一刻 | 单次超时 × 总发送次数 | 业务层：最晚什么时候必须有结果 |
| 单次尝试 | 每次真正发出去那一刻 | 单次超时 | 核心内部：这一次要不要重发 |

用符号表示。设单次超时 `T`，重试次数 `K`：

```
总预算   = T × (K + 1)
单次尝试 = T
```

代入 `T = 50ms`、`K = 3`：

```
总预算 = 50 × 4 = 200ms
四次尝试的截止时刻 = 50ms, 100ms, 150ms, 200ms
```

### 画成时间轴

```
时间(ms)   0        50       100       150       200
           │         │         │         │         │
点击 ──────┤         │         │         │         │
           │ 第1次发  │ 第2次发  │ 第3次发  │ 第4次发  │
           │         │         │         │         │
           └─────────┴─────────┴─────────┴─────────┘
                    每次发送都有自己的单次尝试时钟
           ├────────────── 总预算 200ms ──────────────┤
```

### 两个关键点

**重传不突破总预算。** 第 4 次重发时算出的截止时刻若超过总预算，就用总预算替代。任何一次重传都不会让总等待超过 200ms。

**排队时间算进总预算。** 请求在队列里等窗口时，单次尝试时钟还不存在（还没发出去），但总预算时钟一直在走。这正是我们要的——用户点击后的每一秒都算数。

### 本章小结

- 总预算从调用方发起请求开始算，包含排队时间。
- 单次尝试从每次发送开始算，驱动重传。
- 重传不突破总预算。

---

## 第 5 章 钩子与能力

将来一定会有人问："我加个功能，是不是要改核心代码？"

模块的回答是：**不改，加钩子或加能力就行。**

### 区分标准：谁主动调用谁

只有两种可能。

```mermaid
flowchart LR
    subgraph HOOK["钩子：核心主动调用"]
        H1["核心在某个流程点<br/>主动调你的方法"]
    end
    subgraph CAP["能力：调用方主动调用"]
        C1["调用方先取回你的对象<br/>再自己调"]
    end
```

### 钩子：核心叫你干活

想象流水线上的工位。货物（数据）经过时，核心自动让工位加工：

| 钩子 | 核心什么时候叫它 | 你拿它做什么 |
| --- | --- | --- |
| `IoFilter` | 发数据前、收数据后 | 加密、压缩 |
| `IoObserver` | 各种事件发生时 | 统计收发速率 |
| `IoTask` | 每拍（每毫秒） | 心跳、定时任务 |
| `SequenceCodec` | 发包前、收包后 | 写入/读出线上序号 |
| `DataFramer` | 收到数据后 | 把字节流切成完整报文 |
| `IoFlowControl` | 接收队列满/空时 | 暂停/恢复读取 |

### 能力：调用方来取服务

想象服务台。调用方需要时主动去取：

| 能力 | 调用方怎么用 | 它提供什么 |
| --- | --- | --- |
| `Heartbeat` | `queryInterface<Heartbeat>()` 取回 | 加减心跳目标、注册在线回调 |
| `RateStatistic` | `queryInterface<RateStatistic>()` 取回 | 查询每秒收发字节数 |

### 一个对象可以身兼两职

心跳既是能力（调用方取回后管理目标），又是周期任务（核心每拍调用它的 `tick`）。所以它注册两次：

```cpp
loop.addCapability(heartbeat);   // 调用方能查得到
loop.addTask(heartbeat);         // 核心每拍调它
```

### 为什么钩子不继承能力基类

它们是两回事。钩子是"你干活"，能力是"你提供服务"。硬凑成继承关系只会让代码更难懂。两类扩展各有各的注册入口，互不干扰。

### 本章小结

- 扩展只有两条路：钩子（核心调用你）、能力（你调用自己）。
- 判断标准：谁主动。
- 一个对象可以同时注册成两种。

---

## 第 6 章 线程模型

### 三个线程

| 线程 | 干什么 | 为什么有它 |
| --- | --- | --- |
| 核心线程 | 核心的全部工作 | 让所有共享状态只有一个修改者，不用加锁 |
| 调用方线程 | 你的业务代码 | 你的代码在哪跑都行 |
| 插件线程 | 通信库的回调 | 通信库自己有自己的线程 |

### 一条铁律

**核心的全部共享状态只由核心线程修改。**

别的线程要改核心状态，只能"投递任务"：

```mermaid
sequenceDiagram
    participant B as 调用方线程
    participant L as 核心线程
    participant P as 插件线程

    B->>L: request() → 投递任务
    L->>L: 排队、发送、超时扫描、回调
    L->>P: transport.send(data)
    P->>P: 通信库异步发送
    P->>L: onData(data) → 投递任务
    L->>L: 解包、路由、回调
```

### 这条铁律带来什么

| 收益 | 说明 |
| --- | --- |
| 无锁 | 队列、时间轮、状态表、令牌桶都不需要锁 |
| 无数据竞争 | 状态修改只有一处，不存在读到半更新状态 |
| 易于推理 | 任何时刻核心状态都处于某个确定状态 |

代价是所有跨线程通信都要排队，所以任务队列本身必须有界（见第 25 章）。

### 回调里的重入是安全的

调用方在回调里可能再次调用模块接口（比如收到应答后立即发下一个请求）。模块的所有公开接口内部都是"投递任务"，所以回调里的再次调用只是再投一个任务，不会重入核心状态。

### 本章小结

- 三个线程，核心状态只由核心线程修改。
- 跨线程通过投递任务交互。
- 好处是无锁、无数据竞争；代价是任务队列必须有界。

---

# 第二篇 搭起能编译的骨架

从这一篇开始动手写代码。每一章结束时，当前代码都能独立编译通过。

## 第 7 章 工程骨架

### 目录规划

```
项目根目录/
├── 3rdparty/
│   ├── libhv/              第三方库：WebSocket
│   └── pluma/              第三方库：插件加载
├── Io/                     核心库
│   ├── include/Io/
│   ├── src/Io/
│   └── CMakeLists.txt
├── IoBase/                 插件公共基类库
├── IoCapacities/           通用能力库
├── IoFilters/              通用过滤器库
├── LibhvPlugin/            WebSocket 插件
└── App/                    主程序
```

### 引入第三方库

根 `CMakeLists.txt`：

```cmake
cmake_minimum_required(VERSION 3.16)
project(VisualRobot CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_subdirectory(3rdparty/libhv)
add_subdirectory(3rdparty/pluma)

add_subdirectory(Io)
add_subdirectory(IoBase)
add_subdirectory(IoCapacities)
add_subdirectory(IoFilters)
add_subdirectory(LibhvPlugin)
add_subdirectory(App)
```

### 各工程的 CMakeLists

`Io/CMakeLists.txt`：

```cmake
add_library(Io SHARED
    src/ioloop.cpp
    src/iioplugin.cpp
)

target_include_directories(Io PUBLIC include)
target_link_libraries(Io PUBLIC cxx)
```

`IoBase/CMakeLists.txt`：

```cmake
add_library(IoBase SHARED
    src/basetransport.cpp
    src/basetransportset.cpp
)

target_include_directories(IoBase PUBLIC include)
target_link_libraries(IoBase PUBLIC Io cxx)
```

其余三个库在各自章节建立，先留空目录即可。

### 文件组织的约定

后面写代码时会不断用到这条规则，来自《C++编码规范.md》：

| 定义种类 | 放哪 | 例子 |
| --- | --- | --- |
| 常量、类型别名 | `module_def.h` | `io/io_def.h` |
| 简单结构体、枚举 | `module_types.h` | `io/io_types.h` |
| 类 | 同名小写文件 | `io/iotransport.h` |

`module` 是模块名。Io 模块就是 `io_def.h`、`io_types.h`。

### 命名约定

| 类别 | 规则 | 例子 |
| --- | --- | --- |
| 接口类 | 不以 `I` 开头 | `IoTransport`、`IoFilter` |
| 插件契约 | 以 `I` 开头，全工程唯一 | `IIoPlugin` |
| 成员变量 | `m_` 前缀 + lowerCamelCase | `m_rxBuffer` |
| 常量 | UPPER_SNAKE_CASE | `DEFAULT_WINDOW_SIZE` |
| 文件名 | 全小写 | `iotransport.h` |

### 本章小结

- 六个工程目录，根 CMakeLists 统一引入。
- Io 与 IoBase 是动态库，其它是静态库。
- 定义分三类文件放：常量进 `_def.h`，简单类型进 `_types.h`，类单独建文件。

---

## 第 8 章 公共类型

### io_def.h

```cpp
/**
 * @file io_def.h
 * @brief Type aliases, function types, and constants of the IO module.
 */

#ifndef IO_IO_DEF_H
#define IO_IO_DEF_H

#include <array>
#include <chrono>
#include <cstdint>
#include <functional>

#include "cxx/cxx_def.h"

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

#endif // IO_IO_DEF_H
```

**几个常量的来历**：

| 常量 | 值 | 依据 |
| --- | --- | --- |
| `DEFAULT_WINDOW_SIZE` | 10 | 同时在途的数据量上限 |
| `DEFAULT_TIMEOUT` | 50ms | 单次尝试超时 |
| `DEFAULT_MAX_RETRIES` | 3 | 总共发 4 次 |
| `DEFAULT_MAX_PENDING` | 40 | `窗口 × 总发送次数`，第 24 章推导 |
| `DEFAULT_RESUME_PENDING` | 20 | 上限的一半，作为恢复水位 |
| `DEFAULT_WHEEL_SLOTS` | 256 | 时间轮格子数，第 22 章说明 |
| `DEFAULT_TICK_INTERVAL` | 1ms | 时间轮每拍时长 |
| `DEFAULT_TOKEN_RATE` | 100/秒 | 类别发送速率上限 |
| `DEFAULT_TOKEN_BURST` | 20 | 允许的突发量 |

> **提示**：这些值都可以改。改动前先想清楚它影响哪个机制，第 24 章会逐个说明。

### io_types.h

```cpp
/**
 * @file io_types.h
 * @brief Enumerations and plain data structures of the IO module.
 */

#ifndef IO_IO_TYPES_H
#define IO_IO_TYPES_H

#include <cstdint>
#include <string>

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

        // 传输类别资源默认参数：核心创建类别资源约束时采用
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

#endif // IO_IO_TYPES_H
```

`DomainSpec` 是插件向核心声明"我这一类传输要什么资源"的描述。基类放所有类别共有的窗口与队列上限，两个子类各自放本类特有的参数：字节类放待发字节上限、令牌桶与 pacing，帧类放帧间隔、保帧序与帧数上限。插件只描述需求，实例由核心按 `IoConfig` 的默认参数创建。

### 状态码的语义

| 状态码 | 什么时候出现 |
| --- | --- |
| `Ok` | 成功 |
| `InvalidArgument` | 参数非法，比如通道编号为 0 |
| `Timeout` | 总预算耗尽 |
| `Canceled` | 调用方主动取消 |
| `Disconnected` | 连接已断开 |
| `SendFailed` | 底层发送失败 |
| `Backpressure` | 队列超限或准入检查未通过 |
| `ProtocolError` | 报文解析失败 |

### 一个容易搞混的点

`Result` 里**没有**应答数据。应答数据在回调的第三个参数里：

```cpp
using CompletionHandler = std::function<void(RequestId, const Result &, const cxx::byte_array &)>;
//                                                              ↑ 这里
```

这样 `Result` 就是个轻量状态载体，只有 `open`、`send`、`close` 这些不返回数据的操作也能用它。

### 本章小结

- `io_def.h` 放类型别名、函数类型、全部常量。
- `io_types.h` 放状态码枚举和纯数据结构体。
- `Result` 只描述结果，应答数据在回调参数里。

---

## 第 9 章 钩子接口

六个钩子各自一个文件。它们的共同点是：**由核心主动调用**，所以方法都不是 `const` 的（除了协议层那两个）。

### iofilter.h

```cpp
/**
 * @file iofilter.h
 * @brief Declares the byte transformation hook.
 */

#ifndef IO_IOFILTER_H
#define IO_IOFILTER_H

#include "cxx/cxx_def.h"
#include "io/io_def.h"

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

#endif // IO_IOFILTER_H
```

### ioobserver.h

```cpp
/**
 * @file ioobserver.h
 * @brief Declares the event observation hook.
 */

#ifndef IO_IOOBSERVER_H
#define IO_IOOBSERVER_H

#include <cstddef>

#include "cxx/cxx_def.h"
#include "io/io_def.h"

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

#endif // IO_IOOBSERVER_H
```

### iotask.h

```cpp
/**
 * @file iotask.h
 * @brief Declares the periodic task hook.
 */

#ifndef IO_IOTASK_H
#define IO_IOTASK_H

#include "cxx/cxx_def.h"
#include "io/io_def.h"

namespace Io
{
    class IoTask
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoTask);

        virtual void tick(const TimePoint &now) = 0;
    };
} // namespace Io

#endif // IO_IOTASK_H
```

### ioflowcontrol.h

```cpp
/**
 * @file ioflowcontrol.h
 * @brief Declares the receive flow control hook.
 */

#ifndef IO_IOFLOWCONTROL_H
#define IO_IOFLOWCONTROL_H

#include "cxx/cxx_def.h"
#include "io/io_def.h"

namespace Io
{
    class IoFlowControl
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoFlowControl);

        virtual void pause(Id id) = 0;
        virtual void resume(Id id) = 0;
    };
} // namespace Io

#endif // IO_IOFLOWCONTROL_H
```

### sequencecodec.h

```cpp
/**
 * @file sequencecodec.h
 * @brief Declares the wire sequence codec hook.
 */

#ifndef IO_SEQUENCECODEC_H
#define IO_SEQUENCECODEC_H

#include "cxx/cxx_def.h"
#include "io/io_def.h"

namespace Io
{
    class SequenceCodec
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(SequenceCodec);

        virtual bool encode(cxx::byte_array &data, WireSeq seq) const = 0;
        virtual bool decode(const cxx::byte_array &data, WireSeq &seq) const = 0;
    };
} // namespace Io

#endif // IO_SEQUENCECODEC_H
```

### dataframer.h

```cpp
/**
 * @file dataframer.h
 * @brief Declares the byte stream framing hook.
 */

#ifndef IO_DATAFRAMER_H
#define IO_DATAFRAMER_H

#include <cstddef>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/io_def.h"

namespace Io
{
    class DataFramer
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(DataFramer);

        virtual std::size_t split(const cxx::byte_array &buffer,
                                  std::vector<cxx::byte_array> &frames,
                                  std::size_t &consumed) const = 0;
    };
} // namespace Io

#endif // IO_DATAFRAMER_H
```

### 为什么协议层那两个是 const 的

`encode` 修改传入的 `data`（写入序号），所以 `data` 是非 const 引用；但它不修改自身状态，所以方法是 `const`。

`split` 同理：读缓冲区、填充输出、报告消费量，不改自身状态。

这个区别决定了注册入口的指针类型：`addSequenceCodec` 和 `addDataFramer` 收 `const` 指针，其余四个收非 const 指针。

### 能力基类

```cpp
/**
 * @file iocapability.h
 * @brief Declares the capability base class.
 */

#ifndef IO_IOCAPABILITY_H
#define IO_IOCAPABILITY_H

#include "cxx/cxx_def.h"
#include "io/io_types.h"
#include "io/pendingqueue.h"
#include "io/timingwheel.h"
#include "io/tokenbucket.h"

namespace Io
{
    class IoCapability
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoCapability);

        virtual CapabilityInfo info() const = 0;
    };
} // namespace Io

#endif // IO_IOCAPABILITY_H
```

用宏而不是手写虚析构——宏里已经包含了虚析构。

`info()` 返回能力的标识与版本，核心用它做能力表的键。

### 本章小结

- 六个钩子各自一个文件，都由核心主动调用。
- 协议层两个是 `const` 方法，注册入口用 `const` 指针。
- 能力基类提供 `info()` 供核心建表。

---

## 第 10 章 传输接口与插件契约

### 端点类族

`io/endpoint.h`：描述"连到哪里"。

```cpp
/**
 * @file endpoint.h
 * @brief Declares the endpoint class family.
 */

#ifndef IO_ENDPOINT_H
#define IO_ENDPOINT_H

#include <cstdint>
#include <string>

#include "cxx/cxx_def.h"

namespace Io
{
    class Endpoint
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(Endpoint);

        enum class Type : uint8_t
        {
            Ipv4,
            Ipv6,
            WebSocket,
            Serial
        };

        virtual ~Endpoint() = default;

        Type type() const { return m_type; }

    protected:
        explicit Endpoint(Type type) : m_type(type) {}

    private:
        Type m_type;
    };

    class NetworkEndpoint : public Endpoint
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(NetworkEndpoint);

        uint16_t port() const { return m_port; }

    protected:
        NetworkEndpoint(Type type, uint16_t port) : Endpoint(type), m_port(port) {}

    private:
        uint16_t m_port;
    };

    class Ipv4Endpoint : public NetworkEndpoint
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(Ipv4Endpoint);

        explicit Ipv4Endpoint(const std::string &address, uint16_t port)
            : NetworkEndpoint(Type::Ipv4, port), m_address(address) {}

        const std::string &address() const { return m_address; }

    private:
        std::string m_address;
    };

    class Ipv6Endpoint : public NetworkEndpoint
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(Ipv6Endpoint);

        Ipv6Endpoint(const std::string &address, uint16_t port, uint32_t scopeId)
            : NetworkEndpoint(Type::Ipv6, port), m_address(address), m_scopeId(scopeId) {}

        const std::string &address() const { return m_address; }
        uint32_t scopeId() const { return m_scopeId; }

    private:
        std::string m_address;
        uint32_t m_scopeId;
    };

    class WebSocketEndpoint : public NetworkEndpoint
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(WebSocketEndpoint);

        WebSocketEndpoint(const std::string &host, uint16_t port,
                          const std::string &path, bool secure)
            : NetworkEndpoint(Type::WebSocket, port)
            , m_host(host), m_path(path), m_secure(secure) {}

        const std::string &host() const { return m_host; }
        const std::string &path() const { return m_path; }
        bool secure() const { return m_secure; }

    private:
        std::string m_host;
        std::string m_path;
        bool m_secure;
    };

    class SerialEndpoint : public Endpoint
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(SerialEndpoint);

        SerialEndpoint(const std::string &path, uint32_t baudRate)
            : Endpoint(Type::Serial), m_path(path), m_baudRate(baudRate) {}

        const std::string &path() const { return m_path; }
        uint32_t baudRate() const { return m_baudRate; }

    private:
        std::string m_path;
        uint32_t m_baudRate;
    };
} // namespace Io

#endif // IO_ENDPOINT_H
```

加一种新的通信方式 = 加一个枚举值 + 一个子类，不改任何已有虚函数。

### 传输接口

`io/iotransport.h`：

```cpp
/**
 * @file iotransport.h
 * @brief Declares the byte transport interface.
 */

#ifndef IO_IOTRANSPORT_H
#define IO_IOTRANSPORT_H

#include "cxx/cxx_def.h"
#include "io/endpoint.h"
#include "io/io_def.h"
#include "io/io_types.h"
#include "io/pendingqueue.h"
#include "io/timingwheel.h"
#include "io/tokenbucket.h"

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

#endif // IO_IOTRANSPORT_H
```

**为什么没有 `isOpen()`**：连接是否就绪由 `open()`、`send()`、`close()` 返回的 `Result` 表达；在线离线由心跳能力的 `online(id, bool)` 回调统一通知。再加一个查询接口，就多一处状态可能与回调不一致的地方。

`io/iotransportset.h`：

```cpp
/**
 * @file iotransportset.h
 * @brief Declares the transport collection interface.
 */

#ifndef IO_IOTRANSPORTSET_H
#define IO_IOTRANSPORTSET_H

#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/iotransport.h"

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

#endif // IO_IOTRANSPORTSET_H
```

三个方法的分工：

| 方法 | 作用 |
| --- | --- |
| `transport(id)` | 按通道编号取传输对象，第一次取时创建并缓存 |
| `categoryOf(id)` | 报告该通道属于哪个传输类别，核心据此决定它和其它通道共享哪套配额 |
| `domainSpecs()` | 报告本插件提供了哪些类别的资源需求，核心据此创建配额规则 |

后两个方法与传输方式无关，核心不解析类别标识的含义。类别的划分依据与资源约束的实现见第 27 章。

### 插件契约

`io/iioplugin.h`：

```cpp
/**
 * @file iioplugin.h
 * @brief Declares the plugin contract of the IO module.
 */

#ifndef IO_IIOPLUGIN_H
#define IO_IIOPLUGIN_H

#include <string>

#include "pluma/pluma.h"

#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/io_types.h"
#include "io/pendingqueue.h"
#include "io/timingwheel.h"
#include "io/tokenbucket.h"
#include "io/iotransportset.h"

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

#endif // IO_IIOPLUGIN_H
```

这是全工程唯一以 `I` 开头的类——只有插件契约需要"这是一个接口"的标记。

### 验证

写个文件把头文件全包含一遍，能编译就说明接口定义没问题：

```cpp
// compile_test.cpp
#include "io/io_def.h"
#include "io/io_types.h"
#include "io/pendingqueue.h"
#include "io/timingwheel.h"
#include "io/tokenbucket.h"
#include "io/endpoint.h"
#include "io/iotransport.h"
#include "io/iotransportset.h"
#include "io/iofilter.h"
#include "io/ioobserver.h"
#include "io/iotask.h"
#include "io/ioflowcontrol.h"
#include "io/sequencecodec.h"
#include "io/dataframer.h"
#include "io/iocapability.h"
#include "io/iioplugin.h"

int main()
{
    return 0;
}
```

### 本章小结

- 端点类族用虚基类 + 子类，加新通信方式只加子类。
- `IoTransport` 四个方法，没有 `isOpen()`。
- `IIoPlugin` 是唯一以 `I` 开头的类。

---

## 第 11 章 主接口

`io/ioloop.h` 是整个模块对调用方暴露的唯一入口，也是发布后冻结的接口。

```cpp
/**
 * @file ioloop.h
 * @brief Declares the frozen main interface of the IO module.
 */

#ifndef IO_IOLOOP_H
#define IO_IOLOOP_H

#include <optional>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/dataframer.h"
#include "io/endpoint.h"
#include "io/io_def.h"
#include "io/iofilter.h"
#include "io/ioflowcontrol.h"
#include "io/ioobserver.h"
#include "io/iotask.h"
#include "io/iotransportset.h"
#include "io/sequencecodec.h"

namespace Io
{
    class IoLoop
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoLoop);

        virtual Io::Result initial(const IoConfig &config,
                                   const std::vector<IoTransportSet *> &transportSets) = 0;
        virtual void addFilter(IoFilter *filter) = 0;
        virtual void addObserver(IoObserver *observer) = 0;
        virtual void addTask(IoTask *task) = 0;
        virtual void addSequenceCodec(const SequenceCodec *codec) = 0;
        virtual void addDataFramer(const DataFramer *framer) = 0;
        virtual void addFlowControl(IoFlowControl *flowControl) = 0;

        virtual bool addCapability(IoCapability *capability) = 0;
        virtual bool removeCapability(IoCapability *capability) = 0;
        virtual IoCapability *queryInterface(const Iid &iid) = 0;
        virtual const IoCapability *queryInterface(const Iid &iid) const = 0;

        virtual Io::Result open(Id id, const Endpoint &endpoint) = 0;
        virtual Io::Result close(Id id) = 0;
        virtual std::optional<RequestId> request(Id id, const cxx::byte_array &data,
                                                 const RequestOptions &options,
                                                 const CompletionHandler &handler) = 0;
        virtual void sendOnly(Id id, const cxx::byte_array &data) = 0;
        virtual void onPush(const PushHandler &handler) = 0;
        virtual void cancel(RequestId requestId) = 0;

        virtual void run() = 0;
        virtual void stop() = 0;
        virtual bool isRunning() const = 0;

        virtual Io::Result cleanup() = 0;
    };

    template <typename T>
    T *queryInterface(IoLoop *loop)
    {
        return static_cast<T *>(loop->queryInterface(T::IID));
    }
} // namespace Io

#endif // IO_IOLOOP_H
```

### 方法顺序的讲究

| 分组 | 方法 | 顺序依据 |
| --- | --- | --- |
| 初始化 | `initial` | 先配置，后启用 |
| 钩子注册 | 6 个 `add*` | 核心主动调用扩展 |
| 能力注册 | `addCapability`、`removeCapability`、`queryInterface` | 调用方主动调用扩展 |
| 业务操作 | `open`、`close`、`request`、`sendOnly`、`onPush`、`cancel` | 通道生命周期 + 三种场景 + 取消 |
| 运行控制 | `run`、`stop`、`isRunning` | 生命周期 |
| 清理 | `cleanup` | 最后释放 |

### 关于 const 指针

| 参数 | 类型 | 原因 |
| --- | --- | --- |
| `config` | `const IoConfig &` | 只读 |
| `transportSet` | `IoTransportSet *` | 懒创建写缓存 |
| `filter`、`observer`、`task` | 非 const 指针 | 钩子方法会修改自身状态 |
| `codec`、`framer` | `const` 指针 | 方法是 `const`，核心只读调用 |
| `flowControl` | 非 const 指针 | 插件在 `pause`/`resume` 中改连接状态 |
| `capability` | 非 const 指针 | 能力对象需经非 const 的 `queryInterface` 取回 |

### 一个必须记住的约定

`request()` 返回 `RequestId`，但它有三种可能的结局：

| 结局 | 返回值 | 回调 |
| --- | --- | --- |
| 入队成功 | `std::optional`，包含有效 `RequestId` | 之后必有且仅有一次回调 |
| 入队被拒 | 空 `std::optional` | 立即回调 `Backpressure` |
| 参数非法 | 空 `std::optional` | 立即回调 `InvalidArgument` |

返回值用 `std::optional`，不占用任何具体编号作为无效标记——这样请求编号的位数与取值范围完全由业务决定。

回调总共五种结果：成功、超时、发送失败、取消、入队被拒。**同一请求只会有其中一种。**

### 本章小结

- `IoLoop` 是调用方的唯一入口，发布后冻结。
- 六个钩子入口 + 三个能力方法 + 四个业务方法 + 三个运行方法 + 两个生命周期方法。
- `request()` 返回值区分入队成功与被拒。

---

# 第三篇 让数据真正流动

## 第 12 章 插件的公共基类

每个插件都要写"打开、关闭、维护发送状态"这些重复代码。抽到 `IoBase` 里。

### basetransport.h

```cpp
/**
 * @file basetransport.h
 * @brief Declares the common transport base class for IO plugins.
 */

#ifndef IOBASE_BASETRANSPORT_H
#define IOBASE_BASETRANSPORT_H

#include "cxx/cxx_def.h"
#include "io/dataframer.h"
#include "io/io_def.h"
#include "io/iotransport.h"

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

#endif // IOBASE_BASETRANSPORT_H
```

### basetransport.cpp

```cpp
/**
 * @file basetransport.cpp
 * @brief Implements the common transport base class for IO plugins.
 */

#include "iobase/basetransport.h"

#include "cxx/logger.h"

void IoBase::BaseTransport::onData(const Io::DataHandler &handler)
{
    m_handler = handler;
}

void IoBase::BaseTransport::setFramer(const Io::DataFramer *framer)
{
    m_framer = framer;
}

void IoBase::BaseTransport::notifyData(const cxx::byte_array &data)
{
    m_rxBuffer += data;

    if (m_rxBuffer.size() > DEFAULT_MAX_RX_BUFFER_SIZE)
    {
        LOG_ERROR("receive buffer overflow. size:%zu", m_rxBuffer.size());
        m_rxBuffer.clear();
        return;
    }

    if (nullptr == m_framer)
    {
        return;
    }

    std::vector<cxx::byte_array> frames;
    std::size_t consumed{0};
    m_framer->split(m_rxBuffer, frames, consumed);

    if (consumed > 0)
    {
        m_rxBuffer.erase(m_rxBuffer.begin(), m_rxBuffer.begin() + consumed);
    }

    for (const auto &frame : frames)
    {
        if (m_handler)
        {
            m_handler(frame);
        }
    }
}
```

### 为什么需要 m_rxBuffer

TCP 是字节流，没有消息边界。一次 `send` 的内容可能被拆成多块到达，也可能多块合成一块到达。

缓冲区把字节攒起来，等凑够一整条报文再交给上层。

> **警告**：缓冲必须有上限。对端可能只发半包就再也不发了，没有上限内存会一直涨直到进程被杀掉。

### basetransportset.h

```cpp
/**
 * @file basetransportset.h
 * @brief Declares the transport set base class for IO plugins.
 */

#ifndef IOBASE_BASETRANSPORTSET_H
#define IOBASE_BASETRANSPORTSET_H

#include <atomic>
#include <deque>
#include <map>
#include <memory>

#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/iotransportset.h"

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

#endif // IOBASE_BASETRANSPORTSET_H
```

### basetransportset.cpp

```cpp
/**
 * @file basetransportset.cpp
 * @brief Implements the transport set base class for IO plugins.
 */

#include "iobase/basetransportset.h"

Io::IoTransport *IoBase::BaseTransportSet::transport(Io::Id id)
{
    auto iter = m_transports.find(id);
    if (m_transports.end() != iter)
    {
        return iter->second.get();
    }

    Io::IoTransport *transport = createTransport(id);
    if (nullptr == transport)
    {
        return nullptr;
    }

    m_transports.emplace(id, std::unique_ptr<Io::IoTransport>(transport));
    return transport;
}
```

**懒创建**：第一次用到某个通道编号时才创建传输对象，用了就缓存。

### 派生类要做什么

只剩三件事：

| 方法 | 职责 | 失败情形 |
| --- | --- | --- |
| `open` | 建立连接，置 `m_opened = true` | 连接失败、参数非法 |
| `send` | 把字节交给通信库 | 连接未开、缓冲满 |
| `close` | 关闭连接，清 `m_opened` | — |

### 本章小结

- `BaseTransport` 管接收缓冲与解包，派生类只管打开/发送/关闭。
- `BaseTransportSet` 按通道编号懒创建并缓存。
- 接收缓冲必须有上限。

---

## 第 13 章 核心线程

核心线程做两件事：跑任务队列，每拍推进一次状态。

### 核心循环的骨架

```cpp
/**
 * @file ioloop.cpp
 * @brief Implements the main loop of the IO module.
 */

#include "io/ioloop.h"

#include <atomic>
#include <condition_variable>
#include <functional>
#include <mutex>
#include <queue>
#include <thread>

#include "cxx/logger.h"

namespace Io
{
    class IoLoopImpl : public IoLoop
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoLoopImpl);

        Io::Result initial(const IoConfig &config,
                           const std::vector<IoTransportSet *> &transportSets) override;
        void run() override;
        void stop() override;
        bool isRunning() const override;
        Io::Result cleanup() override;

        void post(std::function<void()> task);

    private:
        void loop();
        void tick();

        std::thread m_thread;
        std::mutex m_mutex;
        std::condition_variable m_cond;
        std::queue<std::function<void()>> m_tasks;
        std::atomic<bool> m_running{false};
    };
} // namespace Io
```

### 线程的启停

```cpp
void Io::IoLoopImpl::run()
{
    m_running = true;
    m_thread = std::thread([this]() { this->loop(); });
}

void Io::IoLoopImpl::stop()
{
    m_running = false;
    m_cond.notify_all();

    if (m_thread.joinable())
    {
        m_thread.join();
    }
}

bool Io::IoLoopImpl::isRunning() const
{
    return m_running;
}

Io::Result Io::IoLoopImpl::cleanup()
{
    stop();

    {
        std::lock_guard<std::mutex> lock(m_mutex);
        std::queue<std::function<void()>> empty;
        m_tasks.swap(empty);
    }

    return Io::Result{};
}
```

### 主循环

```cpp
void Io::IoLoopImpl::post(std::function<void()> task)
{
    {
        std::lock_guard<std::mutex> lock(m_mutex);
        m_tasks.push(std::move(task));
    }
    m_cond.notify_one();
}

void Io::IoLoopImpl::loop()
{
    while (m_running)
    {
        {
            std::unique_lock<std::mutex> lock(m_mutex);
            m_cond.wait_for(lock, std::chrono::milliseconds(1), [this]() {
                return !m_running || !m_tasks.empty();
            });

            while (!m_tasks.empty())
            {
                auto task = std::move(m_tasks.front());
                m_tasks.pop();
                lock.unlock();
                task();
                lock.lock();
            }
        }

        this->tick();
    }
}

void Io::IoLoopImpl::tick()
{
    // 超时扫描、调度派发、周期任务都在这里
}
```

### 三个细节值得说

**为什么用 `wait_for` 而不是 `wait`**

`wait` 会一直睡到有人投递任务。定时任务（超时扫描、心跳）就永远没机会执行了。`wait_for` 带 1ms 超时，每毫秒醒一次，醒来即使没任务也继续跑循环——这就是"每拍"的由来。

**为什么执行任务前要解锁**

任务里很可能再调 `post`。持锁执行会死锁（`post` 要拿同一把锁）。

**为什么 m_running 用原子**

别的线程调 `stop()` 时要能立刻看到状态变化。

### 验证线程模型

```cpp
// test_loop.cpp
#include <atomic>
#include <iostream>
#include <thread>

int main()
{
    std::atomic<int> counter{0};

    auto producer = std::thread([&counter]() {
        for (int i = 0; i < 100; ++i)
        {
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
            ++counter;
        }
    });

    auto consumer = std::thread([&counter]() {
        while (counter < 100)
        {
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
            ++counter;
        }
    });

    producer.join();
    consumer.join();
    std::cout << "counter: " << counter << std::endl;
    return 0;
}
```

**期望输出**：

```
counter: 100
```

### 本章小结

- 核心线程：`wait_for` + 条件变量，每毫秒醒一次。
- 执行任务前必须解锁，否则任务里再 `post` 会死锁。
- `m_running` 用原子变量。

---

## 第 14 章 注册钩子与能力

### 成员变量

```cpp
class IoLoopImpl : public IoLoop
{
    // ... 前面的成员 ...

private:
    std::vector<IoFilter *> m_filters;
    std::vector<IoObserver *> m_observers;
    std::vector<IoTask *> m_tasks;
    const SequenceCodec *m_codec{nullptr};
    const DataFramer *m_framer{nullptr};
    IoFlowControl *m_flowControl{nullptr};
    std::map<Iid, IoCapability *> m_capabilities;
};
```

### 钩子注册

```cpp
void Io::IoLoopImpl::addFilter(IoFilter *filter)
{
    m_filters.push_back(filter);
}

void Io::IoLoopImpl::addObserver(IoObserver *observer)
{
    m_observers.push_back(observer);
}

void Io::IoLoopImpl::addTask(IoTask *task)
{
    m_tasks.push_back(task);
}

void Io::IoLoopImpl::addSequenceCodec(const SequenceCodec *codec)
{
    m_codec = codec;
}

void Io::IoLoopImpl::addDataFramer(const DataFramer *framer)
{
    m_framer = framer;
}

void Io::IoLoopImpl::addFlowControl(IoFlowControl *flowControl)
{
    m_flowControl = flowControl;
}
```

前三个是多实例（可以有多个过滤器、多个观察者、多个任务），后三个是单实例（一个协议只有一个编解码器、一个分帧器、一个背压控制器）。

### 能力注册与查询

```cpp
bool Io::IoLoopImpl::addCapability(IoCapability *capability)
{
    if (nullptr == capability)
    {
        return false;
    }

    const Iid &iid = capability->info().iid;
    if (m_capabilities.find(iid) != m_capabilities.end())
    {
        return false;
    }

    m_capabilities.emplace(iid, capability);
    return true;
}

bool Io::IoLoopImpl::removeCapability(IoCapability *capability)
{
    for (auto iter = m_capabilities.begin(); iter != m_capabilities.end(); ++iter)
    {
        if (iter->second == capability)
        {
            m_capabilities.erase(iter);
            return true;
        }
    }
    return false;
}

Io::IoCapability *Io::IoLoopImpl::queryInterface(const Iid &iid)
{
    auto iter = m_capabilities.find(iid);
    if (m_capabilities.end() == iter)
    {
        return nullptr;
    }
    return iter->second;
}

const Io::IoCapability *Io::IoLoopImpl::queryInterface(const Iid &iid) const
{
    auto iter = m_capabilities.find(iid);
    if (m_capabilities.end() == iter)
    {
        return nullptr;
    }
    return iter->second;
}
```

### 验证

```cpp
// test_capability.cpp
#include <cassert>
#include <iostream>

class FakeCapability : public Io::IoCapability
{
public:
    DELETE_CLASS_DEFAULT_OPERATION_V(FakeCapability);

    CapabilityInfo info() const override
    {
        CapabilityInfo result;
        result.iid = m_iid;
        result.familyName = "Fake";
        return result;
    }

    void setIid(const Io::Iid &iid) { m_iid = iid; }

private:
    Io::Iid m_iid{};
};

int main()
{
    FakeCapability fake;
    Io::Iid iid{};
    iid[0] = 1;
    fake.setIid(iid);

    Io::IoLoopImpl loop;
    Io::Result result = loop.initial(Io::IoConfig{}, {});
    assert(result);

    assert(loop.addCapability(&fake));
    assert(loop.queryInterface(iid) == &fake);
    assert(!loop.addCapability(&fake));       // 重复注册失败
    assert(loop.removeCapability(&fake));
    assert(nullptr == loop.queryInterface(iid));

    Io::Iid unknown{};
    unknown[0] = 9;
    assert(nullptr == loop.queryInterface(unknown));

    std::cout << "capability ok" << std::endl;
    return 0;
}
```

**期望输出**：

```
capability ok
```

### 一个所有权约定

钩子对象和能力对象的**所有权归调用方**。核心只保存指针，不负责销毁。

所以调用方要保证：核心停止运行之前，这些对象一直活着。

### 本章小结

- 前三个钩子多实例，后三个单实例。
- 能力表以 `Iid` 为键，重复注册返回 false。
- 钩子和能力对象归调用方所有，核心只借用。

---

## 第 15 章 加载插件

用 Pluma 在运行时扫描并加载插件。

### iopluginset.h

```cpp
/**
 * @file iopluginset.h
 * @brief Declares the plugin loader of the IO module.
 */

#ifndef IO_IOPLUGINSET_H
#define IO_IOPLUGINSET_H

#include <string>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/io_types.h"
#include "io/pendingqueue.h"
#include "io/timingwheel.h"
#include "io/tokenbucket.h"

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

#endif // IO_IOPLUGINSET_H
```

### iopluginset.cpp

```cpp
/**
 * @file iopluginset.cpp
 * @brief Implements the plugin loader of the IO module.
 */

#include "io/iopluginset.h"

#include <atomic>
#include <deque>
#include <map>
#include <memory>

#include "cxx/logger.h"
#include "io/iioplugin.h"

namespace Io
{
    class IoPluginSetImpl : public IoPluginSet
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(IoPluginSetImpl);

        Io::Result load(const std::string &folder) override;
        void unload() override;
        std::vector<std::string> pluginIds() const override;

    private:
        plumaless::Host m_host;
        std::map<std::string, std::unique_ptr<IIoPlugin>> m_plugins;
    };
} // namespace Io
```

> **注意**：Pluma 各版本的 API 略有差异，下面的 `plumaless::Host` 写法按项目里 Pluma 的实际用法调整。

```cpp
Io::Result Io::IoPluginSetImpl::load(const std::string &folder)
{
    m_host.acceptProviderType<Io::IIoPluginProvider>();

    if (!m_host.loadFromFolder(folder, true))
    {
        LOG_ERROR("load plugin folder failed. folder:%s", folder.c_str());
        return Io::Result{Io::Status::IoError};
    }

    auto providers = m_host.getProviders<Io::IIoPluginProvider>();

    for (auto &provider : providers)
    {
        std::unique_ptr<Io::IIoPlugin> plugin(provider->create());
        if (nullptr == plugin)
        {
            continue;
        }

        const std::string id = plugin->id();
        if (m_plugins.find(id) != m_plugins.end())
        {
            LOG_ERROR("duplicate plugin id. id:%s", id.c_str());
            continue;
        }

        Io::Result result = plugin->initial();
        if (!result)
        {
            LOG_ERROR("plugin init failed. id:%s", id.c_str());
            plugin->cleanup();
            continue;
        }

        m_plugins.emplace(id, std::move(plugin));
    }

    return Io::Result{};
}

void Io::IoPluginSetImpl::unload()
{
    for (auto &item : m_plugins)
    {
        item.second->cleanup();
    }
    m_plugins.clear();
    m_host.unloadAll();
}

std::vector<std::string> Io::IoPluginSetImpl::pluginIds() const
{
    std::vector<std::string> result;
    result.reserve(m_plugins.size());
    for (const auto &item : m_plugins)
    {
        result.push_back(item.first);
    }
    return result;
}
```

### 插件侧

```cpp
/**
 * @file libhvioplugin.h
 * @brief Declares the libhv WebSocket plugin entry.
 */

#ifndef LIBHVPLUGIN_LIBHVIOPLUGIN_H
#define LIBHVPLUGIN_LIBHVIOPLUGIN_H

#include <string>

#include "pluma/pluma.h"

#include "cxx/cxx_def.h"
#include "io/iioplugin.h"
#include "io/iotransportset.h"

namespace LibhvPlugin
{
    class LibhvIoPlugin : public Io::IIoPlugin
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION(LibhvIoPlugin);

        std::string id() const override;
        Io::Result initial() override;
        Io::IoTransportSet *transportSet() override;
        Io::Result cleanup() override;

    private:
        LibhvTransportSet m_transportSet;
    };
} // namespace LibhvPlugin

PLUMA_INHERIT_PROVIDER(LibhvPlugin::LibhvIoPlugin, Io::IIoPlugin)

#endif // LIBHVPLUGIN_LIBHVIOPLUGIN_H
```

```cpp
/**
 * @file libhvioplugin.cpp
 * @brief Implements the libhv WebSocket plugin entry.
 */

#include "libhvioplugin.h"

#include "libhvtransportset.h"

namespace LibhvPlugin
{
    std::string LibhvIoPlugin::id() const
    {
        return "LibhvPlugin";
    }

    Io::Result LibhvIoPlugin::initial()
    {
        return Io::Result{};
    }

    Io::IoTransportSet *LibhvIoPlugin::transportSet()
    {
        return &m_transportSet;
    }

    Io::Result LibhvIoPlugin::cleanup()
    {
        return Io::Result{};
    }
} // namespace LibhvPlugin

PLUMA_PROVIDER_SOURCE(Io::IIoPlugin, IO_PLUGIN_VERSION, IO_PLUGIN_LOWEST_VERSION)
```

### connector.cpp

```cpp
/**
 * @file connector.cpp
 * @brief Registers the libhv WebSocket plugin provider.
 */

#include <pluma/pluma.h>

#include "libhvioplugin.h"

PLUMA_CONNECTOR bool connect(pluma::Host &host)
{
    host.registerProvider<LibhvPlugin::LibhvIoPluginProvider>();
    return true;
}
```

### CMake

```cmake
# LibhvPlugin/CMakeLists.txt
add_library(LibhvPlugin SHARED
    src/libhvioplugin.cpp
    src/connector.cpp
    src/libhvtransport.cpp
    src/libhvtransportset.cpp
)

target_include_directories(LibhvPlugin PUBLIC include)
target_link_libraries(LibhvPlugin PRIVATE IoBase Io hv)

set_target_properties(LibhvPlugin PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY ${PLUGINS_DIR}/io
)
```

### 验证

```cpp
// test_plugin.cpp
#include <iostream>

#include "io/iopluginset.h"

int main()
{
    Io::IoPluginSet plugins;
    Io::Result result = plugins.load("plugins/io");
    if (!result)
    {
        std::cout << "load failed" << std::endl;
        return 1;
    }

    for (const auto &id : plugins.pluginIds())
    {
        std::cout << "loaded: " << id << std::endl;
    }
    return 0;
}
```

**期望输出**：

```
loaded: LibhvPlugin
```

### 失败处理的原则

| 失败点 | 处理 |
| --- | --- |
| 目录不存在 | 视为无插件，不报错 |
| 某个插件加载失败 | 记录原因，继续处理其它插件 |
| 插件初始化失败 | 清理该插件并卸载，其余不受影响 |
| 标识重复 | 拒绝后加载者，保留先加载者 |

单个插件的问题不应导致整个模块不可用。

### 本章小结

- 扫描目录 → 实例化 → 初始化 → 入表。
- 标识重复拒绝后加载者。
- 单插件失败不影响其它插件。

---

## 第 16 章 WebSocket 收发

### libhvtransport.h

```cpp
/**
 * @file libhvtransport.h
 * @brief Declares the WebSocket transport implementation.
 */

#ifndef LIBHVPLUGIN_LIBHVTRANSPORT_H
#define LIBHVPLUGIN_LIBHVTRANSPORT_H

#include <hv/WebSocketClient.h>

#include "cxx/cxx_def.h"
#include "iobase/basetransport.h"

namespace LibhvPlugin
{
    class LibhvTransport : public IoBase::BaseTransport
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION(LibhvTransport);

        Io::Result open(const Io::Endpoint &endpoint) override;
        Io::Result send(const cxx::byte_array &data) override;
        Io::Result close() override;

        void onOpen();
        void onMessage(const hv::WebSocketMessagePtr &message);
        void onClose();

    private:
        hv::WebSocketClient m_client;
    };
} // namespace LibhvPlugin

#endif // LIBHVPLUGIN_LIBHVTRANSPORT_H
```

### libhvtransport.cpp

```cpp
/**
 * @file libhvtransport.cpp
 * @brief Implements the WebSocket transport.
 */

#include "libhvtransport.h"

#include "cxx/logger.h"
#include "io/endpoint.h"

Io::Result LibhvPlugin::LibhvTransport::open(const Io::Endpoint &endpoint)
{
    const auto *ws = dynamic_cast<const Io::WebSocketEndpoint *>(&endpoint);
    if (nullptr == ws)
    {
        return Io::Result{Io::Status::InvalidArgument};
    }

    m_client.onopen = [this]() { this->onOpen(); };
    m_client.onmessage = [this](const hv::WebSocketMessagePtr &message) {
        this->onMessage(message);
    };
    m_client.onclose = [this]() { this->onClose(); };

    const std::string url = ws->secure()
        ? "wss://" + ws->host() + ":" + std::to_string(ws->port()) + ws->path()
        : "ws://" + ws->host() + ":" + std::to_string(ws->port()) + ws->path();

    m_client.open(url.c_str());
    m_opened = true;
    return Io::Result{};
}

Io::Result LibhvPlugin::LibhvTransport::send(const cxx::byte_array &data)
{
    if (!m_opened)
    {
        return Io::Result{Io::Status::Disconnected};
    }

    m_client.send(data.data(), data.size());
    return Io::Result{};
}

Io::Result LibhvPlugin::LibhvTransport::close()
{
    if (m_opened)
    {
        m_client.close();
        m_opened = false;
    }
    return Io::Result{};
}

void LibhvPlugin::LibhvTransport::onOpen()
{
    LOG_INFO("websocket connected");
}

void LibhvPlugin::LibhvTransport::onMessage(const hv::WebSocketMessagePtr &message)
{
    notifyData(cxx::byte_array(message->data.begin(), message->data.end()));
}

void LibhvPlugin::LibhvTransport::onClose()
{
    LOG_INFO("websocket closed");
    m_opened = false;
}
```

### libhvtransportset.h / .cpp

```cpp
/**
 * @file libhvtransportset.h
 * @brief Declares the WebSocket transport collection.
 */

#ifndef LIBHVPLUGIN_LIBHVTRANSPORTSET_H
#define LIBHVPLUGIN_LIBHVTRANSPORTSET_H

#include "cxx/cxx_def.h"
#include "iobase/basetransportset.h"

namespace LibhvPlugin
{
    class LibhvTransportSet : public IoBase::BaseTransportSet
    {
    protected:
        Io::IoTransport *createTransport(Io::Id id) override;
    };
} // namespace LibhvPlugin

#endif // LIBHVPLUGIN_LIBHVTRANSPORTSET_H
```

```cpp
/**
 * @file libhvtransportset.cpp
 * @brief Implements the WebSocket transport collection.
 */

#include "libhvtransportset.h"

#include "libhvtransport.h"

Io::IoTransport *LibhvPlugin::LibhvTransportSet::createTransport(Io::Id)
{
    return new(std::nothrow) LibhvTransport();
}
```

插件还要声明每个通道属于哪个传输类别，以及本插件提供的资源约束实例。libhv 插件的 TCP、UDP、WebSocket 都走网卡，归入网络类：

```cpp
Io::IoTransport *LibhvPlugin::LibhvTransportSet::createTransport(Io::Id id)
{
    addCategory(id, App::NETWORK_CATEGORY_ID);       // 网络类
    return new(std::nothrow) LibhvTransport();
}

LibhvPlugin::LibhvTransportSet::LibhvTransportSet()
{
    auto *spec = new Io::ByteDomainSpec();
    spec->m_categoryId = App::NETWORK_CATEGORY_ID;
    spec->m_maxPendingBytes = 64 * 1024;
    spec->m_pacingInterval = Io::Duration{1};
    addDomainSpec(spec);
}
```

`NETWORK_CATEGORY_ID` 是本工程约定的类别标识。多个插件用同一个标识，就自动归入同一类别、共享一套配额。插件没有填写的参数（窗口大小、队列上限、令牌桶速率）由核心采用 `IoConfig` 的默认参数补齐；接收缓冲与接收队列的水位属于每通道参数，由配置统一给出，不在类别声明里。

### 关键：回调在插件线程

libhv 的 `onmessage` 回调运行在 libhv 自己的线程上，不在核心线程。

```mermaid
sequenceDiagram
    participant P as libhv 线程
    participant L as 核心线程
    participant S as 业务代码

    P->>P: onmessage 收到字节
    P->>P: notifyData 拷贝并解包
    P->>L: 投递 handleData 任务
    L->>L: 路由：应答匹配 or 推送
    L-->>S: 业务回调
```

插件线程只做两件事：拷贝数据、投递任务。它不解析、不修改核心状态。

### send 必须如实报告成败

```cpp
Io::Result LibhvPlugin::LibhvTransport::send(const cxx::byte_array &data)
{
    if (!m_opened)
    {
        return Io::Result{Io::Status::Disconnected};
    }
    ...
}
```

核心靠这个返回值决定：发送失败就立即回调业务 `SendFailed`，不再重传。

如果 `send` 永远返回成功，核心会一直重发一个根本发不出去的包，直到超时。

### 本章小结

- 插件只实现打开/发送/关闭三件事。
- 插件回调在插件线程，只拷贝数据 + 投递任务。
- `send` 必须如实返回成败。

---

# 第四篇 实现完整功能

## 第 17 章 请求-应答引擎

这是整个模块最核心的部分。核心要做：排队、发送、等应答、超时重传、匹配应答。

### 请求上下文

一个请求从生到死，所有信息都装在一个结构体里。

```cpp
/**
 * @file requestengine.h
 * @brief Declares the request engine of the IO module.
 */

#ifndef IO_REQUESTENGINE_H
#define IO_REQUESTENGINE_H

#include <atomic>
#include <deque>
#include <map>
#include <optional>
#include <unordered_map>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/io_types.h"
#include "io/pendingqueue.h"
#include "io/timingwheel.h"
#include "io/tokenbucket.h"

namespace Io
{
    enum class RequestState : uint8_t
    {
        Pending,
        Inflight,
        Completed,
        Timeout,
        Canceled,
        SendFailed
    };

    struct RequestContext
    {
        RequestId requestId{};
        Id id{0};
        WireSeq wireSeq{0};
        int retryCount{0};
        uint32_t generation{0};

        TimePoint requestDeadline{};
        TimePoint attemptDeadline{};
        TimePoint enqueueTime{};
        TimePoint sendTime{};

        RequestOptions options{};
        CompletionHandler handler{};

        RequestState state{RequestState::Pending};
    };

    enum class TimerKind : uint8_t
    {
        Total,      // 总预算到期
        Attempt     // 单次尝试到期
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
} // namespace Io

#endif // IO_REQUESTENGINE_H
```

**四个时间戳各有分工**：

| 字段 | 记录什么 | 用在哪 |
| --- | --- | --- |
| `requestDeadline` | 总预算到期时刻 | 判定请求是否彻底结束 |
| `attemptDeadline` | 本次尝试到期时刻 | 判定要不要重传 |
| `enqueueTime` | 入队时刻 | 老化提升、排队年龄检查 |
| `sendTime` | 本次发出时刻 | 采集 RTT 样本 |

**generation 是版本号**，作用见第 22 章。

**两种定时条目**：请求在队列里时登记 `Total` 条目（按总预算计时），发出后登记 `Attempt` 条目（按单次尝试计时）。时间轮的实现见第 22 章。

### 请求引擎的成员

```cpp
class RequestEngine
{
public:
    RequestEngine(const IoConfig &config,
                  const std::vector<IoTransportSet *> &transportSets);

    std::optional<RequestId> submit(Id id, const cxx::byte_array &data,
                                    const RequestOptions &options,
                                    const CompletionHandler &handler);

    void dispatch(TimePoint now);
    void handleData(Id id, const cxx::byte_array &data, TimePoint now);
    void cancel(RequestId requestId);
    void onTimeout(const TimerEntry &entry, TimePoint now);

private:
    void finish(RequestContext &ctx, Status status, const cxx::byte_array &data);
    void cleanupOrders(RequestId requestId);
    double drainRate() const;
    IoTransport *transportOf(Id id) const;
    Iid categoryOf(Id id) const;

    std::map<WireSeq, RequestId> m_orders;
    std::vector<RequestContext> m_inflight;
    std::unordered_map<RequestId, RequestContext> m_contexts;
    std::map<RequestId, cxx::byte_array> m_payloads;
    std::atomic<RequestId> m_nextRequestId{1};
    std::atomic<WireSeq> m_nextWireSeq{1};

    IoConfig m_config;
    std::vector<IoTransportSet *> m_transportSets;
    std::map<Iid, TrafficDomain *> m_domains;
    std::map<Iid, PendingQueue> m_pending;
    TimingWheel m_wheel;

    const SequenceCodec *m_codec{nullptr};
    const DataFramer *m_framer{nullptr};
    std::vector<IoFilter *> m_filters;
    std::vector<IoObserver *> m_observers;
    PushHandler m_pushHandler;

    std::deque<Duration> m_rttSamples;
};
```

`m_payloads` 存原始数据。重传时要用原始数据重新编码（因为序号变了），不能拿上次编好序号的版本改。

`drainRate()` 返回所属类别的窗口排出速率（包/秒），由窗口大小与实测 RTT 算出，第 24 章说明。

`transportOf(id)` 与 `categoryOf(id)` 是两个查询助手：在全部插件的 `m_transportSets` 中按 `Io::Id` 找到所属集合，再取传输对象或传输类别标识：

```cpp
Io::IoTransport *Io::RequestEngine::transportOf(Id id)
{
    for (auto *set : m_transportSets)
    {
        if (auto *transport = set->transport(id))
        {
            return transport;
        }
    }
    return nullptr;
}

Io::Iid Io::RequestEngine::categoryOf(Id id) const
{
    for (auto *set : m_transportSets)
    {
        if (auto *transport = set->transport(id))
        {
            return set->categoryOf(id);
        }
    }
    return {};
}
```

`m_transportSets` 可以包含多个通信库插件的传输集合（例如 libhv 插件与 Asio 插件），`transportOf` 按 `Io::Id` 统一路由，核心不关心编号属于哪个插件。

### 提交请求

```cpp
std::optional<RequestId> Io::RequestEngine::submit(Id id, const cxx::byte_array &data,
                                                   const RequestOptions &options,
                                                   const CompletionHandler &handler)
{
    const TimePoint now = std::chrono::steady_clock::now();

    RequestContext ctx;
    ctx.requestId = m_nextRequestId++;
    ctx.id = id;
    ctx.options = options;
    ctx.handler = handler;
    ctx.requestDeadline = now + options.timeout * (options.maxRetries + 1);
    ctx.enqueueTime = now;
    ctx.state = RequestState::Pending;

    // 入队准入：按所属类别的排队深度估算，排到队也来不及就直接拒
    const auto &queue = m_pending[categoryOf(id)];
    const auto estimatedWait = std::chrono::duration_cast<Duration>(
        std::chrono::duration<double>(queue.size() / this->drainRate()));
    if (now + estimatedWait >= ctx.requestDeadline)
    {
        ctx.handler(ctx.requestId, Io::Result{Io::Status::Backpressure}, {});
        return std::nullopt;
    }

    m_contexts.emplace(ctx.requestId, ctx);
    m_payloads.emplace(ctx.requestId, data);
    m_pending[categoryOf(id)].push(ctx);
    m_domains[categoryOf(id)]->onEnqueued();      // 待发计数加一
    return ctx.requestId;
}
```

**为什么要有准入检查**：一个请求最多活 `T × (K + 1)`。如果按当前排队速度它排到队就已经超预算了，那让它占着队列位置干等到超时毫无意义。直接在入口拒绝，调用方能立刻知道结果。

### 派发

```cpp
void Io::RequestEngine::dispatch(TimePoint now)
{
    for (auto &[categoryId, queue] : m_pending)
    {
        if (queue.empty())
        {
            continue;
        }

        TrafficDomain *domain = m_domains[categoryId];
        RequestContext ctx;
        if (!queue.pop(ctx, now))
        {
            continue;
        }
        domain->onDequeued();                  // 待发计数减一

        // 单通道在途上限：防止一个通道独占整类配额
        if (该通道在途数 >= 单通道在途上限)
        {
            queue.push(ctx);
            domain->onEnqueued();              // 退回队列，计数加回
            continue;
        }

        // 第一次超时检查
        if (now >= ctx.requestDeadline)
        {
            finish(ctx, Io::Status::Timeout, {});
            continue;
        }

        // 准备发送
        ctx.wireSeq = m_nextWireSeq++;
        m_orders[ctx.wireSeq] = ctx.requestId;

        cxx::byte_array payload = m_payloads[ctx.requestId];
        if (m_codec && !m_codec->encode(payload, ctx.wireSeq))
        {
            m_orders.erase(ctx.wireSeq);
            finish(ctx, Io::Status::SendFailed, {});
            continue;
        }

        for (auto *filter : m_filters)
        {
            payload = filter->onSend(payload);
        }

        // 第二次超时检查
        if (now >= ctx.requestDeadline)
        {
            m_orders.erase(ctx.wireSeq);
            finish(ctx, Io::Status::Timeout, {});
            continue;
        }

        const std::size_t cost = domain->costOf(payload);
        if (!domain->tryAcquire(cost, now))
        {
            queue.push(ctx);              // 所属类别配额不足，退回本类别队列
            domain->onEnqueued();          // 退回队列，计数加回
            continue;
        }

        Io::Result result = transportOf(ctx.id)->send(payload);
        if (!result)
        {
            m_orders.erase(ctx.wireSeq);
            finish(ctx, Io::Status::SendFailed, {});
            continue;
        }

        domain->onSent(cost, now);
        ctx.attemptDeadline = std::min(now + ctx.options.timeout, ctx.requestDeadline);
        ctx.sendTime = now;
        ctx.state = RequestState::Inflight;
        ctx.generation += 1;

        m_inflight.push_back(ctx);
        m_wheel.add(makeEntry(ctx, TimerKind::Attempt, ctx.attemptDeadline), now);
    }
}
```

### 为什么要检查两次超时

`encode`（写序号）和 `onSend`（加密、压缩）都要花时间。做完这些如果已经超时，就别发了——发了也是白发，对端收到也没人管。

第一次检查在出队后（排队可能已经耗掉了不少时间），第二次检查在所有变换之后。

### 匹配应答

```cpp
void Io::RequestEngine::handleData(Id id, const cxx::byte_array &data, TimePoint now)
{
    WireSeq seq{0};
    if (m_codec && !m_codec->decode(data, seq))
    {
        return;
    }

    auto iter = m_orders.find(seq);
    if (m_orders.end() == iter)
    {
        // 迟到的应答，或者根本不是应答
        if (m_pushHandler)
        {
            m_pushHandler(id, data);
        }
        return;
    }

    const RequestId requestId = iter->second;
    auto ctxIter = m_contexts.find(requestId);
    if (m_contexts.end() == ctxIter)
    {
        return;
    }

    RequestContext &ctx = ctxIter->second;
    ctx.state = RequestState::Completed;
    ctx.generation += 1;                  // 使轮中旧条目失效
    m_rttSamples.push_back(now - ctx.sendTime);   // 采集 RTT 样本

    ctx.handler(requestId, Io::Result{Io::Status::Ok}, data);
    finish(ctx, Io::Status::Ok, {});
}
```

### 结束请求

```cpp
void Io::RequestEngine::finish(RequestContext &ctx, Io::Status status,
                               const cxx::byte_array &data)
{
    switch (status)
    {
    case Io::Status::Ok:
        ctx.state = RequestState::Completed;
        break;
    case Io::Status::Timeout:
        ctx.state = RequestState::Timeout;
        break;
    case Io::Status::Canceled:
        ctx.state = RequestState::Canceled;
        break;
    default:
        ctx.state = RequestState::SendFailed;
        break;
    }

    // 代次加一，让时间轮里的旧条目全部失效
    ctx.generation += 1;

    if (ctx.handler)
    {
        ctx.handler(ctx.requestId, Io::Result{status}, data);
    }

    cleanupOrders(ctx.requestId);
    m_contexts.erase(ctx.requestId);
    m_payloads.erase(ctx.requestId);

    for (auto iter = m_inflight.begin(); iter != m_inflight.end(); ++iter)
    {
        if (iter->requestId == ctx.requestId)
        {
            m_inflight.erase(iter);
            break;
        }
    }
}

void Io::RequestEngine::cleanupOrders(RequestId requestId)
{
    // 一个请求可能有多个序号（重传过），必须一次删干净
    for (auto iter = m_orders.begin(); iter != m_orders.end();)
    {
        if (iter->second == requestId)
        {
            iter = m_orders.erase(iter);
        }
        else
        {
            ++iter;
        }
    }
}
```

**`cleanupOrders` 的关键**：重传会让一个请求有多个序号。只删当前那个的话，迟到的旧序号还能查到，触发第二次回调。

### 超时重传

```cpp
void Io::RequestEngine::onTimeout(const TimerEntry &entry, TimePoint now)
{
    auto iter = m_contexts.find(entry.requestId);
    if (m_contexts.end() == iter)
    {
        return;
    }

    RequestContext &ctx = iter->second;

    // 代次不匹配说明这个条目已经过期
    if (entry.generation != ctx.generation)
    {
        return;
    }

    // 总预算到期
    if (TimerKind::Total == entry.kind)
    {
        finish(ctx, Io::Status::Timeout, {});
        return;
    }

    // 重试次数用尽
    if (ctx.retryCount >= ctx.options.maxRetries)
    {
        finish(ctx, Io::Status::Timeout, {});
        return;
    }

    // 重传
    ctx.retryCount += 1;
    ctx.wireSeq = m_nextWireSeq++;
    m_orders[ctx.wireSeq] = ctx.requestId;

    cxx::byte_array payload = m_payloads[ctx.requestId];
    if (m_codec && !m_codec->encode(payload, ctx.wireSeq))
    {
        m_orders.erase(ctx.wireSeq);
        finish(ctx, Io::Status::SendFailed, {});
        return;
    }

    for (auto *filter : m_filters)
    {
        payload = filter->onSend(payload);
    }

    ctx.attemptDeadline = std::min(now + ctx.options.timeout, ctx.requestDeadline);
    Io::Result result = transportOf(ctx.id)->send(payload);
    if (!result)
    {
        m_orders.erase(ctx.wireSeq);
        finish(ctx, Io::Status::SendFailed, {});
        return;
    }

    ctx.sendTime = now;
    ctx.generation += 1;
    m_wheel.add(makeEntry(ctx, TimerKind::Attempt, ctx.attemptDeadline), now);

    for (auto *observer : m_observers)
    {
        observer->onRetried(ctx.id, ctx.wireSeq);
    }
}
```

### 取消请求

```cpp
void Io::RequestEngine::cancel(RequestId requestId)
{
    auto iter = m_contexts.find(requestId);
    if (m_contexts.end() == iter)
    {
        return;
    }

    RequestContext &ctx = iter->second;
    ctx.generation += 1;
    finish(ctx, Io::Status::Canceled, {});
}
```

### 只发不收

```cpp
void Io::RequestEngine::sendOnly(Id id, const cxx::byte_array &data)
{
    const TimePoint now = std::chrono::steady_clock::now();

    TrafficDomain *domain = m_domains[categoryOf(id)];
    if (!domain->tryAcquire(data.size(), now))
    {
        for (auto *observer : m_observers)
        {
            observer->onBackpressure(id);
        }
        return;
    }

    cxx::byte_array payload = data;
    const WireSeq seq = m_nextWireSeq++;
    if (m_codec && !m_codec->encode(payload, seq))
    {
        return;
    }

    for (auto *filter : m_filters)
    {
        payload = filter->onSend(payload);
    }

    domain->onSent(domain->costOf(payload), now);
    transportOf(id)->send(payload);
    // 不记 orders，不进 inflight，不进时间轮
}
```

只发不收走所属类别的配额，与请求-应答的待发队列隔离；过载时优先削减这类无需确认的流量。

### 验证

用一个假传输对象模拟对端：

```cpp
// test_request.cpp
class EchoTransport : public Io::IoTransport
{
public:
    DELETE_CLASS_DEFAULT_OPERATION_V(EchoTransport);

    void onData(const Io::DataHandler &handler) override { m_handler = handler; }
    Io::Result open(const Io::Endpoint &) override { return Io::Result{}; }

    Io::Result send(const cxx::byte_array &data) override
    {
        if (m_reply)
        {
            m_handler(data);      // 假装对端立刻回 ACK
        }
        return Io::Result{};
    }

    Io::Result close() override { return Io::Result{}; }

    void setReply(bool reply) { m_reply = reply; }

private:
    Io::DataHandler m_handler;
    bool m_reply{true};
};
```

测试场景：

| 场景 | 期望 |
| --- | --- |
| 正常应答 | 回调一次，状态成功 |
| 对端不回 | 重试 3 次后回调超时，共 4 次发送 |
| 迟到应答 | 无第二次回调 |
| 发送失败 | 回调 `SendFailed`，不重传 |

### 本章小结

- 请求有明确的生命周期状态。
- 重传换新序号，映射表要一次删干净。
- 代次机制保证已结束的请求不会收到第二次回调。
- 发送失败与超时分两种结果，失败不重传。
- 入队前做准入检查，注定超时的请求直接拒。

---

## 第 18 章 解包与序号

两个协议层钩子：序号编解码 + 字节流分帧。

### 一个测试协议

协议定为：2 字节大端序号 + 4 字节长度 + 载荷。序号宽度与 `WireSeq = uint16_t` 一致。

### 序号编解码

```cpp
/**
 * @file testcodec.h
 * @brief Declares a test sequence codec and data framer.
 */

#ifndef APP_TESTCODEC_H
#define APP_TESTCODEC_H

#include <cstddef>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/dataframer.h"
#include "io/sequencecodec.h"

namespace App
{
    class TestCodec : public Io::SequenceCodec
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(TestCodec);

        bool encode(cxx::byte_array &data, Io::WireSeq seq) const override
        {
            cxx::byte_array header;
            header.resize(2);
            header[0] = static_cast<cxx::byte>((seq >> 8) & 0xFF);
            header[1] = static_cast<cxx::byte>(seq & 0xFF);
            data.insert(data.begin(), header.begin(), header.end());
            return true;
        }

        bool decode(const cxx::byte_array &data, Io::WireSeq &seq) const override
        {
            if (data.size() < 2)
            {
                return false;
            }
            seq = static_cast<Io::WireSeq>(
                (static_cast<std::uint16_t>(data[0]) << 8) |
                static_cast<std::uint16_t>(data[1]));
            return true;
        }
    };
} // namespace App

#endif // APP_TESTCODEC_H
```

`encode` 把 2 字节序号插到报文最前面，`decode` 从最前面读出 2 字节。这里序号占 2 字节，与 `WireSeq = uint16_t` 一致；换一种协议时改 `WireSeq` 的定义，同时改这里的读写字节数即可。

### 分帧器

```cpp
class TestFramer : public Io::DataFramer
{
public:
    DELETE_CLASS_DEFAULT_OPERATION_V(TestFramer);

    std::size_t split(const cxx::byte_array &buffer,
                      std::vector<cxx::byte_array> &frames,
                      std::size_t &consumed) const override
    {
        consumed = 0;
        frames.clear();

        constexpr std::size_t headerSize = 6;   // 2 字节序号 + 4 字节长度

        std::size_t offset = 0;
        while (buffer.size() - offset >= headerSize)
        {
            // 前 2 字节是序号，跳过；后 4 字节是长度
            std::size_t length = 0;
            for (int i = 0; i < 4; ++i)
            {
                length = (length << 8) | static_cast<std::size_t>(buffer[offset + 2 + i]);
            }

            if (buffer.size() - offset - headerSize < length)
            {
                break;      // 半包，等下次
            }

            cxx::byte_array frame(buffer.begin() + offset + headerSize,
                                  buffer.begin() + offset + headerSize + length);
            frames.push_back(std::move(frame));
            offset += headerSize + length;
        }

        consumed = offset;
        return frames.size();
    }
};
```

### 分帧器的核心逻辑

```
while 剩余字节够一个头:
    读出长度
    if 剩余字节 < 长度:
        break          ← 半包，停下等下次
    切出一帧
    offset += 头 + 长度
consumed = offset
```

三种情况：

| 情况 | 表现 |
| --- | --- |
| 完整帧 | 切出来，`consumed` 前进 |
| 半包 | `break`，`consumed` 停在前一帧末尾，缓冲保留 |
| 多帧连在一起 | 循环切出多帧，`consumed` 一次前进到底 |

### 注册

```cpp
loop.addSequenceCodec(&codec);
loop.addDataFramer(&framer);
```

### 验证

```cpp
// test_framer.cpp
#include <cassert>
#include <iostream>

int main()
{
    App::TestFramer framer;

    cxx::byte_array buffer;
    // 帧1：序号 1（2 字节），长度 3（4 字节），载荷 "abc"
    buffer.push_back(0); buffer.push_back(1);
    buffer.push_back(0); buffer.push_back(0); buffer.push_back(0); buffer.push_back(3);
    buffer.push_back('a'); buffer.push_back('b'); buffer.push_back('c');
    // 帧2：序号 2（2 字节），长度 2（4 字节），载荷 "de"
    buffer.push_back(0); buffer.push_back(2);
    buffer.push_back(0); buffer.push_back(0); buffer.push_back(0); buffer.push_back(2);
    buffer.push_back('d'); buffer.push_back('e');

    std::vector<cxx::byte_array> frames;
    std::size_t consumed = 0;
    framer.split(buffer, frames, consumed);

    assert(2 == frames.size());
    assert(9 == consumed);               // (2+4)+3 + (2+4)+2
    assert(3 == frames[0].size());
    assert(2 == frames[1].size());

    // 半包：只给帧1的头和一半载荷
    cxx::byte_array half;
    half.push_back(0); half.push_back(1);
    half.push_back(0); half.push_back(0); half.push_back(0); half.push_back(3);
    half.push_back('a');

    frames.clear();
    consumed = 0;
    framer.split(half, frames, consumed);
    assert(0 == frames.size());
    assert(0 == consumed);               // 半包不消费任何字节

    std::cout << "framer ok" << std::endl;
    return 0;
}
```

**期望输出**：

```
framer ok
```

### 一个关键点

**半包时 `consumed` 必须是 0**。

如果半包也报告消费了字节，缓冲里剩下的半截数据就被丢掉了，对端再发的后半截就拼不上了。

### 本章小结

- 序号编解码由协议层实现，核心只管调用。
- 分帧器要能处理完整帧、半包、多帧连在一起。
- 半包时 `consumed` 保持 0，缓冲保留等下次。

---

## 第 19 章 心跳能力

心跳是能力，同时也是周期任务。

### 接口

```cpp
/**
 * @file heartbeat.h
 * @brief Declares the heartbeat capability.
 */

#ifndef IOCAPACITIES_HEARTBEAT_H
#define IOCAPACITIES_HEARTBEAT_H

#include <functional>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/endpoint.h"
#include "io/iocapability.h"
#include "io/iotask.h"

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
        void markAlive(Id id);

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

#endif // IOCAPACITIES_HEARTBEAT_H
```

### 目标管理

```cpp
void Io::Heartbeat::enabled(bool value)
{
    m_enabled = value;
}

void Io::Heartbeat::interval(const Duration &value)
{
    m_interval = value;
}

void Io::Heartbeat::missLimit(int value)
{
    m_missLimit = value;
}

void Io::Heartbeat::addTarget(Id id, const Endpoint &endpoint)
{
    for (auto &target : m_targets)
    {
        if (target.id == id)
        {
            target.endpoint = endpoint;
            return;
        }
    }

    Target target;
    target.id = id;
    target.endpoint = endpoint;
    m_targets.push_back(target);
}

void Io::Heartbeat::removeTarget(Id id)
{
    for (auto iter = m_targets.begin(); iter != m_targets.end(); ++iter)
    {
        if (iter->id == id)
        {
            m_targets.erase(iter);
            return;
        }
    }
}

void Io::Heartbeat::online(const std::function<void(Id, bool)> &handler)
{
    m_onlineHandler = handler;
}
```

**`removeTarget` 不触发离线回调**：目标在执行长任务时不是掉线。

### 分批发送

一万台设备，每拍（1ms）全发一遍肯定不行。要分成很多拍。

```cpp
void Io::Heartbeat::tick(const TimePoint now)
{
    if (!m_enabled || m_targets.empty())
    {
        return;
    }

    // 槽数 = 一个心跳周期能分多少拍
    const auto slots = std::max<std::size_t>(
        1, static_cast<std::size_t>(m_interval.count()) / 1);

    // 每拍发多少个
    const auto batchSize = std::max<std::size_t>(
        1, (m_targets.size() + slots - 1) / slots);

    // 按 id 哈希分槽，保证同一目标每拍落在同一槽
    const auto currentSlot = static_cast<std::size_t>(
        now.time_since_epoch().count() % slots);

    std::size_t sent = 0;
    for (auto &target : m_targets)
    {
        if (sent >= batchSize)
        {
            break;
        }

        const auto slot = std::hash<Id>{}(target.id) % slots;
        if (slot != currentSlot)
        {
            continue;
        }

        if (target.missed >= m_missLimit)
        {
            if (target.online)
            {
                target.online = false;
                if (m_onlineHandler)
                {
                    m_onlineHandler(target.id, false);
                }
            }
            continue;
        }

        ++target.missed;
        ++sent;
    }
}
```

### 为什么要分槽

如果按"每拍取前 N 个"，第 10000 个目标要等 10000 拍才轮到一次，前面的目标每拍都轮到——心跳周期完全乱套。

分槽保证每个目标按固定节奏被检查。

**为什么按 id 哈希而不是顺序**：顺序分槽会让前一批目标被反复检查、后一批饿死。哈希打散更均匀。

### 在线状态的处理

数据正常收发也算在线。实现是让心跳订阅 `IoObserver`：

```cpp
/**
 * @file heartbeatobserver.h
 * @brief Declares the observer that feeds the heartbeat liveness state.
 */

#ifndef IOCAPACITIES_HEARTBEATOBSERVER_H
#define IOCAPACITIES_HEARTBEATOBSERVER_H

#include "cxx/cxx_def.h"
#include "io/ioobserver.h"

namespace Io
{
    class Heartbeat;

    class HeartbeatObserver : public IoObserver
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(HeartbeatObserver);

        explicit HeartbeatObserver(Heartbeat *heartbeat) : m_heartbeat(heartbeat) {}

        void onSent(Id id, std::size_t) override { m_heartbeat->markAlive(id); }
        void onReceived(Id id, std::size_t) override { m_heartbeat->markAlive(id); }
        void onRetried(Id, WireSeq) override {}
        void onTimeout(Id, RequestId) override {}
        void onBackpressure(Id) override {}

    private:
        Heartbeat *m_heartbeat;
    };
} // namespace Io

#endif // IOCAPACITIES_HEARTBEATOBSERVER_H
```

```cpp
void Io::Heartbeat::markAlive(Id id)
{
    for (auto &target : m_targets)
    {
        if (target.id != id)
        {
            continue;
        }

        target.missed = 0;
        if (!target.online)
        {
            target.online = true;
            if (m_onlineHandler)
            {
                m_onlineHandler(id, true);
            }
        }
        return;
    }
}
```

### 注册

```cpp
Heartbeat heartbeat;
HeartbeatObserver observer(&heartbeat);

loop.addCapability(&heartbeat);   // 调用方能查得到
loop.addTask(&heartbeat);         // 核心每拍调它
loop.addObserver(&observer);      // 数据收发时通知它

heartbeat.enabled(true);
heartbeat.interval(Duration{30000});
heartbeat.addTarget(1, endpoint);
heartbeat.online([](Io::Id id, bool isOnline) {
    LOG_INFO("target %llu online:%d", id, isOnline);
});
```

### 验证

| 场景 | 期望 |
| --- | --- |
| 默认关闭 | 无心跳流量 |
| 某目标连续 5 拍无应答 | 回调离线 |
| 中途收到应答 | 计数清零，回调在线 |
| `removeTarget` | 不再发心跳，**不触发离线回调** |

### 本章小结

- 心跳是能力 + 周期任务，一个对象注册两次。
- 分槽保证每个目标按固定节奏被检查。
- `removeTarget` 只停心跳，不报离线。

---

## 第 20 章 限流与统计

### 令牌桶

```cpp
/**
 * @file tokenbucket.h
 * @brief Declares the token bucket rate limiter.
 */

#ifndef IO_TOKENBUCKET_H
#define IO_TOKENBUCKET_H

#include <cstddef>

#include "cxx/cxx_def.h"
#include "io/io_def.h"

namespace Io
{
    class TokenBucket
    {
    public:
        TokenBucket(int rate, int burst);

        bool tryAcquire(std::size_t count, TimePoint now);
        void setRate(int rate);

    private:
        void refill(TimePoint now);

        int m_rate;
        int m_burst;
        double m_tokens;
        TimePoint m_lastRefill;
    };
} // namespace Io

#endif // IO_TOKENBUCKET_H
```

```cpp
/**
 * @file tokenbucket.cpp
 * @brief Implements the token bucket rate limiter.
 */

#include "io/tokenbucket.h"

#include <algorithm>

Io::TokenBucket::TokenBucket(int rate, int burst)
    : m_rate(rate)
    , m_burst(burst)
    , m_tokens(static_cast<double>(burst))
    , m_lastRefill(std::chrono::steady_clock::now())
{
}

void Io::TokenBucket::refill(TimePoint now)
{
    const auto elapsed = std::chrono::duration<double, std::milli>(
        now - m_lastRefill).count();
    if (elapsed <= 0)
    {
        return;
    }

    m_tokens = std::min(static_cast<double>(m_burst),
                        m_tokens + elapsed * m_rate / 1000.0);
    m_lastRefill = now;
}

bool Io::TokenBucket::tryAcquire(std::size_t count, TimePoint now)
{
    refill(now);

    if (m_tokens < static_cast<double>(count))
    {
        return false;
    }

    m_tokens -= static_cast<double>(count);
    return true;
}

void Io::TokenBucket::setRate(int rate)
{
    m_rate = rate;
}
```

**三个细节**：

- 令牌数用 `double`。用整数的话，`rate = 100` 时每毫秒补 0.1 个会被截断成 0，桶永远补不满。
- `min(m_burst, ...)` 保证桶不无限涨。
- 初始满桶（`m_tokens = burst`），模块刚启动就能立刻发一批。

### 令牌桶归属

每个字节类传输类别持有自己的令牌桶，按该类别的速率与容量补充；核心另有一个心跳桶，速率为活跃数 / 心跳周期。

只发不收的数据不进待发队列，发出时直接消耗所属类别的令牌配额。它与请求-应答共用同一个类别的配额，但请求-应答还额外占用在途窗口，因此批量单向数据不会挤掉正在等待应答的请求。

### 待发队列

```cpp
/**
 * @file pendingqueue.h
 * @brief Declares the prioritized pending request queue.
 */

#ifndef IO_PENDINGQUEUE_H
#define IO_PENDINGQUEUE_H

#include <vector>

#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/requestengine.h"

namespace Io
{
    class PendingQueue
    {
    public:
        PendingQueue(std::size_t layerCount, Duration agingThreshold, Duration urgentMargin);

        void push(const RequestContext &ctx);
        bool pop(RequestContext &out, TimePoint now);
        std::size_t size() const;

    private:
        std::size_t pickLayer(TimePoint now) const;

        std::vector<std::vector<RequestContext>> m_layers;
        Duration m_agingThreshold;
        Duration m_urgentMargin;
    };
} // namespace Io

#endif // IO_PENDINGQUEUE_H
```

### 选层的逻辑

```cpp
void Io::PendingQueue::push(const RequestContext &ctx)
{
    const auto layer = std::min<std::size_t>(
        static_cast<std::size_t>(std::max(ctx.options.priority, 0)),
        m_layers.size() - 1);

    auto &bucket = m_layers[layer];
    // 层内按 requestDeadline 升序插入
    auto pos = std::upper_bound(bucket.begin(), bucket.end(), ctx,
        [](const RequestContext &a, const RequestContext &b) {
            return a.requestDeadline < b.requestDeadline;
        });
    bucket.insert(pos, ctx);
}

std::size_t Io::PendingQueue::pickLayer(TimePoint now) const
{
    // 其一：老化提升
    // 低优先级的等太久了，逐级往上提
    for (std::size_t layer = m_layers.size(); layer-- > 1;)
    {
        if (m_layers[layer].empty())
        {
            continue;
        }

        const auto &head = m_layers[layer].front();
        if (now - head.enqueueTime >= m_agingThreshold)
        {
            RequestContext promoted = m_layers[layer].front();
            m_layers[layer].erase(m_layers[layer].begin());
            m_layers[layer - 1].push_back(promoted);
            continue;
        }
        break;
    }

    // 其二：紧急插队
    // 快到总预算了，不管什么优先级都先发
    for (std::size_t layer = m_layers.size(); layer-- > 0;)
    {
        if (m_layers[layer].empty())
        {
            continue;
        }

        const auto &head = m_layers[layer].front();
        if (head.requestDeadline - now < m_urgentMargin)
        {
            return layer;
        }
        break;
    }

    // 其三：正常情况，取最高非空层
    for (std::size_t layer = m_layers.size(); layer-- > 0;)
    {
        if (!m_layers[layer].empty())
        {
            return layer;
        }
    }

    return m_layers.size();
}

bool Io::PendingQueue::pop(RequestContext &out, TimePoint now)
{
    const auto layer = pickLayer(now);
    if (layer >= m_layers.size())
    {
        return false;
    }

    out = m_layers[layer].front();
    m_layers[layer].erase(m_layers[layer].begin());
    return true;
}
```

三条规则的优先级：紧急插队 > 老化 > 正常优先级。

紧急插队放最前面，因为它针对的是"马上就超时"的情况——发出去对端还有机会处理（网络延迟、对端处理时间都还有余量），不发就百分之百失败。

### 速率统计

```cpp
/**
 * @file ratestatistic.h
 * @brief Declares the rate statistic capability.
 */

#ifndef IOCAPACITIES_RATESTATISTIC_H
#define IOCAPACITIES_RATESTATISTIC_H

#include <cstddef>

#include "cxx/cxx_def.h"
#include "io/iocapability.h"
#include "io/ioobserver.h"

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
        void rollWindow();

        std::size_t m_sentPackets{0};
        std::size_t m_receivedPackets{0};
        std::size_t m_sentBytes{0};
        std::size_t m_receivedBytes{0};
        std::size_t m_retryCount{0};
        std::size_t m_timeoutCount{0};
        std::size_t m_backpressureCount{0};

        std::size_t m_sentPacketsPerSecond{0};
        std::size_t m_receivedPacketsPerSecond{0};
        std::size_t m_sentBytesPerSecond{0};
        std::size_t m_receivedBytesPerSecond{0};

        TimePoint m_windowStart{std::chrono::steady_clock::now()};
    };
} // namespace Io

#endif // IOCAPACITIES_RATESTATISTIC_H
```

```cpp
void Io::RateStatistic::onSent(Id, std::size_t bytes)
{
    ++m_sentPackets;
    m_sentBytes += bytes;
    rollWindow();
}

void Io::RateStatistic::onReceived(Id, std::size_t bytes)
{
    ++m_receivedPackets;
    m_receivedBytes += bytes;
    rollWindow();
}

void Io::RateStatistic::rollWindow()
{
    const auto now = std::chrono::steady_clock::now();
    if (now - m_windowStart < std::chrono::seconds(1))
    {
        return;
    }

    m_sentPacketsPerSecond = m_sentPackets;
    m_receivedPacketsPerSecond = m_receivedPackets;
    m_sentBytesPerSecond = m_sentBytes;
    m_receivedBytesPerSecond = m_receivedBytes;

    m_sentPackets = 0;
    m_receivedPackets = 0;
    m_sentBytes = 0;
    m_receivedBytes = 0;
    m_windowStart = now;
}
```

固定窗口统计：每秒切换一次，切换时把累计值存成"每秒速率"，计数器清零。

### 本章小结

- 令牌桶限长期速率、允许短时突发。
- 待发队列三条规则：紧急插队 > 老化 > 优先级。
- 速率统计用固定窗口，简单够用。

---

## 第 21 章 过滤器

过滤器在收发链上做字节变换。

### 一个压缩过滤器

```cpp
/**
 * @file compressfilter.h
 * @brief Declares the compression filter.
 */

#ifndef IOFILTERS_COMPRESSFILTER_H
#define IOFILTERS_COMPRESSFILTER_H

#include "cxx/cxx_def.h"
#include "io/iofilter.h"

namespace Io
{
    class CompressFilter : public IoFilter
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(CompressFilter);

        cxx::byte_array onSend(const cxx::byte_array &data) override;
        cxx::byte_array onReceive(const cxx::byte_array &data) override;
    };
} // namespace Io

#endif // IOFILTERS_COMPRESSFILTER_H
```

```cpp
/**
 * @file compressfilter.cpp
 * @brief Implements the compression filter.
 */

#include "compressfilter.h"

#include <zlib.h>

cxx::byte_array Io::CompressFilter::onSend(const cxx::byte_array &data)
{
    if (data.empty())
    {
        return data;
    }

    uLongf bound = compressBound(static_cast<uLong>(data.size()));
    cxx::byte_array result(bound);

    const int ret = compress2(reinterpret_cast<Bytef *>(result.data()),
                               &bound,
                               reinterpret_cast<const Bytef *>(data.data()),
                               static_cast<uLong>(data.size()),
                               Z_BEST_SPEED);
    if (Z_OK != ret)
    {
        return data;       // 压缩失败就原样发
    }

    result.resize(bound);
    return result;
}

cxx::byte_array Io::CompressFilter::onReceive(const cxx::byte_array &data)
{
    if (data.empty())
    {
        return data;
    }

    uLongf bound = static_cast<uLongf>(data.size() * 4);
    cxx::byte_array result(bound);

    const int ret = uncompress(reinterpret_cast<Bytef *>(result.data()),
                               &bound,
                               reinterpret_cast<const Bytef *>(data.data()),
                               static_cast<uLong>(data.size()));
    if (Z_OK != ret)
    {
        return data;
    }

    result.resize(bound);
    return result;
}
```

**压缩失败时原样返回**：宁可发未压缩的数据，也不能把数据丢了。

### 注册与调用

```cpp
Io::CompressFilter filter;
loop.addFilter(&filter);
```

发送链：

```mermaid
flowchart LR
    A["业务数据"] --> B["codec.encode<br/>写入序号"]
    B --> C["filter1.onSend<br/>压缩"]
    C --> D["filter2.onSend<br/>加密"]
    D --> E["transport.send"]
```

接收链：

```mermaid
flowchart LR
    A["transport 收到"] --> B["filter2.onReceive<br/>解密"]
    B --> C["filter1.onReceive<br/>解压"]
    C --> D["framer.split<br/>切帧"]
    D --> E["codec.decode<br/>读序号"]
```

**顺序必须对称**：发送时先压后加，接收时就先解后压。

### 一个必须注意的坑

Filter 是**有状态**的（比如加密要维护会话密钥），所以 `onReceive` 必须在核心线程调用，不能在插件线程调用。

否则两个线程同时改密钥状态会出问题。

这就是为什么接收流程是：插件线程只投递任务 → 核心线程解包 → 核心线程调 `onReceive`。

### 本章小结

- Filter 是收发链上的字节变换，按注册顺序调用。
- 收发顺序必须对称。
- Filter 有状态，必须在核心线程调用。

---

# 第五篇 吃透难点

前四篇把模块搭起来了。这一篇讲透四个最容易写错的机制。

## 第 22 章 时间轮

### 它要解决什么问题

核心每拍要处理所有到期的事件。一万台设备心跳 + 几百个请求在途，每秒可能上万个定时点。

如果每拍都遍历全部定时点找哪些到期了，开销随规模线性增长，不可接受。

时间轮把这件事变成常数时间。

### 比喻：旋转的信箱转盘

想象一个圆形转盘，分成 256 个格子（`W = 256`），一根指针每 1 毫秒（`Δ = 1ms`）走一格，走完一圈 256 毫秒。

每个需要超时的请求是一封信，信封上写着"在第 X 拍检查我"。

```mermaid
flowchart TB
    subgraph WHEEL["转盘（256 格）"]
        G0["格 0"] --- G1["格 1"] --- G2["格 2"] --- GD["格 …"] --- G255["格 255"]
    end
    P["指针<br/>每 1ms 走一格"]
    P -.-> G2
```

### 投递一封信

设当前指针在格 `c`，这封信要 `p` 拍之后检查：

```
目标格 = (c + p) % 256
圈数   = (p - 1) / 256        ← 整数除法
```

**注意目标格依赖当前格**。如果 `c = 0`，`p = 300`，目标格是 `(0 + 300) % 256 = 44`；如果 `c = 10`，目标格是 `(10 + 300) % 256 = 54`。

### 圈数为什么是 (p-1)/W 而不是 p/W

这是最容易写错的一处。

圈数的含义是"到达目标格时，还要再等几圈才真正到期"。

以 4 格、每格 1 拍为例，在第 0 拍登记一个 4 拍后到期的条目，目标格是 `(0 + 4) % 4 = 0`。游标会在第 4 拍第一次到达格 0，此时条目已经到期，应当立即取出。

| 圈数公式 | 第 4 拍发生什么 | 结果 |
| --- | --- | --- |
| `p / W = 1` | 看到圈数为 1，减为 0 留在原格 | 要到第 8 拍才取出，晚了整整一圈 |
| `(p - 1) / W = 0` | 看到圈数为 0 | 立即取出，准点生效 |

再用 `p = 5` 验证：

| 圈数公式 | 过程 | 结果 |
| --- | --- | --- |
| `p / W = 1` | 第 1 拍减为 0，第 9 拍取出 | 晚了 4 拍 |
| `(p - 1) / W = 1` | 第 1 拍减为 0，第 5 拍取出 | 准点 |

`p = 1` 时 `(p-1)/W = 0`，第一拍就取出，也对。

**结论：圈数取 `(p - 1) / W`。**

### 检查一格

指针走到某格时，把这格里的信都取出来看：

```
for each 信 in 当前格:
    if 信.圈数 > 0:
        信.圈数 -= 1        ← 留在原格，等下一圈
    else:
        处理这封信
```

### 走一遍完整例子

设 `T = 50ms`、`K = 3`、`Δ = 1ms`：

```mermaid
sequenceDiagram
    participant L as 核心
    participant W as 转盘

    Note over L: t=0 入队<br/>登记总预算 200ms 的信
    L->>W: 放进对应格

    L->>L: 第 1 次发送
    L->>W: 登记单次尝试 50ms 的信

    Note over W: t=50ms 指针到这格<br/>圈数为 0 → 取出
    W->>L: 触发重传
    L->>W: 登记新的 100ms 的信

    Note over W: t=100ms 同理
    W->>L: 触发重传
    L->>W: 登记新的 150ms 的信

    Note over W: t=150ms 同理
    W->>L: 触发重传
    L->>W: 登记新的 200ms 的信

    Note over W: t=200ms 到期<br/>且重试次数已用尽
    W->>L: 最终超时，回调业务
```

### 代次：解决"已完成的请求又被当成超时"

上面这个流程有个漏洞。请求在 t=40ms 就收到应答成功了，但 t=55ms 那格里的信还在。指针走到时会取出它，如果照常处理，就会对已经成功的请求再回调一次超时。

**解法：给每封信标版本号。**

```cpp
struct TimerEntry
{
    TimePoint deadline{};
    TimerKind kind{TimerKind::Total};
    RequestId requestId{};
    WireSeq wireSeq{0};
    uint32_t rounds{0};
    uint32_t generation{0};
};
```

每个请求自己记着一个 `generation`。每登记一封信就 `generation += 1`，信上抄下当时的值。

取出信时比对：

```
if 信.generation != 请求.generation:
    丢弃        ← 这封信已经过期了
```

**用闹钟类比**：你先后设了 8:00、8:30、9:00 三个闹钟，旧的没删，但每个都标了"第 1 版、第 2 版、第 3 版"，你心里记着"现在是第 3 版"。闹钟响时先看标签，不是第 3 版就不理会。

| 时刻 | 事件 | 转盘里的信 |
| --- | --- | --- |
| t=0 | 入队，信的版本 1 | 格 X：版本 1（总预算） |
| t=5 | 发出，信的版本 2 | 格 X：版本 1；格 Y：版本 2（尝试） |
| t=40 | 收到应答，请求版本变 3 | 格 X：版本 1；格 Y：版本 2 |
| t=55 | 格 Y 的信取出，版本 2 ≠ 3 | **丢弃** |
| t=200 | 格 X 的信取出，版本 1 ≠ 3 | **丢弃** |

这叫**惰性失效**：不主动去删旧信，等它被取出时再判断作废。删信要遍历整个数组，代价高；比对版本号只要一次整数比较。

### 时间跳跃

进程被挂起 10 秒后再恢复，游标要一次走过 25600 格。

**逐格推进**（而不是直接跳到目标格）保证途经的每一格都被处理。被跳过的圈数已经记在条目自身的 `rounds` 上，游标每经过一格减一次，不会漏掉本该到期的条目。

### 本章小结

- 时间轮把"未来某时刻处理我"映射到"转盘某格"。
- 圈数取 `(p-1)/W`，取 `p/W` 会让每个条目整整晚一圈。
- 代次机制让过期条目自然失效，保证回调只触发一次。

---

## 第 23 章 令牌桶

### 比喻：车站售票

把发包想成进站乘车：

- **售票机**按固定速度出票（每秒 `r` 张）
- **票夹**最多装 `B` 张票
- **进站**必须有一张票，没有就得等

对应到 IO 模块：

| 车站 | IO 模块 |
| --- | --- |
| 售票机每秒出 `r` 张票 | 系统每秒产生 `r` 个令牌 |
| 一张票 | 一个令牌（一次发包许可） |
| 票夹装 `B` 张 | 桶容量 `B` |
| 进站花一张票 | 发一个包消耗一个令牌 |
| 票夹满了，新票丢掉 | 桶满了，新令牌丢弃 |
| 没票等售票机 | 桶空了，包等新令牌 |

**令牌和数据包的关系**：一个令牌对应一个包。发一个包消耗一个令牌，包本身不携带令牌。

### 为什么这个模型好

它同时满足两个看似矛盾的需求：

1. **长期平均速率不能超过 `r`**：售票机每秒只出 `r` 张票，你进站再快也快不过出票速度。
2. **允许短时间突发**：票夹里提前囤了票，可以连续快速进站 `B` 次。

**例子**：`r = 100 张/秒`，`B = 20`。

- 平稳时：每秒进站 100 人。
- 前 5 秒没人来，票夹囤满 20 张。
- 突然来 30 人：20 人立刻进站（用囤的票），剩下 10 人按每秒 100 人的速度陆续进站。

如果只用一个"每秒最多 100 人"的硬限制，第二种场景就做不到——30 人要等 300 毫秒才能全进去。

### 补充令牌

```cpp
void Io::TokenBucket::refill(TimePoint now)
{
    const auto elapsed = std::chrono::duration<double, std::milli>(
        now - m_lastRefill).count();
    if (elapsed <= 0)
    {
        return;
    }

    m_tokens = std::min(static_cast<double>(m_burst),
                        m_tokens + elapsed * m_rate / 1000.0);
    m_lastRefill = now;
}
```

三个要点：

- 用**小数**存令牌数。整数的话 `rate = 100` 时每毫秒补 0.1 个会被截断成 0，桶永远补不满。
- `min(m_burst, ...)` 保证桶不无限涨——囤票也不能超过票夹容量。
- `m_lastRefill = now` 要更新，否则下次会重复计算同一段时间。

### 初始满桶

```cpp
m_tokens(static_cast<double>(burst))
```

新桶是满的，模块刚启动时可以立刻发一批数据。这符合"允许突发"的设计意图。

### 令牌桶归属

每个字节类传输类别持有自己的令牌桶，速率与容量由该类别的资源约束给出，插件可在类别声明中覆盖。心跳使用独立的心跳桶，速率为活跃数 / 心跳周期——假设 10000 个目标、心跳周期 30 秒，每秒约 333 个心跳，心跳被摊平到每秒钟。

### 本章小结

- 令牌 = 发包许可，一个令牌对应一个包。
- 令牌桶限长期速率、允许短时突发，两个目标同时满足。
- 补充令牌要用小数，并限制不超过桶容量。
- 不同业务用不同的桶，互不干扰。

---

## 第 24 章 待发调度

### 要平衡的三个目标

1. 高优先级请求应该先发
2. 低优先级请求不能被饿死
3. 快超时的请求应该先发

### 四条规则

```mermaid
flowchart TD
    START["要发一个包"] --> R1{"规则四：紧急插队<br/>剩余时间 < urgentMargin ?"}
    R1 -- 是 --> PICK["发它"]
    R1 -- 否 --> R2{"规则三：老化<br/>等待超 agingThreshold ?"}
    R2 -- 是 --> PROMOTE["提升层级后重来"]
    PROMOTE --> R1
    R2 -- 否 --> R3{"规则二：层内按截止期"}
    R3 --> R4{"规则一：取最高非空层队首"}
    R4 --> PICK
```

### 规则一：分层 + 层内按截止期

优先级数字越小越优先。按优先级分成若干层，每层内部按 `requestDeadline` 升序。

**为什么层内还要按截止期**：同一优先级里，先截止的先发，能多救回几个。

### 规则二：层内按截止期排序

见上。

### 规则三：老化

低优先级层的队首如果等太久了，把它提到上一层。反复提升，直到能被选中。

**为什么要老化**：想象固件升级占满了全部 10 个在途名额，优先级高，单个要传 3 秒。普通控制包优先级低，如果只按优先级排队，它要等固件升级全部结束才轮得上——但它的总预算只有 200 毫秒，早就超时了。

老化让低优先级的包等够 25 毫秒就往上升一层，最终能插进去。

### 规则四：紧急插队

任何层的队首，如果 `requestDeadline - now < urgentMargin`（默认 10 毫秒），无视优先级直接发。

**理由**：它马上就要超时了。发出去对端说不定还能处理一下（网络延迟、对端处理时间都还有余量），不发就百分之百失败。

### 规则之外：入队准入

在请求**进队列**的时候就算一笔账：

```
预估排队时间 = 当前队列长度 / μ
其中 μ = 窗口大小 / RTT
```

如果 `now + 预估排队时间 >= requestDeadline`，说明它排到队也来不及了，直接在入口拒绝，回调 `Backpressure`。

**为什么要在入口拒绝**：让它占着队列位置等超时，不如现在就让业务知道"这条路走不通"。业务可以换个时间重试，或者走别的通道。

### RTT 从哪来

核心在请求发出时记下时刻，收到该请求的应答时算出间隔，作为一次 RTT 采样。核心维护最近若干次采样的滑动平均作为当前 RTT，样本不足时用 `timeout` 作为初始估计。

RTT 只影响排队深度的估算，不影响超时判定。

### 队列容量怎么定

按 Little's Law：队列中的平均请求数 = 到达率 × 平均等待时间。

```
μ = N / RTT                    排出速率（包/秒）
D = T × (K + 1)                可接受的排队延迟上限
maxPending = μ × D
```

`D` 取总预算：调用方从发起请求开始计时，一个请求最多活 `T × (K + 1)`。排队等待不能超过总预算，否则排到队也来不及。

代入 `N = 10`、`RTT = 50ms`、`T = 50ms`、`K = 3`：

```
μ          = 10 / 0.05 = 200 包/秒
D          = 50ms × 4 = 200ms
maxPending = 200 × 0.2 = 40 包
```

`DEFAULT_MAX_PENDING` 取 `N × (K + 1)`，与推导结果一致。

### 老化阈值与紧急插队阈值

```
agingThreshold = T / 2
urgentMargin   = max(Δ × 10, T / 5)
```

代入 `T = 50ms`、`Δ = 1ms`：`agingThreshold = 25ms`、`urgentMargin = 10ms`。

- 老化阈值取单次超时的一半：等了半个超时周期还没轮到，确实被饿着了。
- 紧急插队阈值取 10 毫秒或五分之一个超时，取大者，保证在时钟精度和超时尺度上都看得出来。

### 一个完整场景

固件升级（优先级高、超时 3 秒）占满 10 个在途名额。这时来一个普通控制包（优先级低、`T = 50ms`、`K = 3`、总预算 200 毫秒）：

| 时刻 | 发生什么 | 结果 |
| --- | --- | --- |
| 入队时 | 预估排队时间若超过 200ms | 直接回调 `Backpressure` |
| 入队时 | 预估排队时间够短 | 进入低优先级层 |
| 等待 25ms | 老化触发 | 提升层级 |
| 剩余 10ms | 紧急插队触发 | 排到队首 |
| 排队期间满 200ms | 总预算到期 | 回调超时 |

三条路径都保证业务在 200 毫秒内拿到结果。

### 本章小结

- 四条规则：紧急插队、老化、层内截止期、优先级。
- 老化防饿死，紧急插队抢救快超时的请求。
- 入队准入让注定失败的请求尽早被拒。
- 队列容量按 Little's Law 从 `μ` 和总预算推出。

---

## 第 25 章 接收背压

一万台设备同时高速上报，会把核心压垮。这章讲怎么防。

### 问题出在哪

TCP 本身有背压机制：

```mermaid
flowchart LR
    A["发送方"] -->|"数据"| B["内核接收缓冲"]
    B -->|"应用读取"| C["接收方应用"]
    A -.->|"接收窗口 = 0<br/>发送方被迫停下"| A
```

接收方不读，内核缓冲填满，接收窗口归零，发送方发不动了。**这条链路本来能自动保护我们。**

但我们的架构在中间插了一环：

```mermaid
flowchart LR
    A["发送方"] --> B["内核接收缓冲"]
    B --> C["插件线程"]
    C -->|"post 任务"| D["核心任务队列<br/>无界！"]
    D --> E["核心线程处理"]
```

插件线程收到数据就往核心任务队列里投，队列**没有上限**。发送方一直发，插件就一直投，队列就一直涨——**TCP 的背压链路被切断了**。

后果：内存涨到爆，核心线程忙着处理上报，正常请求被饿死。

### 修复：让背压链路接回去

**其一：每个通道一个有界接收队列**

```cpp
/**
 * @file receivequeue.h
 * @brief Declares the bounded per-channel receive queue.
 */

#ifndef IO_RECEIVEQUEUE_H
#define IO_RECEIVEQUEUE_H

#include <cstddef>
#include <deque>

#include "cxx/cxx_def.h"

namespace Io
{
    class ReceiveQueue
    {
    public:
        explicit ReceiveQueue(std::size_t capacity) : m_capacity(capacity) {}

        void push(const cxx::byte_array &data);
        bool pop(cxx::byte_array &data);
        std::size_t bytes() const { return m_bytes; }
        bool empty() const { return m_items.empty(); }

    private:
        std::size_t m_capacity;
        std::deque<cxx::byte_array> m_items;
        std::size_t m_bytes{0};
    };
} // namespace Io

#endif // IO_RECEIVEQUEUE_H
```

```cpp
void Io::ReceiveQueue::push(const cxx::byte_array &data)
{
    m_items.push_back(data);
    m_bytes += data.size();

    if (m_bytes > m_capacity)
    {
        // 满了：丢最旧的，留最新的
        m_bytes -= m_items.front().size();
        m_items.pop_front();
    }
}

bool Io::ReceiveQueue::pop(cxx::byte_array &data)
{
    if (m_items.empty())
    {
        return false;
    }
    data = m_items.front();
    m_bytes -= data.size();
    m_items.pop_front();
    return true;
}
```

**按字节计量，不按包数**：一包可能是 10 字节也可能是 10MB，只有字节数才真实反映内存压力。

**丢最旧留最新**：高频上报多是遥测数据，仪表盘只关心最新值，堆积的历史样本没意义。

**其二：高低水位**

```mermaid
flowchart LR
    subgraph Q["接收队列（容量 64KB）"]
        A["0"] --- B["25.6KB<br/>低水位 40%"] --- C["51.2KB<br/>高水位 80%"] --- D["64KB"]
    end
```

- 队列字节数 ≥ 高水位 → **暂停这个通道的读取**
- 队列字节数 ≤ 低水位 → **恢复读取**

两个水位之间留 40% 的间隔。为什么要间隔？因为如果高水位低水位一样，队列在阈值附近时会被反复暂停/恢复，抖动得很厉害。

**其三：暂停读取，把压力传回对端**

核心调 `IoFlowControl::pause(id)`，插件暂停从 socket 读数据：

```cpp
void LibhvPlugin::LibhvTransport::pause(Io::Id)
{
    // 停止从 socket 读取
    m_client.stopRead();
}

void LibhvPlugin::LibhvTransport::resume(Io::Id)
{
    m_client.startRead();
}
```

一旦不读了，内核接收缓冲填满 → TCP 接收窗口归零 → **发送方被迫变慢**。

这就是最妙的地方：**核心不需要自己实现限速，TCP 的流量控制已经在做这件事了**，核心只是把链条接回去。

```mermaid
sequenceDiagram
    participant D as 对端
    participant K as 内核缓冲
    participant P as 插件
    participant C as 核心

    C->>P: pause(id)
    Note over P: 停止读取
    D->>K: 继续发
    Note over K: 缓冲填满
    Note over D: 接收窗口 = 0<br/>被迫减速
    C->>P: resume(id)
    Note over P: 恢复读取
```

**其四：批量投递**

插件原来是一个包投一个任务，改成攒一批投一个：

```cpp
void Io::IoLoopImpl::onData(Io::Id id, const cxx::byte_array &data)
{
    auto &queue = m_receiveQueues[id];
    queue.push(data);

    if (queue.bytes() >= m_highWatermarkBytes)
    {
        m_flowControl->pause(id);
    }

    if (!m_dispatchScheduled[id])
    {
        m_dispatchScheduled[id] = true;
        post([this, id]() { this->drainReceiveQueue(id); });
    }
}
```

任务数从"包数"降到"批数"，调度开销大幅下降。

### 临时停用

这两项机制默认生效，调试时如果想临时停掉，注释掉核心里的启动调用行即可。

设计时让每项机制只有一处启动点，注释那一行就完整停用，不会留下半启用状态。

### 本章小结

- 无界队列会切断 TCP 的背压链路。
- 修复：每通道有界队列 + 高低水位 + 暂停恢复 + 批量投递。
- 暂停读取后，压力沿 TCP 传回对端，核心不用自己限速。

---

## 第 26 章 一个设备多个通道

### 从一根线到多根线

设备与通信通道不是一一绑定的。想象一台工业控制器：

- 一条**长连接**始终连着，用来发控制指令、收状态上报，报文小、要求低延迟；
- 一条**短连接**只在需要时建立，用来传几 MB 的固件或日志，报文大、允许慢一些。

一根线不够用，就给这个设备配两根线。在代码里，一根线就是一个 `Io::Id` 对应的 `IoTransport`。

### 一个编号一根线

`IoTransportSet::transport(Io::Id)` 按编号懒创建并缓存一个 `IoTransport`。分配两个 `Io::Id`，就得到两条互不干扰的通道：

```mermaid
flowchart LR
    DEV["设备对象"] --> ID1["Io::Id = 1<br/>控制通道"]
    DEV --> ID2["Io::Id = 2<br/>数据通道"]
    ID1 --> T1["IoTransport 实例 1<br/>长连接"]
    ID2 --> T2["IoTransport 实例 2<br/>短连接"]
    T1 --> L1["独立接收缓冲<br/>独立背压"]
    T2 --> L2["独立接收缓冲<br/>独立背压"]
```

设备对象与 `Io::Id` 的归属关系由**业务层**维护。IO 核心只认识 `Io::Id`，不认识设备对象——这是行业无关原则的要求：核心只处理字节，不认识任何上层对象。

### 通道与类别的分工

| 类别 | 内容 |
| --- | --- |
| 按 `Io::Id` 独立持有 | `IoTransport` 实例、接收缓冲与接收队列、背压暂停/恢复 |
| 按传输类别组织 | 在途窗口与待发队列、速率配额；同类别共享，不同类别独立 |
| 全局一套，按 `Io::Id` / `Io::WireSeq` 区分归属 | 时间轮、序号映射表、超时与重传、速率统计、心跳目标列表 |

用快递站类比：每个通道有自己的收件箱（接收缓冲）和门禁开关（背压）；每类线路有自己的候车区（类别待发队列），同类线路共享一个候车区，不同类线路各有各的；全站共用一张总登记表（序号映射表），按快递单号（`Io::WireSeq`）找到对应订单。传输类别的完整设计见第 27 章。

所以两条通道不会串线，靠的是三条规则：

1. 发送时按请求上下文的 `id` 取对应的 `IoTransport`；
2. 接收时按 `id` 入对应的接收队列；
3. 全局唯一的 `Io::WireSeq` 保证应答匹配回正确请求。

核心不需要为"一个设备多通道"增加任何特殊机制。

### 推送数据怎么找到设备

请求-应答不需要归属映射——发起 `request(id, ...)` 时，调用方传入的完成回调已经捕获了设备对象。

**主动上报**不一样。对端随时可能推来数据，业务层必须知道它属于哪个设备。解决办法是推送回调携带 `Io::Id`：

```cpp
using PushHandler = std::function<void(Id, const cxx::byte_array &)>;
```

业务层用 `Io::Id` 查自己的归属表，找到设备对象：

```cpp
// 业务层：维护 Io::Id → 设备对象 的归属关系
std::map<Io::Id, Device *> idToDevice;

loop.onPush([&idToDevice](Io::Id id, const cxx::byte_array &data) {
    auto iter = idToDevice.find(id);
    if (idToDevice.end() == iter)
    {
        return;
    }
    iter->second->handlePush(data);
});
```

插件层的 `IoTransport::onData(DataHandler)` 签名不变，不带 `Id`。核心在注册 `onData` 时把 `Id` 捕获进闭包：

```cpp
void Io::IoLoopImpl::open(Id id, const Endpoint &endpoint)
{
    auto *transport = transportOf(id);
    transport->onData([this, id](const cxx::byte_array &data) {
        this->onData(id, data);
    });
    transport->open(endpoint);
}
```

插件线程只管把字节交回核心，核心负责把 `Id` 贴回去。这样插件契约保持简洁，推送归属也清清楚楚。

### 打开与关闭通道

`IoLoop` 提供 `open(Id, Endpoint)` 与 `close(Id)`，控制每条通道的生命周期：

```cpp
// 设备打开：分配两个通道编号
const Io::Id controlId = 1;
const Io::Id dataId = 2;

loop.open(controlId, Io::WebSocketEndpoint{"127.0.0.1", 8888, "/ctrl", false});
loop.open(dataId, Io::WebSocketEndpoint{"127.0.0.1", 8888, "/data", false});

idToDevice[controlId] = device;
idToDevice[dataId] = device;

// 大数据传完，关闭短连接，控制通道不受影响
loop.close(dataId);
idToDevice.erase(dataId);
```

关闭一个通道只清除它的 `IoTransport`、接收缓冲与背压状态，其它通道照常工作。

### 本章小结

- 一个 `Io::Id` 对应一个 `IoTransport`；一个设备可持有多个 `Io::Id`，分别用于长连接与短连接。
- `Io::Id → 设备对象` 的归属由业务层维护，核心不认识设备对象。
- 按 `Io::Id` 独立的是通道实例、接收缓冲与背压；发送配额按传输类别组织，见第 27 章。
- 推送回调携带 `Io::Id`，业务层据此定位设备对象。

---

## 第 27 章 传输类别：让各种 IO 互不影响

### 一个必须解决的问题

一台客户端同时连着网卡、CAN 总线、串口、USB，网卡上又同时跑着 TCP、UDP、WebSocket。如果所有传输共用同一个在途窗口和待发队列，那么网络数据一多，就会把 CAN、串口、USB 的数据全挤在后面。

反过来，如果每条通道各建一套完全独立的窗口和队列，又会出现新问题：TCP、UDP、WebSocket 的流量累加起来，可能把同一块网卡的出口撑爆。

两个要求必须同时满足：

1. **各类 IO 互不影响**；
2. **共性代码复用**——无论什么传输，超时、重传、调度、限流的规则完全一致。

### 分组依据：资源上是否互相影响

先看串口。两条串口线是两条独立物理链路，各自的波特率决定容量，一方抢不到另一方的带宽。但它们在主机里并不是各自独立的：两条串口由同一个核心线程串行处理，共享 CPU、中断处理与内核缓冲区。串口 A 灌数据确实会推迟串口 B 的处理。

同样的道理在 CAN 上：一条 CAN 总线上的多个节点共享这条总线，按 ID 优先级做帧级仲裁，谁也不能独占。

所以判断标准只有一条：**这一组传输方式之间，资源上是否互相影响**。互相影响的应当共享一套配额，好让任何一方都吃不掉全部资源。

按这个标准划分传输类别：

| 传输类别 | 成员 | 为什么归在一起 |
| --- | --- | --- |
| 网络类 | TCP、UDP、WebSocket、ICMP | 都走网卡，共享出口带宽与主机资源 |
| CAN 类 | 所有 CAN 通道 | 同一总线上的节点共享带宽并参与仲裁 |
| 串口类 | 所有串口通道 | 共享核心线程与主机资源 |
| USB 类 | 所有 USB 通道 | 共享 USB 控制器带宽与主机资源 |

**类别之间不共享配额**。串口 115200 波特率最多 11.5 KB/s，网卡是 Gbps 量级，两者不共享任何带宽或缓冲；若放进同一个配额池，网卡满速会瞬间耗尽全部令牌，串口的请求再也发不出去——把"轻微影响"放大成了"完全阻塞"。而且这个方向的影响是不对称的：网卡满速会拖慢串口，串口满速对网卡几乎没有影响。

跨类别的影响由**核心线程的公平调度**承担：核心每拍按类别轮流取待发队列，任何单一类别都无法独占线程。

### 类别的计量方式：继承表达差异

不同类别的资源计量单位不同：网络类按字节，CAN、串口、USB 按帧。这个差异用继承表达，比用一个结构体加一堆开关清晰得多。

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
        -m_rxBytes size_t
        -m_pacingInterval Duration
    }
    class FrameDomain {
        -m_frameInterval Duration
        -m_preserveOrder bool
        -m_maxBufferedFrames size_t
    }
    TrafficDomain <|-- ByteStreamDomain
    TrafficDomain <|-- FrameDomain
```

**基类只放所有类别都有的东西**：类别标识、在途窗口、待发队列。待发字节上限、令牌桶、帧间隔这些只在对应子类里出现，基类和其他子类完全看不到。

| 子类 | 计量单位 | 特有成员 | 资源约束 |
| --- | --- | --- | --- |
| `ByteStreamDomain` | 字节 | 字节令牌桶、待发字节上限、pacing 间隔 | 配合通道的字节水位暂停读取，靠 TCP 接收窗口把压力回传给对端 |
| `FrameDomain` | 帧 | 帧间隔、保帧序、帧数缓冲上限 | 不用字节水位，不采用暂停读取策略 |

`kind()` 返回计量方式的标签，用于注册时校验同一类别标识的一致性：

```cpp
enum class DomainKind : uint8_t { Byte, Frame };
```

**为什么不做一个大而全的结构体，靠填不同值区分**：那相当于用数据值模拟类型，基类会塞满只有部分子类用得上的字段，每加一种类别都要往里加字段。继承让每个类的成员都是它真正需要的，新增类别不改既有类。

### 帧域为什么不暂停读取

网络类的背压链路是：通道的接收队列到高水位 → 暂停读取 → 内核接收缓冲填满 → TCP 接收窗口归零 → 对端减速。

按帧收发的类别没有这条链路。串口的对端并不知道宿主是否在读取，暂停读取只会丢数据；CAN 总线上的节点也不会因为某个接收方不读而自动减速。

因此按帧收发的类别，其接收约束由所属资源约束域的帧数缓冲上限承担：缓冲放不下就丢弃最旧的帧，再用帧间隔 pacing 与保帧序控制节奏。具体硬件缓冲的暂停与恢复，由插件的 `IoFlowControl` 钩子实现。

注意接收侧的两层职责是分开的：**通道**负责接收队列与字节水位（网络类），**资源约束域**负责帧数缓冲上限（按帧收发的类别）。

### 类别由插件声明，实例由核心创建

插件在 `IoTransportSet` 上声明两件事：每个通道属于哪个类别（`categoryOf(id)`），以及每一类需要什么资源（`domainSpecs()`）。

```cpp
class IoTransportSet
{
public:
    DELETE_CLASS_DEFAULT_OPERATION_V(IoTransportSet);

    virtual IoTransport *transport(Id id) = 0;
    virtual Iid categoryOf(Id id) const = 0;
    virtual const std::vector<const DomainSpec *> &domainSpecs() const = 0;
};
```

插件声明的是**需求**（`DomainSpec`），不是成品实例。核心据需求创建资源约束实例：插件没写的参数用 `IoConfig` 里的类别资源默认参数补齐。这样参数集中可配，插件也不必重复实现配额逻辑。

```cpp
for (auto *set : m_transportSets)
{
    for (auto *spec : set->domainSpecs())
    {
        auto found = m_domains.find(spec->m_categoryId);
        if (m_domains.end() == found)
        {
            m_domains[spec->m_categoryId] = createDomain(spec, m_config);   // 首次创建
        }
        // 已存在则复用，同类别通道共享这套配额
    }
}
```

类别标识用 `Iid` 表示，核心不解释它的含义，只维护"类别标识 → 资源约束实例"的映射。多个插件声明同一类别标识时，核心复用先创建的实例，于是同类别通道自然共享一套配额。

注册时还要校验：同一类别标识的计量方式必须一致，字节类与帧类不能共用一个实例，否则返回 `InvalidArgument`。

### 共享但不混淆：两条规则

同类别通道共享一套配额，靠两条规则保证不互相饿死：

**规则一：待发队列按优先级分层**。类别队列内部按优先级分层，层内按截止期排序。紧急小命令优先于同类别的大批量报文出队。

**规则二：单通道在途上限**。防止一个通道占满整类配额：

```cpp
ctx = domain->pending.pop(now);
if (该 ctx 所属通道的在途数 >= 单通道在途上限)
{
    domain->pending.push(ctx);     // 退回类别队列，下一拍再取
    continue;
}
```

派发时按类别轮流取队列，任一类别都无法独占核心线程：

```cpp
for (auto &[categoryId, queue] : m_pending)
{
    TrafficDomain *domain = m_domains[categoryId];
    RequestContext ctx;
    if (!queue.pop(ctx, now))
    {
        continue;
    }
    domain->onDequeued();

    const std::size_t cost = domain->costOf(payload);
    if (!domain->tryAcquire(cost, now))
    {
        queue.push(ctx);              // 所属类别配额不足，退回本类别队列
        domain->onEnqueued();
        continue;
    }

    transportOf(ctx.id)->send(payload);
    domain->onSent(cost, now);
}
```

`costOf` 是虚方法：字节流域返回数据字节数，帧域恒返回 1。`tryAcquire` 由子类实现，字节流域判窗口、令牌桶与 pacing，帧域判窗口与帧间隔。

### 队列满了之后的滞回

类别待发队列有上限，达到上限就拒绝新请求。但如果只按上限拒绝，队列长度在上限附近来回摆动时，会出现"接受、拒绝、接受、拒绝"的反复抖动。

解决办法是滞回：队列达到上限时进入**过载态**，此后的请求一律拒绝，直到队列回落到**恢复水位**以下才重新接受。恢复水位取上限的一半。

```cpp
if (domain->pendingCount >= domain->maxPending)
{
    domain->m_overloaded = true;             // 进入过载态
    return 拒绝（Backpressure）;
}
if (domain->m_overloaded)
{
    if (domain->pendingCount > domain->m_resumePending)
    {
        return 拒绝（Backpressure）;         // 还没回落到恢复水位
    }
    domain->m_overloaded = false;            // 退出过载态
}
```

注意这个判定在**入队**时做，而队列长度在**出队**时自然下降，两者配合形成完整的疏通过程。

### 新增一种传输方式要做什么

以 USB 为例，插件声明一个帧类别的资源需求：

```cpp
auto *usbSpec = new FrameDomainSpec();
usbSpec->m_categoryId = USB_CATEGORY_ID;
usbSpec->m_windowSize = 8;             // 不写则采用配置的默认值
usbSpec->m_maxPending = 64;
usbSpec->m_frameInterval = Duration{2};
usbSpec->m_preserveOrder = true;
usbSpec->m_maxBufferedFrames = 64;

addDomainSpec(usbSpec);
```

核心一行不改。这就是"核心不认识通信技术"的具体落地：技术差异全部封闭在插件的类别声明与传输实现里。

### 多网卡、多串口这类问题模块不操心

一个常见疑问：客户端有两块网卡，两条串口线，插件怎么知道通道走哪块网卡？

答案是**模块不需要知道**。出口由操作系统的路由表按目的地址决定，应用无法可靠预知——多路径哈希会把同一个连接的包分散到不同出口，链路聚合与故障转移也会让出口在运行时改变。

因此模块不识别网卡、不推断出口，也不要求调用方声明分组。物理网卡与物理总线的带宽分配由操作系统按设备整形承担；模块负责的是类别之间的逻辑隔离与类别内部的公平分配——某一类别的高流量不会耗尽另一类别的配额。

### 一个通信库插件如何支持多种传输

一个插件封装的是**一个通信库**，不是一种协议。例如基于 libhv 的插件，其 `IoTransportSet` 能创建 `TcpIoTransport`、`UdpIoTransport`、`WebSocketTransport`，都声明为网络类；基于 Asio 的插件能创建 TCP、UDP、ICMP、串口的传输对象，其中串口声明为串口类，其余声明为网络类。

业务层使用某种传输时，分配一个 `Io::Id`、传入对应的 `Endpoint` 子类，由所属插件的 `IoTransportSet` 创建传输对象。`request`、`sendOnly` 的调用方式与传输类型无关。

### 本章小结

- 传输类别按"资源上是否互相影响"划分；同类别共享一套配额，不同类别配额独立。
- 计量方式的差异用继承表达：基类 `TrafficDomain` 只放共有成员，`ByteStreamDomain` 按字节，`FrameDomain` 按帧。
- 类别由插件声明需求（`DomainSpec`），核心按 `IoConfig` 默认参数创建实例；新增传输方式不改核心代码。
- 同类别内靠优先级分层与单通道在途上限保证公平；队列满后进入过载态，需回落到恢复水位才重新接收。
- 网络类可用暂停读取把压力回传给对端；按帧收发的类别没有这条链路，不采用暂停读取策略。
- 跨类别的相互影响由核心线程的公平调度承担；物理网卡与总线的带宽分配由操作系统承担。

---

# 附录 A 常见问题

### Q1：为什么核心是单线程？多线程不是更快吗？

多线程要共享状态，就得加锁。锁会引入死锁、数据竞争、难以复现的偶发 bug。IO 场景里，瓶颈通常在网络 I/O 不在 CPU，单线程足够。

关键在于：**单线程 + 任务队列**把所有跨线程交互收敛成"排队"，比锁好推理得多。

### Q2：`send()` 失败了为什么不重传？

重传针对的是"发出去了但没回应"。发送失败是本地错误（连接断了、缓冲满了），重发同样会失败，还会白白消耗配额和序号。两种情况分开处理更清晰。

### Q3：为什么映射表要按请求编号批量删？

重传会让一个请求有多个序号。如果只删当前那个，迟到的旧序号还能查到，触发第二次回调。批量删保证干净。

### Q4：业务回调里能再调 `request()` 吗？

可以。所有公开接口内部都是"投递任务"，回调里的再次调用只是再投一个任务，不会重入核心状态。

### Q5：为什么接收缓冲要有上限？

对端可能只发半包就再也不发了。没有上限，内存会一直涨直到进程被杀掉。

### Q6：插件的 `onmessage` 为什么不能直接改核心状态？

那个回调在通信库的线程上跑。直接改核心状态就是多线程并发修改。正确做法是拷贝数据 + 投递任务，让核心线程处理。

### Q7：心跳默认关闭，会不会有问题？

默认关闭是安全的：调用方要显式开启才开始心跳。没有目标就没有心跳，不会有意外流量。

### Q8：`priority` 超出范围会怎样？

钳制到最近的合法层。优先级是提示性参数，不该让请求失败。

### Q9：为什么 `IoLoop` 不提供 `isOpen()`？

`open()` / `send()` / `close()` 都返回 `Result`，连接状态已经能问出来。在线离线由心跳的 `online(id, bool)` 统一通知。再加一个查询接口就多一处可能不一致的地方。

### Q10：时间轮的时间跳跃超过一圈怎么办？

逐格推进，途经的格子全部处理。被跳过的圈数记在条目的 `rounds` 上，每经过一格减一次。

### Q11：怎么确认一个请求只回调一次？

三条保障：

1. 请求终结时 `generation` 加一，使时间轮里的旧条目失效；
2. 映射表按 `requestId` 批量清理，迟到应答查不到对应关系；
3. `finish()` 是唯一的终结入口，业务回调只在 `finish()` 里发出。

### Q12：一个设备能否持有多个通道？

可以。一个设备分配多个 `Io::Id`，每个对应一个独立的 `IoTransport`，例如长连接承载控制指令、短连接承载大数据。`Io::Id → 设备对象` 的归属由业务层维护，推送回调携带 `Io::Id` 供业务层定位设备。详见第 26 章。

### Q13：多种传输方式同时工作，怎么避免互相挤占？

按传输类别隔离。同一类别的全部通道共享一套在途窗口、待发队列与速率配额，不同类别的配额相互独立；计量方式的差异由字节类与帧类两种域承担。详见第 27 章。

---

# 附录 B 文件清单

| 文件 | 位置 | 说明 |
| --- | --- | --- |
| `io/io_def.h` | Io/include/Io | 类型别名、函数类型、常量 |
| `io/io_types.h` | Io/include/Io | 枚举、纯数据结构体 |
| `io/endpoint.h` | Io/include/Io | 端点类族 |
| `io/iotransport.h` | Io/include/Io | 传输接口 |
| `io/iotransportset.h` | Io/include/Io | 传输集合接口 |
| `io/iofilter.h` | Io/include/Io | 字节变换钩子 |
| `io/ioobserver.h` | Io/include/Io | 事件观察钩子 |
| `io/iotask.h` | Io/include/Io | 周期任务钩子 |
| `io/ioflowcontrol.h` | Io/include/Io | 接收背压钩子 |
| `io/sequencecodec.h` | Io/include/Io | 序号编解码钩子 |
| `io/dataframer.h` | Io/include/Io | 字节流分帧钩子 |
| `io/iocapability.h` | Io/include/Io | 能力基类 |
| `io/ioloop.h` | Io/include/Io | 主接口（冻结） |
| `io/iioplugin.h` | Io/include/Io | 插件契约（冻结） |
| `io/iopluginset.h` | Io/include/Io | 插件加载器 |
| `io/ioloop.cpp` | Io/src/Io | 主循环实现 |
| `io/requestengine.h/.cpp` | Io/src/Io | 请求引擎 |
| `io/pendingqueue.h/.cpp` | Io/src/Io | 待发队列与调度 |
| `io/timingwheel.h/.cpp` | Io/src/Io | 时间轮 |
| `io/tokenbucket.h/.cpp` | Io/src/Io | 令牌桶 |
| `io/receivequeue.h/.cpp` | Io/src/Io | 接收队列 |
| `iobase/basetransport.h/.cpp` | IoBase | 插件公共基类 |
| `iobase/basetransportset.h/.cpp` | IoBase | 传输集合基类 |
| `iocapacities/heartbeat.h/.cpp` | IoCapacities | 心跳能力 |
| `iocapacities/heartbeatobserver.h/.cpp` | IoCapacities | 心跳存活观察者 |
| `iocapacities/ratestatistic.h/.cpp` | IoCapacities | 速率统计能力 |
| `iofilters/compressfilter.h/.cpp` | IoFilters | 压缩过滤器 |
| `iofilters/tlsfilter.h/.cpp` | IoFilters | TLS 过滤器 |
| `libhvioplugin.h/.cpp` | LibhvPlugin | 插件入口 |
| `libhvtransport.h/.cpp` | LibhvPlugin | WebSocket 传输 |
| `libhvtransportset.h/.cpp` | LibhvPlugin | 传输集合 |
| `connector.cpp` | LibhvPlugin | Pluma 连接器 |

---

## 写完这个模块之后

到这里，你已经能从一个空目录写出完整的 IO 模块了。

回顾走过的路：

```
第 1-6 章    理解设计：三类麻烦、三层结构、三个编号、两个时钟、两类扩展、线程模型
第 7-11 章   搭骨架：工程结构、公共类型、钩子接口、传输接口、主接口
第 12-16 章  让数据流动：公共基类、核心线程、注册、加载插件、WebSocket 收发
第 17-21 章  完整功能：请求引擎、解包、心跳、限流统计、过滤器
第 22-25 章  吃透难点：时间轮、令牌桶、调度、接收背压
第 26 章     一个设备多个通道：归属映射、推送带 Id、通道开闭
第 27 章     传输类别：分组依据、继承结构、类别内公平与滞回
```

写代码时拿不准某个设计，回到对应的章节，那里有比喻、有图、有完整的算法描述。

祝你写得顺利。
