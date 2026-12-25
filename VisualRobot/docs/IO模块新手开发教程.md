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
- [第 19 章 在线状态能力](#第-19-章-在线状态能力)
- [第 20 章 限流与统计](#第-20-章-限流与统计)
- [第 21 章 过滤器](#第-21-章-过滤器)

**第五篇 吃透难点**

- [第 22 章 时间轮](#第-22-章-时间轮)
- [第 23 章 类别参数表](#第-23-章-类别参数表)
- [第 24 章 待发队列与名额](#第-24-章-待发队列与名额)
- [第 25 章 接收缓冲](#第-25-章-接收缓冲)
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

**说不清三：一万台设备同时探活会怎样？**

每台设备一个定时器，到点就发。一万台设备加上业务流量，网卡被打满，正常的控制命令发不出去。

### 这个模块要解决什么

| 麻烦 | 模块的做法 |
| --- | --- |
| 换通信方式要改业务 | 通信技术做成插件，业务只面对一套固定接口 |
| 失败处理各写各的 | 超时、重传、限流、调度统一放在核心里 |
| 上万台设备互相拖累 | 按类别划分在途窗口与待发队列，配合每通道接收缓冲 |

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

换一个协议（例如用 JSON），只需换一个 `SequenceCodec` 实现，核心和插件一个字都不用改。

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
| `IoTask` | 每拍（每毫秒） | 探活、定时任务 |
| `SequenceCodec` | 发包前、收包后 | 写入/读出线上序号 |
| `DataFramer` | 收到数据后 | 把字节流切成完整报文 |
| `IoFlowControl` | 接收队列满/空时 | 暂停/恢复读取 |

### 能力：调用方来取服务

想象服务台。调用方需要时主动去取：

| 能力 | 调用方怎么用 | 它提供什么 |
| --- | --- | --- |
| `Heartbeat` | `queryInterface<Heartbeat>()` 取回 | 加减探活目标、注册在线回调 |
| `RateStatistic` | `queryInterface<RateStatistic>()` 取回 | 查询每秒收发字节数 |

### 一个对象可以身兼两职

在线状态能力既是能力（调用方取回后管理目标），又是周期任务（核心每拍调用它的 `tick`）。所以它注册两次：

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
| 无锁 | 待发队列、接收缓冲、时间轮、状态表、类别参数表都不需要锁 |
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
project(HostApp CXX)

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

#include <algorithm>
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

    // 传输类别标识：首字节为类别标签，其余补 0
    static constexpr std::uint8_t NETWORK_CATEGORY_TAG{1};
    static constexpr std::uint8_t CAN_CATEGORY_TAG{2};
    static constexpr std::uint8_t SERIAL_CATEGORY_TAG{3};
    static constexpr std::uint8_t USB_CATEGORY_TAG{4};

    inline Iid makeCategoryId(std::uint8_t tag)
    {
        Iid id{};
        id[0] = tag;
        return id;
    }

    // 发送侧：在途窗口与待发队列
    static constexpr auto DEFAULT_WINDOW_SIZE{10};
    static constexpr auto DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT{DEFAULT_WINDOW_SIZE / 2};
    static constexpr auto DEFAULT_PRIORITY{10};
    static constexpr auto DEFAULT_NETWORK_MAX_PENDING{1024};
    static constexpr auto DEFAULT_CAN_MAX_PENDING{1024};
    static constexpr auto DEFAULT_SERIAL_MAX_PENDING{512};
    static constexpr auto DEFAULT_USB_MAX_PENDING{512};

    // 预算类别：总预算超过该值的请求归入长预算类
    static constexpr auto DEFAULT_LONG_REQUEST_BUDGET{Duration{2000}};
    // 保底比例：短预算类的保底名额与待发队列容量占比
    static constexpr auto DEFAULT_SHORT_REQUEST_RATIO{0.4};
    // 直发频率上限（次/秒/通道），0 表示不限制
    static constexpr auto DEFAULT_DIRECT_SEND_MAX_PER_SECOND{2};

    // 单包上限（按传输方式分别限定，入口校验）
    static constexpr auto DEFAULT_TCP_MAX_PACKET_BYTES{64 * 1024};
    static constexpr auto DEFAULT_UDP_MAX_PACKET_BYTES{1200};
    static constexpr auto DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES{8};
    static constexpr auto DEFAULT_CAN_FD_MAX_PACKET_BYTES{64};
    static constexpr auto DEFAULT_SERIAL_MAX_PACKET_BYTES{1024};
    static constexpr auto DEFAULT_USB_MAX_PACKET_BYTES{4 * 1024};

    // 接收侧：每通道独立接收缓冲（按字节计量）
    static constexpr auto DEFAULT_NETWORK_RX_BUFFER_BYTES{64 * 1024};
    static constexpr auto DEFAULT_CAN_RX_BUFFER_BYTES{8 * 1024};
    static constexpr auto DEFAULT_SERIAL_RX_BUFFER_BYTES{16 * 1024};
    static constexpr auto DEFAULT_USB_RX_BUFFER_BYTES{16 * 1024};

    // 超时、重传与时间轮
    static constexpr auto DEFAULT_TIMEOUT{Duration{50}};
    static constexpr auto DEFAULT_MAX_RETRIES{3};
    static constexpr auto DEFAULT_WHEEL_SLOTS{256};
    static constexpr auto DEFAULT_TICK_INTERVAL{Duration{1}};

} // namespace Io

#endif // IO_IO_DEF_H
```

**常量分成四组来看**：

| 分组 | 常量 | 值 | 用途 |
| --- | --- | --- | --- |
| 发送窗口 | `DEFAULT_WINDOW_SIZE` | 10 | 每个类别同时在途的数据包上限 |
| 发送窗口 | `DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT` | 5 | 单通道在途上限（窗口的一半） |
| 待发队列 | `DEFAULT_NETWORK_MAX_PENDING` / `DEFAULT_CAN_MAX_PENDING` | 1024 / 1024 | 网络类、CAN 类的待发队列容量 |
| 待发队列 | `DEFAULT_SERIAL_MAX_PENDING` / `DEFAULT_USB_MAX_PENDING` | 512 / 512 | 串口类、USB 类的待发队列容量 |
| 单包上限 | `DEFAULT_TCP_MAX_PACKET_BYTES` | 65536 B | TCP/WebSocket 单包上限 |
| 单包上限 | `DEFAULT_UDP_MAX_PACKET_BYTES` | 1200 B | UDP/ICMP 单包上限，避开 MTU 1500 分片 |
| 单包上限 | `DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES` / `DEFAULT_CAN_FD_MAX_PACKET_BYTES` | 8 B / 64 B | 经典 CAN、CAN FD 单帧上限 |
| 单包上限 | `DEFAULT_SERIAL_MAX_PACKET_BYTES` / `DEFAULT_USB_MAX_PACKET_BYTES` | 1024 B / 4096 B | 串口、USB 单包上限 |
| 接收缓冲 | `DEFAULT_NETWORK_RX_BUFFER_BYTES` | 65536 B | 每个网络通道的接收缓冲 |
| 接收缓冲 | `DEFAULT_CAN_RX_BUFFER_BYTES` | 8192 B | 每个 CAN 通道的接收缓冲 |
| 接收缓冲 | `DEFAULT_SERIAL_RX_BUFFER_BYTES` / `DEFAULT_USB_RX_BUFFER_BYTES` | 16384 B / 16384 B | 每个串口、USB 通道的接收缓冲 |
| 超时重试 | `DEFAULT_TIMEOUT` / `DEFAULT_MAX_RETRIES` | 50 ms / 3 | 单次尝试超时、最多重传次数 |
| 时间轮 | `DEFAULT_WHEEL_SLOTS` / `DEFAULT_TICK_INTERVAL` | 256 / 1 ms | 转盘格数、每拍时长 |
| 预算类别 | `DEFAULT_LONG_REQUEST_BUDGET` | 2000 ms | 总预算超过该值归入长预算类 |
| 预算类别 | `DEFAULT_SHORT_REQUEST_RATIO` | 0.4 | 短预算类保底名额与队列容量占比 |
| 直发 | `DEFAULT_DIRECT_SEND_MAX_PER_SECOND` | 2 | 每通道每秒直发上限，0 表示不限制 |
| 业务优先级 | `DEFAULT_PRIORITY` | 10 | 请求的默认优先级，数字越小越优先 |

> **提示**：这些上限全部是变量，集中在 `io_def.h` 定义、在 `IoConfig` 中暴露，按实际链路调整即可，无需改动核心实现。单包上限之外的更大业务数据，由调用方分片后分多次提交。探活相关常量不在核心里，放在上层能力的文件中，见第 19 章。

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

    enum class BudgetClass : uint8_t
    {
        Short,   // 短预算类：总预算不超过配置阈值
        Long     // 长预算类：总预算超过配置阈值
    };

    struct RequestOptions
    {
        Duration timeout{DEFAULT_TIMEOUT};
        int maxRetries{DEFAULT_MAX_RETRIES};
        int priority{DEFAULT_PRIORITY};   // 业务优先级，数字越小越优先
    };

    struct IoConfig
    {
        // 发送侧：类别在途窗口与待发队列
        int windowSize{DEFAULT_WINDOW_SIZE};
        std::size_t singleChannelInflightLimit{DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT};
        std::size_t networkMaxPending{DEFAULT_NETWORK_MAX_PENDING};
        std::size_t canMaxPending{DEFAULT_CAN_MAX_PENDING};
        std::size_t serialMaxPending{DEFAULT_SERIAL_MAX_PENDING};
        std::size_t usbMaxPending{DEFAULT_USB_MAX_PENDING};

        // 单包上限：入口校验，超限拒绝
        std::size_t tcpMaxPacketBytes{DEFAULT_TCP_MAX_PACKET_BYTES};
        std::size_t udpMaxPacketBytes{DEFAULT_UDP_MAX_PACKET_BYTES};
        std::size_t canClassicMaxPacketBytes{DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES};
        std::size_t canFdMaxPacketBytes{DEFAULT_CAN_FD_MAX_PACKET_BYTES};
        std::size_t serialMaxPacketBytes{DEFAULT_SERIAL_MAX_PACKET_BYTES};
        std::size_t usbMaxPacketBytes{DEFAULT_USB_MAX_PACKET_BYTES};

        // 接收侧：每通道独立接收缓冲（按字节计量）
        std::size_t networkRxBufferBytes{DEFAULT_NETWORK_RX_BUFFER_BYTES};
        std::size_t canRxBufferBytes{DEFAULT_CAN_RX_BUFFER_BYTES};
        std::size_t serialRxBufferBytes{DEFAULT_SERIAL_RX_BUFFER_BYTES};
        std::size_t usbRxBufferBytes{DEFAULT_USB_RX_BUFFER_BYTES};

        // 预算类别与保底比例
        Duration longRequestBudget{DEFAULT_LONG_REQUEST_BUDGET};
        double shortRequestRatio{DEFAULT_SHORT_REQUEST_RATIO};

        // 直发频率上限（次/秒/通道），0 表示不限制
        int directSendMaxPerSecond{DEFAULT_DIRECT_SEND_MAX_PER_SECOND};

        // 超时、重传与时间轮
        Duration timeout{DEFAULT_TIMEOUT};
        int maxRetries{DEFAULT_MAX_RETRIES};
        int wheelSlots{DEFAULT_WHEEL_SLOTS};
        Duration tickInterval{DEFAULT_TICK_INTERVAL};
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

`RequestOptions` 是业务每次提交的三个参数：超时、重传次数与业务优先级（数字越小越优先）。所有容量、上限与节奏参数集中在 `IoConfig` 里，由 `io_def.h` 的 `DEFAULT_*` 常量给出默认值。发送侧按类别建两个优先队列与一份在途窗口，接收侧按通道建独立接收缓冲，具体参数见第 23、24、25 章。探活参数在上层能力里，不在核心里。

### 状态码的语义

| 状态码 | 什么时候出现 |
| --- | --- |
| `Ok` | 成功 |
| `InvalidArgument` | 参数非法，比如通道编号为 0 |
| `Timeout` | 总预算耗尽 |
| `Canceled` | 调用方主动取消 |
| `Disconnected` | 连接已断开 |
| `SendFailed` | 底层发送失败 |
| `Backpressure` | 类别待发队列已满，或直发超过每通道频率上限 |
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
 * @brief Declares the receive overload notification hook.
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

        virtual void onOverload(Id id) = 0;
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

**为什么没有 `isOpen()`**：连接是否就绪由 `open()`、`send()`、`close()` 返回的 `Result` 表达；在线离线由上层在线状态能力的 `online(id, bool)` 回调统一通知。再加一个查询接口，就多一处状态可能与回调不一致的地方。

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
        virtual std::size_t maxPacketBytes(Id id) const = 0;
    };
} // namespace Io

#endif // IO_IOTRANSPORTSET_H
```

三个方法的分工：

| 方法 | 作用 |
| --- | --- |
| `transport(id)` | 按通道编号取传输对象，第一次取时创建并缓存 |
| `categoryOf(id)` | 报告该通道属于哪个传输类别，核心据此决定它和其它通道共享哪套待发队列与在途窗口 |
| `maxPacketBytes(id)` | 报告该通道的单包上限，核心在入口校验，超限直接拒绝 |

`categoryOf(id)` 报告类别归属，`maxPacketBytes(id)` 报告具体传输方式的单包上限。类别参数表、单包上限与接收缓冲的设计见第 23、25、27 章。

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
#include "io/categorytable.h"
#include "io/receivebuffer.h"
#include "io/timingwheel.h"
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
        virtual Io::Result sendDirect(Id id, const cxx::byte_array &data) = 0;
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
| `flowControl` | 非 const 指针 | 接收缓冲满时通知插件 `onOverload(id)` |
| `capability` | 非 const 指针 | 能力对象需经非 const 的 `queryInterface` 取回 |

### 一个必须记住的约定

`request()` 返回 `RequestId`，但它有三种可能的结局：

| 结局 | 返回值 | 回调 |
| --- | --- | --- |
| 入队成功 | `std::optional`，包含有效 `RequestId` | 之后必有且仅有一次回调 |
| 待发队列已满 | 空 `std::optional` | 立即回调 `Backpressure` |
| 参数非法或单包超限 | 空 `std::optional` | 立即回调 `InvalidArgument` |

返回值用 `std::optional`，不占用任何具体编号作为无效标记——这样请求编号的位数与取值范围完全由业务决定。

回调总共五种结果：成功、超时、发送失败、取消、入队被拒。**同一请求只会有其中一种。** 只发不收没有完成回调，队列满或单包超限时直接静默丢弃。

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
#include "io/ioflowcontrol.h"
#include "io/iotransport.h"
#include "io/receivebuffer.h"

namespace IoBase
{
    class BaseTransport : public Io::IoTransport
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(BaseTransport);

        void onData(const Io::DataHandler &handler) override;

        void notifyData(const cxx::byte_array &data);
        void setFramer(const Io::DataFramer *framer);
        void setContext(Io::Id id, std::size_t rxBufferBytes,
                        Io::IoFlowControl *flowControl);

    protected:
        bool m_opened{false};
        Io::Id m_id{0};
        Io::DataHandler m_handler{};
        Io::ReceiveBuffer m_rxBuffer{0};
        const Io::DataFramer *m_framer{nullptr};
        Io::IoFlowControl *m_flowControl{nullptr};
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

void IoBase::BaseTransport::setContext(Io::Id id, std::size_t rxBufferBytes,
                                       Io::IoFlowControl *flowControl)
{
    m_id = id;
    m_rxBuffer = Io::ReceiveBuffer{rxBufferBytes};
    m_flowControl = flowControl;
}

void IoBase::BaseTransport::notifyData(const cxx::byte_array &data)
{
    if (!m_rxBuffer.append(data))
    {
        LOG_ERROR("receive buffer full. id:%llu", m_id);
        if (m_flowControl)
        {
            m_flowControl->onOverload(m_id);
        }
        return;                       // 丢弃新到达的数据
    }

    if (nullptr == m_framer)
    {
        const cxx::byte_array frame = m_rxBuffer.data();
        m_rxBuffer.consume(m_rxBuffer.size());
        if (m_handler)
        {
            m_handler(frame);
        }
        return;
    }

    std::vector<cxx::byte_array> frames;
    std::size_t consumed{0};
    m_framer->split(m_rxBuffer.data(), frames, consumed);
    m_rxBuffer.consume(consumed);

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

缓冲区把字节攒起来，等凑够一整条报文再交给上层。每个 `IoTransport` 都持有自己独立的 `ReceiveBuffer`，容量按所属类别从 `IoConfig` 取（网络 64 KB、CAN 8 KB、串口 16 KB、USB 16 KB）。

> **警告**：缓冲必须有上限。对端可能只发半包就再也不发了，没有上限内存会一直涨直到进程被杀掉。缓冲满时丢弃新到达的数据，并通过 `IoFlowControl::onOverload(id)` 上报过载，详见第 25 章。

### basetransportset.h

```cpp
/**
 * @file basetransportset.h
 * @brief Declares the transport set base class for IO plugins.
 */

#ifndef IOBASE_BASETRANSPORTSET_H
#define IOBASE_BASETRANSPORTSET_H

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
        std::size_t maxPacketBytes(Io::Id id) const override;

    protected:
        virtual Io::IoTransport *createTransport(Io::Id id) = 0;

        void addCategory(Io::Id id, const Io::Iid &categoryId);
        void addPacketLimit(Io::Id id, std::size_t limit);

    private:
        std::map<Io::Id, std::unique_ptr<Io::IoTransport>> m_transports;
        std::map<Io::Id, Io::Iid> m_categories;
        std::map<Io::Id, std::size_t> m_packetLimits;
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

Io::Iid IoBase::BaseTransportSet::categoryOf(Io::Id id) const
{
    auto iter = m_categories.find(id);
    return (m_categories.end() == iter) ? Io::Iid{} : iter->second;
}

std::size_t IoBase::BaseTransportSet::maxPacketBytes(Io::Id id) const
{
    auto iter = m_packetLimits.find(id);
    return (m_packetLimits.end() == iter) ? 0 : iter->second;
}

void IoBase::BaseTransportSet::addCategory(Io::Id id, const Io::Iid &categoryId)
{
    m_categories[id] = categoryId;
}

void IoBase::BaseTransportSet::addPacketLimit(Io::Id id, std::size_t limit)
{
    m_packetLimits[id] = limit;
}
```

**懒创建**：第一次用到某个通道编号时才创建传输对象，用了就缓存。类别与单包上限在 `createTransport(id)` 里随通道一起登记。

### 派生类要做什么

| 方法 | 职责 | 失败情形 |
| --- | --- | --- |
| `open` | 建立连接，置 `m_opened = true` | 连接失败、参数非法 |
| `send` | 把字节交给通信库 | 连接未开、底层发送失败 |
| `close` | 关闭连接，清 `m_opened` | — |
| `categoryOf` | 返回通道所属类别标识 | — |
| `maxPacketBytes` | 返回通道的单包上限 | — |

### 本章小结

- `BaseTransport` 持有独立 `ReceiveBuffer`，负责接收缓冲与解包，派生类只管打开/发送/关闭。
- `BaseTransportSet` 按通道编号懒创建并缓存，同时记录类别与单包上限。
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

`wait` 会一直睡到有人投递任务。定时任务（超时扫描、探活）就永远没机会执行了。`wait_for` 带 1ms 超时，每毫秒醒一次，醒来即使没任务也继续跑循环——这就是"每拍"的由来。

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

前三个是多实例（可以有多个过滤器、多个观察者、多个任务），后三个是单实例（一个协议只有一个编解码器、一个分帧器、一个过载通知控制器）。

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

所以调用方要保证：核心停止运行前，这些对象一直活着。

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

> **注意**：Pluma 各版本的 API 略有差异，下面的 `plumaless::Host` 写法按实际使用的 Pluma 版本调整。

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

插件还要声明每个通道属于哪个传输类别，以及该通道的单包上限。libhv 插件的 TCP、UDP、WebSocket 都走网卡，归入网络类；但它们的单包上限按各自传输方式分别声明：

```cpp
Io::IoTransport *LibhvPlugin::LibhvTransportSet::createTransport(Io::Id id)
{
    addCategory(id, App::NETWORK_CATEGORY_ID);       // 网络类
    // 按实际传输方式声明单包上限（入口校验）
    addPacketLimit(id, Io::DEFAULT_TCP_MAX_PACKET_BYTES);
    return new(std::nothrow) LibhvTransport();
}
```

上面的 `createTransport` 以 WebSocket 通道为例，TCP/WebSocket 共用 65536 B 上限；若该编号对应 UDP 通道，则声明 `Io::DEFAULT_UDP_MAX_PACKET_BYTES`（1200 B），ICMP 同理。

`NETWORK_CATEGORY_ID` 由 `Io::makeCategoryId(Io::NETWORK_CATEGORY_TAG)` 构造，多个插件用同一个标识就自动归入同一类别、共享一套待发队列与在途窗口。队列容量、窗口大小、单包上限与接收缓冲容量全部由 `IoConfig` 中的 `DEFAULT_*` 变量给出，插件只需声明通道的类别与单包上限，不必实现任何限流逻辑。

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

namespace Io
{
    class CategoryTable;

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

        RequestOptions options{};
        CompletionHandler handler{};

        BudgetClass budgetClass{BudgetClass::Short};
        bool awaitsReply{true};   // 是否等待应答；只发不收为 false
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

**两个时间戳各有分工**：

| 字段 | 记录什么 | 用在哪 |
| --- | --- | --- |
| `requestDeadline` | 总预算到期时刻 | 判定请求是否彻底结束 |
| `attemptDeadline` | 本次尝试到期时刻 | 判定要不要重传 |

排队时间算在总预算里，但不需要记录入队时刻或估算排队延迟——队列满时新包直接丢弃，不会长时间堆积。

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
    IoTransport *transportOf(Id id) const;
    IoTransportSet *transportSetOf(Id id) const;
    Iid categoryOf(Id id) const;

    std::map<WireSeq, RequestId> m_orders;
    std::vector<RequestContext> m_inflight;
    std::unordered_map<RequestId, RequestContext> m_contexts;
    std::map<RequestId, cxx::byte_array> m_payloads;
    std::atomic<RequestId> m_nextRequestId{1};
    std::atomic<WireSeq> m_nextWireSeq{1};

    IoConfig m_config;
    std::vector<IoTransportSet *> m_transportSets;
    CategoryTable m_categories;
    TimingWheel m_wheel;
    std::map<Id, DirectCounter> m_directCounters;

    const SequenceCodec *m_codec{nullptr};
    const DataFramer *m_framer{nullptr};
    std::vector<IoFilter *> m_filters;
    std::vector<IoObserver *> m_observers;
    PushHandler m_pushHandler;
};
```

`m_payloads` 存原始数据。重传时要用原始数据重新编码（因为序号变了），不能拿上次编好序号的版本改。

`m_categories` 是类别参数表：按 `Iid` 维护每个类别的待发队列与在途窗口，具体实现见第 20、23 章。

`transportOf(id)`、`transportSetOf(id)` 与 `categoryOf(id)` 是三个查询助手：在全部插件的 `m_transportSets` 中按 `Io::Id` 找到所属集合，再取传输对象、单包上限或类别标识：

```cpp
Io::IoTransportSet *Io::RequestEngine::transportSetOf(Id id) const
{
    for (auto *set : m_transportSets)
    {
        if (nullptr != set->transport(id))
        {
            return set;
        }
    }
    return nullptr;
}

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
    auto *set = transportSetOf(id);
    return (nullptr == set) ? Io::Iid{} : set->categoryOf(id);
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

    // 单包上限在入口校验，超限直接拒绝
    auto *set = transportSetOf(id);
    if (nullptr == set || data.size() > set->maxPacketBytes(id))
    {
        if (handler)
        {
            handler(0, Io::Result{Io::Status::InvalidArgument}, {});
        }
        return std::nullopt;
    }

    RequestContext ctx;
    ctx.requestId = m_nextRequestId++;
    ctx.id = id;
    ctx.options = options;
    ctx.handler = handler;
    ctx.requestDeadline = now + options.timeout * (options.maxRetries + 1);
    ctx.state = RequestState::Pending;

    // 按总预算定预算类别：控制命令走短预算类，长途传输走长预算类
    const auto budget = options.timeout * (options.maxRetries + 1);
    ctx.budgetClass = (budget <= m_config.longRequestBudget) ? BudgetClass::Short
                                                             : BudgetClass::Long;

    auto &quota = m_categories.quota(categoryOf(id));
    if (!quota.pending.push(ctx))             // 该类别的队列满：丢弃新包
    {
        ctx.handler(ctx.requestId, Io::Result{Io::Status::Backpressure}, {});
        return std::nullopt;
    }

    m_contexts.emplace(ctx.requestId, ctx);
    m_payloads.emplace(ctx.requestId, data);
    return ctx.requestId;
}
```

入口只做三件事：校验单包上限、按总预算定预算类别、进入该类别对应的优先队列。队列满立即回调 `Backpressure` 并返回空 `optional`，调用方当场就知道结果，不必等超时。

### 派发

```cpp
void Io::RequestEngine::dispatch(TimePoint now)
{
    for (auto &[categoryId, quota] : m_categories.quotas())
    {
        // 派发顺序：先长预算队列，后短预算队列
        for (const auto budgetClass : {BudgetClass::Long, BudgetClass::Short})
        {
            const auto available = (budgetClass == BudgetClass::Long)
                                       ? m_categories.availableLong(categoryId)
                                       : m_categories.availableShort(categoryId);

            for (std::size_t i = 0; i < available; ++i)
            {
                RequestContext ctx;
                if (!quota.pending.peek(budgetClass, ctx))   // 只看不取
                {
                    break;
                }

                if (ctx.state == RequestState::Canceled)       // 已取消：出队丢弃
                {
                    quota.pending.pop(budgetClass, ctx);
                    continue;
                }

                // 第一次超时检查（只发不收不判超时）
                if (ctx.awaitsReply && now >= ctx.requestDeadline)
                {
                    quota.pending.pop(budgetClass, ctx);
                    finish(ctx, Io::Status::Timeout, {});
                    continue;
                }

                // 单通道在途上限
                if (!m_categories.canSend(categoryId, ctx.id))
                {
                    break;                                    // 本拍不再为该通道取数
                }

                quota.pending.pop(budgetClass, ctx);
                sendOne(ctx, categoryId, now);

                // 同时在途总量上限
                if (m_categories.inflightTotal(categoryId) >=
                    m_categories.quota(categoryId).maxInflightTotal)
                {
                    break;
                }
            }
        }
    }
}

void Io::RequestEngine::sendOne(const RequestContext &ctx, const Iid &categoryId, TimePoint now)
{
    RequestContext item = ctx;
    item.wireSeq = m_nextWireSeq++;               // 每次发送都有唯一序号
    if (item.awaitsReply)
    {
        m_orders[item.wireSeq] = item.requestId;  // 只有等待应答的才登记映射
    }

    cxx::byte_array payload = m_payloads[item.requestId];
    if (m_codec && !m_codec->encode(payload, item.wireSeq))
    {
        if (item.awaitsReply)
        {
            m_orders.erase(item.wireSeq);
            finish(item, Io::Status::SendFailed, {});
        }
        return;
    }

    for (auto *filter : m_filters)
    {
        payload = filter->onSend(payload);
    }

    // 第二次超时检查（只发不收不判超时）
    if (item.awaitsReply && now >= item.requestDeadline)
    {
        m_orders.erase(item.wireSeq);
        finish(item, Io::Status::Timeout, {});
        return;
    }

    Io::Result result = transportOf(item.id)->send(payload);
    if (!result)
    {
        if (item.awaitsReply)
        {
            m_orders.erase(item.wireSeq);
            finish(item, Io::Status::SendFailed, {});
        }
        return;
    }

    if (!item.awaitsReply)
    {
        // 只发不收：不记 orders、不占在途名额、不进时间轮
        m_payloads.erase(item.requestId);
        return;
    }

    m_categories.onSent(categoryId, item.id, item.budgetClass);
    item.attemptDeadline = std::min(now + item.options.timeout, item.requestDeadline);
    item.state = RequestState::Inflight;
    item.generation += 1;

    m_inflight.push_back(item);
    m_wheel.add(makeEntry(item, TimerKind::Attempt, item.attemptDeadline), now);
}
```

三个要点：

- **有名额才取**：名额由 `availableShort` / `availableLong` 算出，对方没有排队需求时可占满整个窗口，对方有需求时退回保底池。
- **只看不取**：堆顶不满足条件时先留着，不放回队尾——堆本来就是有序的，放回去会破坏排序。
- **作废请求直接丢**：请求被取消时把状态置为 `Canceled`，出队时跳过并丢弃。堆不支持 O(1) 的任意删除，用标记避免退化成线性扫描。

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
    finish(ctx, Io::Status::Ok, data);
}
```

### 结束请求

```cpp
void Io::RequestEngine::finish(RequestContext &ctx, Io::Status status,
                               const cxx::byte_array &data)
{
    // 还没发出或已结束的请求不占在途名额，不需要归还
    const auto wasInflight = (ctx.state == RequestState::Inflight);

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

    // 归还所属类别占用的在途名额
    if (wasInflight)
    {
        m_categories.onCompleted(categoryOf(ctx.id), ctx.id, ctx.budgetClass);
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
    auto *set = transportSetOf(id);
    if (nullptr == set || data.size() > set->maxPacketBytes(id))
    {
        return;                              // 单包超限，静默丢弃
    }

    const Iid categoryId = categoryOf(id);
    auto &quota = m_categories.quota(categoryId);

    RequestContext ctx;
    ctx.requestId = m_nextRequestId++;       // 唯一编号，用于取回原始数据
    ctx.id = id;
    ctx.awaitsReply = false;                // 不等应答，不判超时，不占名额
    ctx.state = RequestState::Pending;

    if (!quota.pending.push(ctx))            // 该类别的队列满：静默丢弃
    {
        return;
    }

    m_payloads.emplace(ctx.requestId, data);
    // 不记 orders，不占在途名额，不进时间轮
}
```

只发不收与请求-应答共用所属类别的待发队列，因此同样受队列容量保护，也同样按预算类别分队列；它不占用在途名额、不等待应答、没有完成回调，单包超限或队列满时静默丢弃。

**为什么它也要排队**：如果只发不收直接发送，它就会绕过队列的容量限制，业务一拥塞时内存和链路都会被这类数据占满。排队意味着它和业务数据共享同一个"有界的门"，谁都不可能无限堆积。

需要"立即发出去、不排队"的场景，用直发通道 `sendDirect`，见第 20 章。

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
- 入口校验单包上限；待发队列满时丢弃新包，回调 `Backpressure`；只发不收静默丢弃。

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

## 第 19 章 在线状态能力

在线状态能力属于上层业务。核心不内置任何探活代码，只提供四块积木：

| 积木 | 作用 |
| --- | --- |
| `IoObserver` | 收发事件，提供"有数据在流动"的证据 |
| `IoTask` | 每拍回调，用于周期调度 |
| `IoCapability` | 能力的注册与查询 |
| `sendDirect` | 直发通道，不排队、不占名额 |

为什么放在上层：探活方式会随业务变化，可能是请求-应答、订阅推送，也可能是周期扫描。核心不应该认识这些语义。

### 唯一需要推导的参数

探活只有两个业务输入：**发送周期**和**判离线次数**。其余时间参数都由一个函数一次性推导出来，避免周期改了、别处忘改。

```cpp
/**
 * @file heartbeat.h
 * @brief Declares the liveness capability provided by the upper layer.
 */

#ifndef IOCAPACITIES_HEARTBEAT_H
#define IOCAPACITIES_HEARTBEAT_H

#include <functional>
#include <memory>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/endpoint.h"
#include "io/iocapability.h"
#include "io/iotask.h"

namespace Io
{
    struct HeartbeatTiming
    {
        Duration timeout{};      // 应答超时：多久没等到应答算这次探活失败
        Duration tolerance{};    // 离线容忍窗口：多久没消息算掉线
        int directSendLimit{0};  // 每通道每秒直发上限
    };

    HeartbeatTiming deriveHeartbeatTiming(Duration interval, int missLimit);

    /**
     * @brief Defines how liveness is probed.
     */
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

        void enabled(bool value);
        void interval(const Duration &value);
        void missLimit(int value);
        void addTarget(Id id, const Endpoint &endpoint);
        void removeTarget(Id id);
        void setProbe(std::unique_ptr<HeartbeatProbe> probe);
        void online(const std::function<void(Id, bool)> &handler);

        void tick(const TimePoint &now) override;
        void markAlive(Id id, const TimePoint &now);

    private:
        struct Target
        {
            Id id{0};
            Endpoint endpoint{};
            int missed{0};
            bool online{true};
            TimePoint lastSendTime{};
        };

        void rebuildSlots();

        bool m_enabled{false};
        Duration m_interval{DEFAULT_HEARTBEAT_INTERVAL};
        int m_missLimit{DEFAULT_HEARTBEAT_MISS_LIMIT};
        HeartbeatTiming m_timing{deriveHeartbeatTiming(DEFAULT_HEARTBEAT_INTERVAL,
                                                      DEFAULT_HEARTBEAT_MISS_LIMIT)};
        std::size_t m_slots{static_cast<std::size_t>(DEFAULT_HEARTBEAT_INTERVAL.count()
                                                     / DEFAULT_TICK_INTERVAL.count())};
        std::vector<Target> m_targets;
        std::vector<std::vector<std::size_t>> m_slotGroups;   // 存目标下标，不存副本
        std::unique_ptr<HeartbeatProbe> m_probe;
        std::function<void(Id, bool)> m_onlineHandler;
    };
} // namespace Io

#endif // IOCAPACITIES_HEARTBEAT_H
```

### 推导函数

```cpp
Io::HeartbeatTiming Io::deriveHeartbeatTiming(const Duration interval, const int missLimit)
{
    HeartbeatTiming timing{};

    // 应答超时：周期的 0.6 倍，限幅在 [200ms, 3000ms]，且严格小于周期
    const auto upper{std::max<std::int64_t>(
        1, std::min<std::int64_t>(
            HEARTBEAT_TIMEOUT_MAX.count(),
            interval.count() - HEARTBEAT_TICK.count()))};
    const auto lower{std::min<std::int64_t>(
        HEARTBEAT_TIMEOUT_MIN.count(), upper)};
    const auto raw{static_cast<std::int64_t>(
        interval.count() * HEARTBEAT_TIMEOUT_RATIO)};
    timing.timeout = Duration{std::clamp<std::int64_t>(raw, lower, upper)};

    // 离线容忍窗口：周期 × 判离线次数
    timing.tolerance = interval * std::max(1, missLimit);

    // 直发上限：每秒基准次数的两倍
    const auto perSecond{1000 / std::max<std::int64_t>(interval.count(), 1)};
    timing.directSendLimit = static_cast<int>(
        std::max<std::int64_t>(1, perSecond * 2));

    return timing;
}
```

| 输出 | 怎么来的 | 干什么用 |
| --- | --- | --- |
| `timeout` | `0.6 × 周期`，限幅 `[200ms, 3000ms]`，小于「周期 − 1ms」 | 判定单次探活的应答算不算数 |
| `tolerance` | `周期 × 判离线次数` | 判定多久没有存活证据算掉线 |
| `directSendLimit` | `2 × 每秒基准次数`，基准 = `1000 / 周期` | 限制本通道每秒能直发几个包 |

三条约束的来由：

- **超时必须小于周期**：否则这次探活还没判失败，下一次已经发出，同一个目标会有两个探针在飞，漏答计数就乱了。
- **超时必须大于典型往返时延**：否则网络稍有抖动，健康设备就被误判掉线，所以留 200 ms 下限。
- **周期调大时超时封顶**：周期取 30 秒时，单次判定也不必等满 30 秒，3 秒封顶足够覆盖抖动。

**直发上限取两倍**：基准是每秒一次，一倍余量留给抖动（比如刚发完紧接着来一次重发），再多就属于异常流量。代入周期 1000 ms、判离线 3 次：`timeout = 600 ms`、`tolerance = 3000 ms`、`directSendLimit = 2`。

### 三种探活形态

策略只负责"制造证据"，判定与通知由能力统一做。

```cpp
/**
 * @file requestreplyprobe.h
 * @brief Probes liveness by sending a request and waiting for its reply.
 */

#ifndef IOCAPACITIES_REQUESTREPLYPROBE_H
#define IOCAPACITIES_REQUESTREPLYPROBE_H

#include "io/endpoint.h"
#include "io/ioloop.h"

namespace Io
{
    class RequestReplyProbe : public HeartbeatProbe
    {
    public:
        DELETE_CLASS_DEFAULT_OPERATION_V(RequestReplyProbe);

        explicit RequestReplyProbe(IoLoop *loop) : m_loop(loop) {}

        void start(Id id, const Endpoint &endpoint) override
        {
            // 请求-应答式不需要额外的准备动作
        }

        void stop(Id id) override {}

        void probe(Id id, const TimePoint &now) override
        {
            // 每拍对被点名的目标发一个探针
            m_loop->sendDirect(id, makeProbePayload(id));
        }

    private:
        IoLoop *m_loop{nullptr};
    };
} // namespace Io

#endif // IOCAPACITIES_REQUESTREPLYPROBE_H
```

`probe(id, now)` 每次只处理一个目标：能力已经算好了这一拍该轮到哪些目标，策略不需要知道目标总数，也不需要自己分槽。

| 形态 | 做法 | 证据来源 |
| --- | --- | --- |
| 请求-应答式 | 周期直发探针 | 收到该通道的应答数据 |
| 订阅推送式 | `start` 时订阅一次，之后不再发 | 服务端定时推送的数据 |
| 周期扫描式 | 周期发起查询或枚举 | 查询成功返回结果 |

三种形态都通过 `reportEvidence(id, now)` 把证据交给能力，能力据此清零漏答计数。同一台设备无论用哪种形态，在线结论都从 `online(id, bool)` 这一个出口出去。

### 周期与阈值怎么改

周期与判离线次数是仅有的两个业务参数，改动它们之后要把推导结果与槽分组一起更新：

```cpp
void Io::Heartbeat::enabled(bool value)
{
    m_enabled = value;
}

void Io::Heartbeat::interval(const Duration &value)
{
    m_interval = value;
    m_timing = deriveHeartbeatTiming(m_interval, m_missLimit);   // 重新推导
    rebuildSlots();                                              // 槽数随周期变化
}

void Io::Heartbeat::missLimit(int value)
{
    m_missLimit = value;
    m_timing = deriveHeartbeatTiming(m_interval, m_missLimit);   // 重新推导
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
    rebuildSlots();                                              // 目标变了，分组要重建
}

void Io::Heartbeat::removeTarget(Id id)
{
    for (auto iter = m_targets.begin(); iter != m_targets.end(); ++iter)
    {
        if (iter->id == id)
        {
            m_probe->stop(id);
            m_targets.erase(iter);
            rebuildSlots();
            return;
        }
    }
}

void Io::Heartbeat::setProbe(std::unique_ptr<HeartbeatProbe> probe)
{
    m_probe = std::move(probe);
    if (m_probe)
    {
        m_probe->setEvidenceHandler([this](Id id, const TimePoint &now) {
            this->markAlive(id, now);
        });
    }
}
```

**`removeTarget` 不触发离线回调**：目标在执行长任务时不是掉线。

### 分槽发送

一万个目标、周期 1000 ms、时间轮每拍 1 ms。把一秒切成 1000 个槽，每拍只处理一个槽，每槽约 10 个目标：

```
slots     = 1000 ms / 1 ms = 1000
batchSize = ceil(10000 / 1000) = 10
```

```cpp
void Io::Heartbeat::tick(const TimePoint now)
{
    if (!m_enabled || !m_probe || m_targets.empty())
    {
        return;
    }

    // 槽数 = 一个周期能分多少拍：1000ms / 1ms = 1000
    const auto slots = std::max<std::size_t>(
        1, static_cast<std::size_t>(m_interval.count() / DEFAULT_TICK_INTERVAL.count()));

    // 当前拍对应哪个槽
    const auto currentSlot = static_cast<std::size_t>(
        now.time_since_epoch().count() / DEFAULT_TICK_INTERVAL.count()) % slots;

    // 分组里存的是目标下标，取回目标本身，计数才会改到同一份数据上
    for (const auto index : m_slotGroups[currentSlot])
    {
        auto &target = m_targets[index];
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

        m_probe->probe(target.id, now);   // 由策略决定怎么探
        target.lastSendTime = now;
        ++target.missed;
    }
}
```

**槽分组要预建，不能每拍重算。** 如果每拍都遍历全部目标重新分组，一万目标每秒要遍历一千万次；预建之后每拍只处理当前槽的十来个目标。分组在目标列表变化时重建：

```cpp
void Io::Heartbeat::rebuildSlots()
{
    m_slotGroups.assign(m_slots, {});
    for (std::size_t index = 0; index < m_targets.size(); ++index)
    {
        m_slotGroups[std::hash<Id>{}(m_targets[index].id) % m_slots].push_back(index);
    }
}
```

**为什么分组里存下标而不是目标副本**：副本会让分组里的漏答计数与目标列表脱节——副本加一，原件没加，漏答永远清不掉，最终所有设备都会被误判掉线。

**为什么要分槽**：如果每拍取前 N 个，第一万个目标要等一万拍才轮到一次，前面的目标每拍都轮到，周期完全乱套。分槽让每个目标按固定节奏被检查，哈希打散让各槽负载均匀。

### 在线状态的处理

业务数据正常收发也算在线。实现是让能力订阅 `IoObserver`：

```cpp
/**
 * @file heartbeatobserver.h
 * @brief Declares the observer that feeds the liveness state.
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

        void onSent(Id id, std::size_t) override
        {
            m_heartbeat->markAlive(id, std::chrono::steady_clock::now());
        }
        void onReceived(Id id, std::size_t) override
        {
            m_heartbeat->markAlive(id, std::chrono::steady_clock::now());
        }
        void onRetried(Id, WireSeq) override {}
        void onTimeout(Id, RequestId) override {}

    private:
        Heartbeat *m_heartbeat;
    };
} // namespace Io

#endif // IOCAPACITIES_HEARTBEATOBSERVER_H
```

```cpp
void Io::Heartbeat::markAlive(Id id, const TimePoint &now)
{
    for (auto &target : m_targets)
    {
        if (target.id != id)
        {
            continue;
        }

        if (now - target.lastSendTime > m_timing.timeout)
        {
            return;                 // 超出应答窗口，视为无效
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

`lastSendTime` 记录探针发出的时刻。只有落在应答窗口内的证据有效；迟到应答不会把已经判离线的目标误判回在线。

### 注册

```cpp
Heartbeat heartbeat;
HeartbeatObserver observer(&heartbeat);
auto probe = std::make_unique<RequestReplyProbe>(&loop);

heartbeat.setProbe(std::move(probe));
loop.addCapability(&heartbeat);   // 调用方能查得到
loop.addTask(&heartbeat);         // 核心每拍调它
loop.addObserver(&observer);      // 业务数据收发时通知它

heartbeat.enabled(true);
heartbeat.interval(Duration{1000});   // 超时与直发上限随之推导
heartbeat.missLimit(3);
heartbeat.addTarget(1, endpoint);
heartbeat.online([](Io::Id id, bool isOnline) {
    LOG_INFO("target %llu online:%d", id, isOnline);
});
```

### 验证

| 场景 | 期望 |
| --- | --- |
| 能力未启用 | 无探活流量 |
| 某目标连续 3 次没有证据 | 回调离线 |
| 600 ms 应答窗口内收到证据 | `missed` 清零，回调在线 |
| 窗口外到达的应答 | 视为无效，不改变在线状态 |
| `removeTarget` | 不再探活，**不触发离线回调** |
| 业务队列满 | 探活经直发通道发出，照常按节奏进行 |

### 本章小结

- 在线判定属于上层，核心只提供事件、周期任务、能力注册与直发四块积木。
- 三个时间参数由 `deriveHeartbeatTiming(interval, missLimit)` 一次推导：默认周期 1000 ms 时超时 600 ms、容忍窗口 3 s、直发上限 2 次/秒。
- 三种探活形态共用一个证据入口与一个在线出口。
- 分槽分组预建，每拍只处理当前槽；探活不重传。

---
## 第 20 章 限流与统计

### 类别参数表与名额

发送侧的约束由四张类别参数表承载：网络、CAN、串口、USB 各有一份 `CategoryQuota`，保存本类别的在途窗口、单通道在途上限、两个预算类别的保底名额与两个优先队列。

`io/categoryqueues.h`：

```cpp
/**
 * @file categoryqueues.h
 * @brief Declares the two priority queues of one transport category.
 */

#ifndef IO_CATEGORYQUEUES_H
#define IO_CATEGORYQUEUES_H

#include <cmath>
#include <cstddef>
#include <queue>
#include <vector>

#include "cxx/cxx_def.h"
#include "io/io_def.h"
#include "io/requestengine.h"

namespace Io
{
    /**
     * @brief Orders pending requests by business priority, then by deadline.
     */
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
        explicit CategoryQueues(std::size_t maxPending, double shortRatio);

        bool push(const RequestContext &ctx);
        bool peek(BudgetClass budgetClass, RequestContext &out) const;
        bool pop(BudgetClass budgetClass, RequestContext &out);
        std::size_t pending(BudgetClass budgetClass) const;

    private:
        std::size_t m_shortCapacity{0};
        std::size_t m_longCapacity{0};
        std::priority_queue<RequestContext,
                            std::vector<RequestContext>,
                            PendingComparator> m_shortQueue;
        std::priority_queue<RequestContext,
                            std::vector<RequestContext>,
                            PendingComparator> m_longQueue;
    };
} // namespace Io

#endif // IO_CATEGORYQUEUES_H
```

两个队列用小顶堆实现，排序键是**业务优先级**与**总预算截止时刻**的组合：业务优先级由调用方指定，数值越小越优先；优先级相同时先截止的先发。

入队时按请求自己的预算类别放进对应的队列，队列满就拒绝新包：

```cpp
Io::CategoryQueues::CategoryQueues(const std::size_t maxPending, const double shortRatio)
    : m_maxPending(maxPending)
{
    const auto shortCapacity = static_cast<std::size_t>(
        std::lround(static_cast<double>(maxPending) * shortRatio));
    m_shortCapacity = shortCapacity;
    m_longCapacity = maxPending - shortCapacity;
}

bool Io::CategoryQueues::push(const RequestContext &ctx)
{
    if (ctx.budgetClass == BudgetClass::Short)
    {
        if (m_shortQueue.size() >= m_shortCapacity)
        {
            return false;                  // 短预算队列满：丢弃新包
        }
        m_shortQueue.push(ctx);
        return true;
    }

    if (m_longQueue.size() >= m_longCapacity)
    {
        return false;                      // 长预算队列满：丢弃新包
    }
    m_longQueue.push(ctx);
    return true;
}

bool Io::CategoryQueues::peek(const BudgetClass budgetClass, RequestContext &out) const
{
    const auto &queue = (budgetClass == BudgetClass::Short) ? m_shortQueue : m_longQueue;
    if (queue.empty())
    {
        return false;
    }
    out = queue.top();
    return true;
}

bool Io::CategoryQueues::pop(const BudgetClass budgetClass, RequestContext &out)
{
    auto &queue = (budgetClass == BudgetClass::Short) ? m_shortQueue : m_longQueue;
    if (queue.empty())
    {
        return false;
    }
    out = queue.top();
    queue.pop();
    return true;
}

std::size_t Io::CategoryQueues::pending(const BudgetClass budgetClass) const
{
    return (budgetClass == BudgetClass::Short) ? m_shortQueue.size() : m_longQueue.size();
}
```

`io/categorytable.h`：

```cpp
/**
 * @file categorytable.h
 * @brief Declares the per-category quota table.
 */

#ifndef IO_CATEGORYTABLE_H
#define IO_CATEGORYTABLE_H

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <map>
#include <utility>

#include "cxx/cxx_def.h"
#include "io/categoryqueues.h"
#include "io/io_def.h"
#include "io/io_types.h"
#include "io/requestengine.h"

namespace Io
{
    struct CategoryQuota
    {
        Iid categoryId{};
        int windowSize{DEFAULT_WINDOW_SIZE};
        std::size_t singleChannelInflightLimit{DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT};
        std::size_t shortReserve{0};       // 短预算类保底名额
        std::size_t longReserve{0};        // 长预算类保底名额
        std::size_t maxInflightTotal{0};   // 同时在途总量上限
        CategoryQueues pending{0, DEFAULT_SHORT_REQUEST_RATIO};
        std::size_t shortInflight{0};
        std::size_t longInflight{0};
    };

    class CategoryTable
    {
    public:
        explicit CategoryTable(const IoConfig &config);

        CategoryQuota &quota(const Iid &categoryId);
        std::map<Iid, CategoryQuota> &quotas() { return m_quotas; }

        std::size_t availableShort(const Iid &categoryId) const;
        std::size_t availableLong(const Iid &categoryId) const;
        std::size_t inflightTotal(const Iid &categoryId) const;
        bool canSend(const Iid &categoryId, Id channelId) const;
        void onSent(const Iid &categoryId, Id channelId, BudgetClass budgetClass);
        void onCompleted(const Iid &categoryId, Id channelId, BudgetClass budgetClass);

    private:
        std::size_t channelInflight(const Iid &categoryId, Id channelId) const;
        std::size_t maxPendingOf(const Iid &categoryId) const;

        IoConfig m_config;
        std::map<Iid, CategoryQuota> m_quotas;
        std::map<std::pair<Iid, Id>, std::size_t> m_channelInflight;
    };
} // namespace Io

#endif // IO_CATEGORYTABLE_H
```

### 名额怎么算

窗口只有一份（默认 10 个名额），但要同时照顾两类请求：控制命令总预算 200 毫秒，固件升级一包的总预算可达 12 秒。两者都占名额，若一视同仁，长任务会把短命令堵在门外。

于是名额按预算类别动态分配：

| 情形 | 短预算类可用 | 长预算类可用 |
| --- | --- | --- |
| 对方没有排队需求 | 全部名额（可占满 10 个） | 全部名额（可占满 10 个） |
| 对方有排队需求 | 保底 4 个 | 保底 6 个 |

```cpp
std::size_t Io::CategoryTable::availableShort(const Iid &categoryId) const
{
    const auto &q = m_quotas.at(categoryId);
    const auto window{static_cast<std::size_t>(q.windowSize)};

    // 自身保底还剩几个
    const auto own = q.shortReserve > q.shortInflight
                         ? q.shortReserve - q.shortInflight
                         : 0;

    // 长类没排队时，本类可以借用长类的空闲名额
    const auto borrowedPart = window > q.shortReserve ? window - q.shortReserve : 0;
    const auto used = q.longInflight + q.pending.pending(BudgetClass::Long);
    const auto idle = borrowedPart > used ? borrowedPart - used : 0;

    return own + idle;
}

std::size_t Io::CategoryTable::availableLong(const Iid &categoryId) const
{
    const auto &q = m_quotas.at(categoryId);

    // 自身保底还剩几个
    const auto own = q.longReserve > q.longInflight
                         ? q.longReserve - q.longInflight
                         : 0;

    // 短类没排队时，本类可以借用短类的空闲名额
    const auto used = q.shortInflight + q.pending.pending(BudgetClass::Short);
    const auto idle = q.shortReserve > used ? q.shortReserve - used : 0;

    return own + idle;
}

std::size_t Io::CategoryTable::inflightTotal(const Iid &categoryId) const
{
    const auto &q = m_quotas.at(categoryId);
    return q.shortInflight + q.longInflight;
}
```

**为什么每一项都要取 `max(0, ...)`**：本类别借用了对方的名额时，在途数可能已经超过自身保底（短类在途 10 个、保底只有 4 个），此时"保底还剩几个"必须是 0，不能算成负数。

`canSend(categoryId, channelId)` 只负责一件事：判断**单个通道**的在途数有没有达到 `singleChannelInflightLimit`。类别整体的窗口由 `availableShort` / `availableLong` 负责，两处各管一件事，不重复判断。

类别第一次被用到时按配置建立参数条目（也可以在初始化阶段按插件声明预先建立，两种时机得到的条目内容相同）：

```cpp
Io::CategoryQuota &Io::CategoryTable::quota(const Iid &categoryId)
{
    auto iter = m_quotas.find(categoryId);
    if (m_quotas.end() != iter)
    {
        return iter->second;                 // 已建好，直接复用
    }

    const auto window{static_cast<std::size_t>(m_config.windowSize)};
    const auto shortReserve{static_cast<std::size_t>(
        std::lround(static_cast<double>(window) * m_config.shortRequestRatio))};

    CategoryQuota q;
    q.categoryId = categoryId;
    q.windowSize = m_config.windowSize;
    q.singleChannelInflightLimit = m_config.singleChannelInflightLimit;
    q.shortReserve = shortReserve;
    q.longReserve = window - shortReserve;
    q.maxInflightTotal = window + shortReserve;
    q.pending = CategoryQueues{maxPendingOf(categoryId), m_config.shortRequestRatio};
    return m_quotas.emplace(categoryId, q).first->second;
}
```

两个队列的容量在这里按保底比例拆开：类别容量 1024 时短队列 410、长队列 614。

发出与结束分别记两个预算类别的在途数：

```cpp
void Io::CategoryTable::onSent(const Iid &categoryId, Id channelId, BudgetClass budgetClass)
{
    auto &q = quota(categoryId);
    if (budgetClass == BudgetClass::Short)
    {
        ++q.shortInflight;
    }
    else
    {
        ++q.longInflight;
    }
    ++m_channelInflight[std::make_pair(categoryId, channelId)];
}

void Io::CategoryTable::onCompleted(const Iid &categoryId, Id channelId, BudgetClass budgetClass)
{
    auto &q = quota(categoryId);
    if (budgetClass == BudgetClass::Short)
    {
        if (q.shortInflight > 0)
        {
            --q.shortInflight;
        }
    }
    else if (q.longInflight > 0)
    {
        --q.longInflight;
    }

    auto key = std::make_pair(categoryId, channelId);
    auto iter = m_channelInflight.find(key);
    if (m_channelInflight.end() != iter && iter->second > 0)
    {
        --iter->second;
    }
}
```

同时在途的总量不超过 `windowSize + shortReserve = 14`。这样安排的效果是：固件升级占满 10 个名额后，控制命令仍能用短类的 4 个保底名额立即发出；代价是链路上最多多 4 个包，上界有界。

派发时**先长预算队列、后短预算队列**：长任务往往是大批量传输，先发能提高吞吐；短类靠保底名额保证不被拖住。

### 直发通道

只发不收的数据要排队，随业务数据一起派发；探活报文这类低频、不需要确认的报文则要走直发通道：

```cpp
/**
 * @brief Sends data without queueing.
 * @param id 通道编号
 * @param data 待发送数据
 * @return 发送结果；超出每通道频率上限时返回过载拒绝
 */
virtual Io::Result sendDirect(Id id, const cxx::byte_array &data) = 0;
```

直发与只发不收的区别只有一条：

| 对比项 | `sendOnly` | `sendDirect` |
| --- | --- | --- |
| 是否进待发队列 | 进，排在所属类别队尾 | 不进任何队列 |
| 是否占在途名额 | 不占 | 不占 |
| 是否等待应答 | 不等 | 不等 |
| 排队保护 | 受类别队列容量保护，队列满则丢弃 | 无排队保护 |
| 与业务数据的关系 | 属于业务流量，同一条队列 | 旁路业务队列，不影响业务排队与发送 |
| 适用场景 | 业务数据单向投递 | 保活探针、订阅握手等低频报文 |

因为没有排队保护，直发必须低频使用。核心为它加了每通道每秒次数上限，默认 2 次/秒：

```cpp
struct DirectCounter
{
    TimePoint windowStart{};
    int count{0};
};
```

```cpp
Io::Result Io::RequestEngine::sendDirect(Id id, const cxx::byte_array &data)
{
    auto &counter = m_directCounters[id];
    const auto now = std::chrono::steady_clock::now();

    if (m_config.directSendMaxPerSecond > 0)
    {
        if (now - counter.windowStart >= std::chrono::seconds(1))
        {
            counter.windowStart = now;
            counter.count = 0;
        }
        if (counter.count >= m_config.directSendMaxPerSecond)
        {
            notifyBackpressure(id);
            return Io::Result{Io::Status::Backpressure};
        }
        ++counter.count;
    }

    auto *transport = transportOf(id);
    if (nullptr == transport)
    {
        return Io::Result{Io::Status::InvalidArgument};
    }

    auto result = transport->send(data);
    if (!result)
    {
        return result;
    }

    notifySent(id, data.size());
    return Io::Result{};
}
```

上限的默认值 2 次/秒是"探活基准速率的两倍"：基准每秒一次，留一倍余量给抖动，再高就属于异常流量。它同时是兜底：上层实现出现死循环时，最坏也只有 2 包/秒/通道冲击传输层。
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

        std::size_t sentPacketsPerSecond() const;
        std::size_t receivedPacketsPerSecond() const;
        std::size_t sentBytesPerSecond() const;
        std::size_t receivedBytesPerSecond() const;
        std::size_t retryCount() const;
        std::size_t timeoutCount() const;

    private:
        void rollWindow();

        std::size_t m_sentPackets{0};
        std::size_t m_receivedPackets{0};
        std::size_t m_sentBytes{0};
        std::size_t m_receivedBytes{0};
        std::size_t m_retryCount{0};
        std::size_t m_timeoutCount{0};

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

- 类别参数表按类别维护在途窗口、两个优先队列与两个保底名额，满则丢弃新包。
- 在途窗口只有一份，按预算类别动态分配：对方没需求时可占满 10 个，对方有需求时退回保底池；总量不超过 14 个。
- 队列按 `(业务优先级, 截止时刻)` 排序，派发时先长预算队列。
- 直发通道不排队不占名额，受每通道每秒 2 次的上限约束。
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

核心每拍要处理所有到期的事件。以探活规模为例：10000 个目标、探活周期 1000 ms、每拍 1 ms，用 1000 个槽把目标摊开，每拍只处理 10 个目标；再叠加几百个在途请求，每秒可能上万个定时点。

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

## 第 23 章 类别参数表

### 比喻：四种运输线路各有候车区

把 IO 模块想成一个快递总站，四类线路各有一个候车区：

- **网络线路**跑大货车，候车区能排 1024 件，单件最多 65536 字节（TCP/WebSocket），走 UDP/ICMP 时单件最多 1200 字节；
- **CAN 线路**跑小三轮，候车区能排 1024 件，经典 CAN 单件最多 8 字节，CAN FD 最多 64 字节；
- **串口线路**跑摩托车，候车区能排 512 件，单件最多 1024 字节；
- **USB 线路**跑厢式车，候车区能排 512 件，单件最多 4096 字节。

每个候车区又分成两个队伍：**短件队**和**长件队**。短件是急着走的控制命令，长件是大件的长途运输。候车区满了，新来的包裹直接拒收；单件超过线路限重，连候车区都进不去。

### 四类容量与单包上限

| 类别 | 待发队列容量常量 | 值 | 在途窗口 | 每通道接收缓冲常量 | 值 |
| --- | --- | --- | --- | --- | --- |
| 网络 | `DEFAULT_NETWORK_MAX_PENDING` | 1024 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_NETWORK_RX_BUFFER_BYTES` | 65536 B |
| CAN | `DEFAULT_CAN_MAX_PENDING` | 1024 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_CAN_RX_BUFFER_BYTES` | 8192 B |
| 串口 | `DEFAULT_SERIAL_MAX_PENDING` | 512 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_SERIAL_RX_BUFFER_BYTES` | 16384 B |
| USB | `DEFAULT_USB_MAX_PENDING` | 512 | `DEFAULT_WINDOW_SIZE` = 10 | `DEFAULT_USB_RX_BUFFER_BYTES` | 16384 B |

单包上限按传输方式分别限定，与类别并列记录在 `IoConfig` 中：

| 传输方式 | 常量 | 上限 | 依据 |
| --- | --- | --- | --- |
| TCP / WebSocket | `DEFAULT_TCP_MAX_PACKET_BYTES` | 65536 B | 单帧上限，留出协议栈处理余量 |
| UDP / ICMP | `DEFAULT_UDP_MAX_PACKET_BYTES` | 1200 B | 避开 MTU 1500 分片 |
| 经典 CAN | `DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES` | 8 B | CAN 2.0 单帧数据场上限 |
| CAN FD | `DEFAULT_CAN_FD_MAX_PACKET_BYTES` | 64 B | CAN FD 单帧数据场上限 |
| 串口 | `DEFAULT_SERIAL_MAX_PACKET_BYTES` | 1024 B | 单次提交上限 |
| USB | `DEFAULT_USB_MAX_PACKET_BYTES` | 4096 B | 单次提交上限 |

单通道在途上限统一为 `DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT = DEFAULT_WINDOW_SIZE / 2 = 5`，任何一条通道最多同时占用本类别在途窗口的一半。

### 三个决定名额的常量

| 常量 | 值 | 含义 |
| --- | --- | --- |
| `DEFAULT_LONG_REQUEST_BUDGET` | 2000 ms | 总预算超过这个值的请求算长预算类 |
| `DEFAULT_SHORT_REQUEST_RATIO` | 0.4 | 短预算类的保底比例 |
| `DEFAULT_DIRECT_SEND_MAX_PER_SECOND` | 2 | 每通道每秒直发上限，0 表示不限制 |

保底名额由比例算出来：`shortReserve = round(10 × 0.4) = 4`，长类保底 `10 - 4 = 6`，同时在途总量上限 `10 + 4 = 14`。

### 入口校验与满则丢弃

```mermaid
flowchart TD
    A["提交数据"] --> B{"单包 ≤ maxPacketBytes(id) ?"}
    B -- 否 --> R1["拒绝：InvalidArgument<br/>只发不收静默丢弃"]
    B -- 是 --> C{"总预算 ≤ 2000 ms ?"}
    C -- 是 --> D["进入该类别的短预算优先队列"]
    C -- 否 --> E["进入该类别的长预算优先队列"]
    D --> F{"该类别该队列未满 ?"}
    E --> F
    F -- 否 --> R2["丢弃新包：Backpressure<br/>只发不收静默丢弃"]
    F -- 是 --> G["按 (业务优先级, 截止时刻) 排序"]
    G --> H{"本类别当前有名额 ?"}
    H -- 是 --> I["发出，占用名额"]
    H -- 否 --> J["留在队列，下一拍再试"]
```

需要发送大于单包上限的业务数据时，由调用方先分片，再按包逐个提交。分片逻辑属于业务协议，不在 IO 核心里。

### 探活不占类别参数表

探活报文由上层经直发通道发出，既不接受待发队列容量检查，也不消耗类别在途窗口；应答超时与直发上限由 `Io::deriveHeartbeatTiming(interval, missLimit)` 推导，默认 600 ms 与 2 次/秒。因此即使业务待发队列已经满载，探活仍按自己的节奏运行。

### 本章小结

- 四类传输各有自己的待发队列容量、统一在途窗口 10、单通道在途上限 5，以及每通道独立接收缓冲。
- 单包上限按传输方式分别限定，在入口校验，超限拒绝；大数据由调用方分片后提交。
- 请求按总预算分短、长两类，各类一个优先队列；待发队列满时丢弃新包。
- 探活走直发通道，与类别参数表隔离。

---

## 第 24 章 待发队列与名额

### 比喻：两个队伍与一张发件窗口

想象快递站的一个发件窗口：

- **候车区**分成短件队与长件队，队里按"取件号"排号；取件号是业务自己给的紧急程度，号小先发，号一样则先到期先发；
- **在途名额**是已经交给运输线路、还没拿到回执的包裹数，全类别共 10 个名额；
- **单通道名额**限制同一条线路最多占 5 个名额，防止一条线路把窗口全部占满。

候车区坐满了，新来的包裹**直接拒收**，不会站在门口等。

### 为什么候车区要分两个队

同一个类别里，请求的差别很大：控制命令总预算 200 毫秒，固件升级一包的总预算可达 12 秒。两者都占在途名额，若一视同仁，长任务会把短命令堵在门外。

所以每个类别分成两个预算类别，判定依据是**总预算**：

```
总预算 = 单次超时 × (总发送次数) = timeout × (maxRetries + 1)

总预算 ≤ DEFAULT_LONG_REQUEST_BUDGET（2000 ms）  → 短预算类
总预算 >  DEFAULT_LONG_REQUEST_BUDGET（2000 ms）  → 长预算类
```

### 名额怎么分

窗口只有一份，但两类请求要同时跑得动，于是名额动态分配：

| 情形 | 短预算类可用名额 | 长预算类可用名额 |
| --- | --- | --- |
| 对方没有排队需求 | 全部名额（可占满 10 个） | 全部名额（可占满 10 个） |
| 对方有排队需求 | 保底 4 个 | 保底 6 个 |

对方没需求时，本类可以把对方的空闲名额借过来，窗口不会闲置；对方有需求时，本类退回自己的保底池，互不挤占。

同时在途的总量不超过 `N + R = 14`。这是"固件升级占满 10 个名额后，控制命令仍能立刻发出"的代价：链路上最多多 4 个包，上界有界。

### 一条主线：长件队先派发，短件队有保底

```mermaid
flowchart TD
    A["提交请求"] --> B{"单包 ≤ maxPacketBytes(id) ?"}
    B -- 否 --> R1["InvalidArgument"]
    B -- 是 --> C{"总预算 ≤ 2000 ms ?"}
    C -- 是 --> D["入短预算优先队列"]
    C -- 否 --> E["入长预算优先队列"]
    D --> F{"本类别有名额 ?"}
    E --> F
    F -- 是 --> G["按 (业务优先级, 截止时刻) 出队发送"]
    F -- 否 --> H["留在队列，下一拍再试"]
    G --> I["收到应答或超时<br/>归还名额"]
```

派发时**先长预算队列、后短预算队列**：长任务往往是大批量传输，先发能提高吞吐；短类靠保底名额保证不被拖住。

### 排序键：业务优先级 + 截止时刻

队内顺序由两个键决定：

- **业务优先级**：`RequestOptions::priority`，`int` 类型，**数字越小越优先**，由调用方在提交时指定，默认 `DEFAULT_PRIORITY = 10`。它解决同类请求之间的先后问题，例如紧急指令排在普通查询前面。
- **总预算截止时刻**：优先级相同时先截止的先发，保证同一优先级内不会有人被无限期推迟。

业务优先级只在**同一预算类别内**比较。跨类的顺序由"长预算队列先派发"决定：控制命令永远走短类的保底名额，不会被大包传输挡住。

### 三道边界

| 边界 | 常量 | 值 | 满时行为 |
| --- | --- | --- | --- |
| 单包上限 | `DEFAULT_TCP_MAX_PACKET_BYTES` 等 6 项 | 65536 / 1200 / 8 / 64 / 1024 / 4096 B | 入口校验，超限拒绝；只发不收静默丢弃 |
| 待发队列 | `DEFAULT_NETWORK_MAX_PENDING` 等 4 项 | 1024 / 1024 / 512 / 512，按比例拆成短长两队 | 丢弃新包，请求回调 `Backpressure`；只发不收静默丢弃 |
| 在途名额 | `DEFAULT_WINDOW_SIZE` | 10，保底 4 / 6，总量上限 14 | 新包留在队列，等名额释放后发出 |

单通道在途上限 `DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT = DEFAULT_WINDOW_SIZE / 2 = 5`。同一类别的多条通道共用同一份名额，但单条通道最多占 5 个。

### 为什么不做复杂调度

三条规则把最坏情况直接封顶：

- 内存占用有上界：每类待发队列容量固定，不会无限增长；
- 延迟有上界：请求总预算 `timeout × (maxRetries + 1)` 在入队时就开始计时，排队期间一样到期；
- 行为可预期：公平性由保底名额、业务优先级与单通道在途上限保证，不需要估算排队时间、不需要采样 RTT，也不需要维护额外的过载状态。

业务层收到 `Backpressure` 后，可以按自己的策略稍后重试、降频或换通道，决策权留在最了解业务的一侧。

### 本章小结

- 每个传输类别两个优先队列，按 `(业务优先级, 截止时刻)` 排序，派发时先长预算队列。
- 在途窗口只有一份，按预算类别动态分配：短类保底 4、长类保底 6、总量上限 14。
- 单包上限在入口校验，超限拒绝；队列满时丢弃新包，请求回调 `Backpressure`，只发不收静默丢弃。
- 业务优先级由调用方指定，数字越小越优先，只在同一预算类别内比较。

---
## 第 25 章 接收缓冲

一万台设备同时高速上报，接收侧必须有确定的内存上界。这章讲每个通道如何独立限流。

### 比喻：每根线一个收件箱

把每个 `IoTransport` 想成一个收件箱，门口贴着容量标签：网络通道 64 KB、CAN 通道 8 KB、串口 16 KB、USB 16 KB。

- 新包裹来了，收件箱放得下就收进来，解包后交给核心线程；
- 收件箱满了，**新到达的数据直接丢弃**，并触发一次 `IoFlowControl::onOverload(id)` 通知；
- 收件箱不会让送信人停工，也不设置"快满了先停、退到某条线再恢复"的开关。

四类传输的规则完全相同，只有容量数值不同。

```mermaid
flowchart LR
    A["对端到达数据"] --> B{"本通道 ReceiveBuffer<br/>剩余空间足够 ?"}
    B -- 是 --> C["append 追加字节"]
    C --> D["DataFramer::split 解包"]
    D --> E["consume 消费已解包字节<br/>投递核心任务"]
    B -- 否 --> F["丢弃新到达数据"]
    F --> G["IoFlowControl::onOverload(id)"]
```

### ReceiveBuffer 实现

`io/receivebuffer.h`：

```cpp
/**
 * @file receivebuffer.h
 * @brief Declares the bounded per-transport receive buffer.
 */

#ifndef IO_RECEIVEBUFFER_H
#define IO_RECEIVEBUFFER_H

#include <cstddef>

#include "cxx/cxx_def.h"
#include "io/io_def.h"

namespace Io
{
    class ReceiveBuffer
    {
    public:
        explicit ReceiveBuffer(std::size_t capacity) : m_capacity(capacity) {}

        bool append(const cxx::byte_array &data);
        std::size_t consume(std::size_t bytes);
        std::size_t size() const { return m_data.size(); }
        const cxx::byte_array &data() const { return m_data; }

    private:
        std::size_t m_capacity;
        cxx::byte_array m_data;
    };
} // namespace Io

#endif // IO_RECEIVEBUFFER_H
```

`io/receivebuffer.cpp`：

```cpp
/**
 * @file receivebuffer.cpp
 * @brief Implements the bounded per-transport receive buffer.
 */

#include "io/receivebuffer.h"

bool Io::ReceiveBuffer::append(const cxx::byte_array &data)
{
    if (m_data.size() + data.size() > m_capacity)
    {
        return false;                  // 满：丢弃新到达数据
    }
    m_data += data;
    return true;
}

std::size_t Io::ReceiveBuffer::consume(std::size_t bytes)
{
    const auto consumed = std::min(bytes, m_data.size());
    if (consumed > 0)
    {
        m_data.erase(m_data.begin(), m_data.begin() + consumed);
    }
    return consumed;
}
```

`append` / `consume` / `size` 三个方法就够了。按字节计量，不按包数：一包可能是 10 字节也可能是 10 KB，只有字节数才真实反映内存压力。

### 过载通知

`IoFlowControl` 只有一个方法：

```cpp
class IoFlowControl
{
public:
    DELETE_CLASS_DEFAULT_OPERATION_V(IoFlowControl);

    virtual void onOverload(Id id) = 0;
};
```

每个 `IoTransport` 持有自己的 `ReceiveBuffer`；`notifyData` 在 `append` 返回 `false` 时丢弃新数据并调用 `onOverload(id)`（见第 12 章 `BaseTransport::notifyData`）。业务可以实现这个钩子来记日志、统计丢包或调整上报频率：

```cpp
void App::OverloadHandler::onOverload(Io::Id id)
{
    LOG_WARN("receive buffer full. id:%llu", id);
    ++m_overloadCount[id];
}
```

```mermaid
sequenceDiagram
    participant D as 对端
    participant T as IoTransport
    participant R as ReceiveBuffer
    participant F as IoFlowControl

    D->>T: 到达数据
    T->>R: append(data)
    R-->>T: false（容量不足）
    T->>F: onOverload(id)
    Note over T: 丢弃新到达数据
```

### 每通道容量

| 类别 | 常量 | 值 |
| --- | --- | --- |
| 网络 | `DEFAULT_NETWORK_RX_BUFFER_BYTES` | 65536 B |
| CAN | `DEFAULT_CAN_RX_BUFFER_BYTES` | 8192 B |
| USB | `DEFAULT_USB_RX_BUFFER_BYTES` | 16384 B |
| 串口 | `DEFAULT_SERIAL_RX_BUFFER_BYTES` | 16384 B |

容量全部来自 `IoConfig`，每个 `IoTransport` 独立持有一份，通道之间不共享、不互相覆盖。一个通道过载只影响它自己，其它通道继续正常收发。

### 本章小结

- 每个 `IoTransport` 拥有独立的 `ReceiveBuffer`，按字节计量，容量由 `IoConfig` 给出。
- 缓冲满时丢弃新到达数据，并触发 `IoFlowControl::onOverload(id)`。
- 四类传输规则一致，没有多档阈值，也没有读取开关；通道之间互不影响。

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
    T1 --> L1["独立接收缓冲<br/>独立过载通知"]
    T2 --> L2["独立接收缓冲<br/>独立过载通知"]
```

设备对象与 `Io::Id` 的归属关系由**业务层**维护。IO 核心只认识 `Io::Id`，不认识设备对象——这是行业无关原则的要求：核心只处理字节，不认识任何上层对象。

### 通道与类别的分工

| 类别 | 内容 |
| --- | --- |
| 按 `Io::Id` 独立持有 | `IoTransport` 实例、独立接收缓冲与单包上限、过载通知 |
| 按传输类别组织 | 在途窗口与两个优先队列；同类别共享，不同类别独立 |
| 全局一套，按 `Io::Id` / `Io::WireSeq` 区分归属 | 时间轮、序号映射表、超时与重传、速率统计 |

用快递站类比：每个通道有自己的收件箱（接收缓冲）和限重标签（单包上限）；每类线路有自己的候车区（类别待发队列），同类线路共享一个候车区，不同类线路各有各的；全站共用一张总登记表（序号映射表），按快递单号（`Io::WireSeq`）找到对应订单。传输类别的完整设计见第 27 章。

所以两条通道不会串线，靠的是三条规则：

1. 发送时按请求上下文的 `id` 取对应的 `IoTransport`；
2. 接收时按 `id` 进入对应的接收缓冲；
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

关闭一个通道只清除它的 `IoTransport` 与独立接收缓冲，其它通道照常工作。

### 本章小结

- 一个 `Io::Id` 对应一个 `IoTransport`；一个设备可持有多个 `Io::Id`，分别用于长连接与短连接。
- `Io::Id → 设备对象` 的归属由业务层维护，核心不认识设备对象。
- 按 `Io::Id` 独立的是通道实例、接收缓冲与单包上限；发送侧的待发队列与在途窗口按传输类别组织，见第 27 章。
- 推送回调携带 `Io::Id`，业务层据此定位设备对象。

---

## 第 27 章 传输类别：让各种 IO 互不影响

### 一个必须解决的问题

一台客户端同时连着网卡、CAN 总线、串口、USB，网卡上又同时跑着 TCP、UDP、WebSocket。如果所有传输共用同一个在途窗口和待发队列，那么网络数据一多，就会把 CAN、串口、USB 的数据全挤在后面。

反过来，如果每条通道各建一套完全独立的窗口和队列，又会出现新问题：TCP、UDP、WebSocket 的流量累加起来，可能把同一块网卡的出口撑爆。

两个要求必须同时满足：

1. **各类 IO 互不影响**；
2. **共性代码复用**——无论什么传输，超时、重传、队列的入队与派发规则完全一致。

### 分组依据：资源上是否互相影响

先看串口。两条串口线是两条独立物理链路，各自的波特率决定容量，一方抢不到另一方的带宽。但它们在主机里并不是各自独立的：两条串口由同一个核心线程串行处理，共享 CPU、中断处理与内核缓冲区。串口 A 灌数据确实会推迟串口 B 的处理。

同样的道理在 CAN 上：一条 CAN 总线上的多个节点共享这条总线，按帧级仲裁，谁也不能独占。

所以判断标准只有一条：**这一组传输方式之间，资源上是否互相影响**。互相影响的归为同一类别，共享一套待发队列与在途窗口，任何一方都吃不掉全部名额。

按这个标准划分传输类别：

| 类别标签 | 成员 | 为什么归在一起 |
| --- | --- | --- |
| `NETWORK_CATEGORY_TAG` | TCP、UDP、WebSocket、ICMP | 都走网卡，共享出口带宽与主机资源 |
| `CAN_CATEGORY_TAG` | 所有 CAN 通道 | 同一总线上的节点共享带宽并参与仲裁 |
| `SERIAL_CATEGORY_TAG` | 所有串口通道 | 共享核心线程与主机资源 |
| `USB_CATEGORY_TAG` | 所有 USB 通道 | 共享 USB 控制器带宽与主机资源 |

类别之间不共享待发队列与在途窗口。串口 115200 波特率最多 11.5 KB/s，网卡是 Gbps 量级，两者不共享任何队列或缓冲；若放进同一个待发队列，网络流量一多就会把串口的新包全部挤掉。而且这个方向的影响是不对称的：网卡满速会拖慢串口，串口满速对网卡几乎没有影响。

跨类别的影响由**核心线程的公平调度**承担：核心每拍按类别轮流取待发队列，任何单一类别都无法独占线程。

### 类别参数表：四类容量一目了然

核心用 `CategoryTable` 管理四类 `CategoryQuota`（代码见第 20 章），每类记录：在途窗口、单通道在途上限、两个预算类别的保底名额、总量上限、两个优先队列，以及两个预算类别各自的在途计数。四类传输的规则完全一致，差别只在参数值。

| 类别 | 待发队列容量 | 在途窗口 | 单通道在途上限 | 每通道接收缓冲 |
| --- | --- | --- | --- | --- |
| 网络 | `DEFAULT_NETWORK_MAX_PENDING` = 1024 | `DEFAULT_WINDOW_SIZE` = 10 | 5 | `DEFAULT_NETWORK_RX_BUFFER_BYTES` = 65536 B |
| CAN | `DEFAULT_CAN_MAX_PENDING` = 1024 | `DEFAULT_WINDOW_SIZE` = 10 | 5 | `DEFAULT_CAN_RX_BUFFER_BYTES` = 8192 B |
| 串口 | `DEFAULT_SERIAL_MAX_PENDING` = 512 | `DEFAULT_WINDOW_SIZE` = 10 | 5 | `DEFAULT_SERIAL_RX_BUFFER_BYTES` = 16384 B |
| USB | `DEFAULT_USB_MAX_PENDING` = 512 | `DEFAULT_WINDOW_SIZE` = 10 | 5 | `DEFAULT_USB_RX_BUFFER_BYTES` = 16384 B |

单包上限按传输方式分别限定，在入口校验，超限直接拒绝：

| 传输方式 | 上限常量 | 值 |
| --- | --- | --- |
| TCP / WebSocket | `DEFAULT_TCP_MAX_PACKET_BYTES` | 65536 B |
| UDP / ICMP | `DEFAULT_UDP_MAX_PACKET_BYTES` | 1200 B |
| 经典 CAN | `DEFAULT_CAN_CLASSIC_MAX_PACKET_BYTES` | 8 B |
| CAN FD | `DEFAULT_CAN_FD_MAX_PACKET_BYTES` | 64 B |
| 串口 | `DEFAULT_SERIAL_MAX_PACKET_BYTES` | 1024 B |
| USB | `DEFAULT_USB_MAX_PACKET_BYTES` | 4096 B |

所有常量都在 `io_def.h` 定义、在 `IoConfig` 中暴露，按实际链路调整即可，核心实现一行不改。

```mermaid
flowchart TB
    subgraph CORE["核心：CategoryTable"]
        Q1["网络类<br/>短 410 / 长 614<br/>窗口 10 / 保底 4+6"]
        Q2["CAN 类<br/>短 410 / 长 614<br/>窗口 10 / 保底 4+6"]
        Q3["串口类<br/>短 205 / 长 307<br/>窗口 10 / 保底 4+6"]
        Q4["USB 类<br/>短 205 / 长 307<br/>窗口 10 / 保底 4+6"]
    end
    subgraph UP["上层：在线状态能力"]
        H["直发通道探活<br/>1000 槽 / 每拍 10 个"]
    end
    Q1 --> T1["TCP / UDP / WebSocket / ICMP"]
    Q2 --> T2["经典 CAN / CAN FD"]
    Q3 --> T3["串口"]
    Q4 --> T4["USB"]
    H -.->|"不进业务队列"| T1
    H -.->|"不进业务队列"| T2
```

### 插件声明类别与单包上限

插件在 `IoTransportSet` 上声明每个通道属于哪个类别（`categoryOf(id)`），以及该通道的单包上限（`maxPacketBytes(id)`）：

```cpp
class IoTransportSet
{
public:
    DELETE_CLASS_DEFAULT_OPERATION_V(IoTransportSet);

    virtual IoTransport *transport(Id id) = 0;
    virtual Iid categoryOf(Id id) const = 0;
    virtual std::size_t maxPacketBytes(Id id) const = 0;
};
```

类别标识用 `Iid` 表示，由 `Io::makeCategoryId(tag)` 构造，核心只按它查 `CategoryTable`；多个插件返回同一类别标识时，同类别通道自动共享一套待发队列与在途窗口。单包上限则按具体传输方式给出，同一个网络类别里的 TCP 通道与 UDP 通道可以有不同的上限。

### 类别内公平与探活隔离

同类别通道共享一套队列与窗口，靠两条规则保证不互相饿死：

**规则一：按预算类别分配名额**。短预算类保底 4 个、长预算类保底 6 个；对方没有排队需求时可占满整个窗口，对方有需求时退回自己的保底池；总量不超过 14 个。

**规则二：单通道在途上限**。单条通道最多占 `DEFAULT_SINGLE_CHANNEL_INFLIGHT_LIMIT = 5` 个在途名额（窗口 10 的一半），防止一条通道独占整类窗口：

```cpp
if (!m_categories.canSend(categoryId, ctx.id))
{
    // 名额不足时不取出，留在堆里，下一拍再试
    continue;
}
```

派发时按类别轮流取队列，任一类别都无法独占核心线程：

```cpp
for (auto &[categoryId, quota] : m_categories.quotas())
{
    // 先长预算队列，后短预算队列
    for (const auto budgetClass : {BudgetClass::Long, BudgetClass::Short})
    {
        const auto available = (budgetClass == BudgetClass::Long)
                                   ? m_categories.availableLong(categoryId)
                                   : m_categories.availableShort(categoryId);

        for (std::size_t i = 0; i < available; ++i)
        {
            RequestContext ctx;
            if (!quota.pending.peek(budgetClass, ctx))
            {
                break;
            }

            if (!m_categories.canSend(categoryId, ctx.id))
            {
                break;                    // 名额不足时不取出，下一拍再试
            }

            quota.pending.pop(budgetClass, ctx);
            // 编码、过滤、发送；发送成功后 m_categories.onSent(categoryId, ctx.id, ctx.budgetClass)

            // 同时在途总量上限
            if (m_categories.inflightTotal(categoryId) >=
                m_categories.quota(categoryId).maxInflightTotal)
            {
                break;
            }
        }
    }
}
```

队列满时新包直接丢弃，请求回调 `Backpressure`、只发不收静默丢弃，没有额外的过载状态与恢复判断。

探活完全隔离于这套类别参数表：探活报文由上层经直发通道发出，不进业务待发队列、不占业务在途窗口，不重传；应答超时、离线容忍窗口与直发上限由 `deriveHeartbeatTiming(interval, missLimit)` 一次推导（默认 600 ms、3 s、2 次/秒）。

### 新增一种传输方式要做什么

以 USB 为例，插件在创建通道时声明类别与单包上限，接收缓冲容量由 `IoConfig` 的 `DEFAULT_USB_RX_BUFFER_BYTES` 统一给出：

```cpp
Io::IoTransport *UsbPlugin::UsbTransportSet::createTransport(Io::Id id)
{
    addCategory(id, Io::makeCategoryId(Io::USB_CATEGORY_TAG));
    addPacketLimit(id, Io::DEFAULT_USB_MAX_PACKET_BYTES);
    return new(std::nothrow) UsbTransport();
}
```

核心一行不改。这就是"核心不认识通信技术"的具体落地：技术差异全部封闭在插件的类别声明、单包上限与传输实现里。

### 多网卡、多串口这类问题模块不操心

一个常见疑问：客户端有两块网卡，两条串口线，插件怎么知道通道走哪块网卡？

答案是**模块不需要知道**。出口由操作系统的路由表按目的地址决定，应用无法可靠预知——多路径哈希会把同一个连接的包分散到不同出口，链路聚合与故障转移也会让出口在运行时改变。

因此模块不识别网卡、不推断出口，也不要求调用方声明分组。物理网卡与物理总线的带宽分配由操作系统按设备整形承担；模块负责的是类别之间的逻辑隔离与类别内部的公平分配——某一类别的高流量不会耗尽另一类别的队列与在途名额。

### 一个通信库插件如何支持多种传输

一个插件封装的是**一个通信库**，不是一种协议。例如基于 libhv 的插件，其 `IoTransportSet` 能创建 `TcpIoTransport`、`UdpIoTransport`、`WebSocketTransport`，都声明为网络类，但分别按 TCP 与 UDP 声明单包上限；基于 Asio 的插件能创建 TCP、UDP、ICMP、串口的传输对象，其中串口声明为串口类，其余声明为网络类。

业务层使用某种传输时，分配一个 `Io::Id`、传入对应的 `Endpoint` 子类，由所属插件的 `IoTransportSet` 创建传输对象。`request`、`sendOnly`、`sendDirect` 的调用方式与传输类型无关。

### 本章小结

- 传输类别按"资源上是否互相影响"划分；同类别共享一套在途窗口与两个优先队列，不同类别独立。
- 四类容量与单包上限全部定义在 `io_def.h` 的 `DEFAULT_*` 常量并出现在 `IoConfig` 中。
- 类别内靠保底名额、业务优先级与单通道在途上限 5 保证公平；队列满即丢弃新包。
- 探活走直发通道，与类别参数表完全隔离。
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

### Q7：在线状态能力默认关闭，会不会有问题？

默认关闭是安全的：调用方要显式开启才开始探活。没有目标就没有探活，不会有意外流量。

### Q8：单包超过上限怎么办？

在入口直接拒绝：请求-应答回调 `InvalidArgument` 并返回空 `optional`，只发不收静默丢弃。上限按传输方式分别限定（TCP/WebSocket 65536 B、UDP/ICMP 1200 B、经典 CAN 8 B、CAN FD 64 B、串口 1024 B、USB 4096 B），更大的业务数据由调用方分片后分多次提交。详见第 23 章。

### Q9：为什么 `IoLoop` 不提供 `isOpen()`？

`open()` / `send()` / `close()` 都返回 `Result`，连接状态已经能问出来。在线离线由上层在线状态能力的 `online(id, bool)` 统一通知。再加一个查询接口就多一处可能不一致的地方。

### Q10：时间轮的时间跳跃超过一圈怎么办？

逐格推进，途经的格子全部处理。被跳过的圈数记在条目的 `rounds` 上，每经过一格减一次。

### Q11：怎么确认一个请求只回调一次？

三条保障：

1. 请求终结时 `generation` 加一，使时间轮里的旧条目失效；
2. 映射表按 `requestId` 批量清理，迟到应答查不到对应关系；
3. `finish()` 是唯一的成功与超时终结入口，业务回调只在 `finish()` 里发出。

### Q12：一个设备能否持有多个通道？

可以。一个设备分配多个 `Io::Id`，每个对应一个独立的 `IoTransport`，例如长连接承载控制指令、短连接承载大数据。`Io::Id → 设备对象` 的归属由业务层维护，推送回调携带 `Io::Id` 供业务层定位设备。详见第 26 章。

### Q13：多种传输方式同时工作，怎么避免互相挤占？

按传输类别隔离。同一类别的全部通道共享一套在途窗口（窗口 10、单通道在途上限 5）与两个优先队列，不同类别的参数表相互独立；队列满时丢弃新包，探活走直发通道。详见第 27 章。

### Q14：待发队列满了会怎样？

新包立即丢弃：请求-应答回调 `Backpressure` 并返回空 `optional`，只发不收静默丢弃。队列容量按类别固定（网络/CAN 1024，串口/USB 512），业务收到拒绝后可以自行决定重试时机或降频。详见第 24 章。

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
| `io/ioflowcontrol.h` | Io/include/Io | 接收过载通知钩子 |
| `io/sequencecodec.h` | Io/include/Io | 序号编解码钩子 |
| `io/dataframer.h` | Io/include/Io | 字节流分帧钩子 |
| `io/iocapability.h` | Io/include/Io | 能力基类 |
| `io/ioloop.h` | Io/include/Io | 主接口（冻结） |
| `io/iioplugin.h` | Io/include/Io | 插件契约（冻结） |
| `io/iopluginset.h` | Io/include/Io | 插件加载器 |
| `io/ioloop.cpp` | Io/src/Io | 主循环实现 |
| `io/requestengine.h/.cpp` | Io/src/Io | 请求引擎 |
| `io/categoryqueues.h/.cpp` | Io/src/Io | 类别的两个优先队列 |
| `io/categorytable.h/.cpp` | Io/src/Io | 类别参数表（在途窗口与待发队列） |
| `io/timingwheel.h/.cpp` | Io/src/Io | 时间轮 |
| `io/receivebuffer.h/.cpp` | Io/src/Io | 每通道接收缓冲 |
| `iobase/basetransport.h/.cpp` | IoBase | 插件公共基类 |
| `iobase/basetransportset.h/.cpp` | IoBase | 传输集合基类 |
| `iocapacities/heartbeat.h/.cpp` | IoCapacities | 在线状态能力（上层实现） |
| `iocapacities/heartbeatobserver.h/.cpp` | IoCapacities | 存活证据观察者 |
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
第 17-21 章  完整功能：请求引擎、解包、在线状态、限流统计、过滤器
第 22-25 章  吃透难点：时间轮、类别参数表、待发队列、接收缓冲
第 26 章     一个设备多个通道：归属映射、推送带 Id、通道开闭
第 27 章     传输类别：分组依据、类别参数表、单包上限、类别内公平与探活隔离
```

写代码时拿不准某个设计，回到对应的章节，那里有比喻、有图、有完整的算法描述。

祝你写得顺利。
