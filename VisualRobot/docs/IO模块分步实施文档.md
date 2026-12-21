# IO 模块分步实施文档

> 阶段：实施清单
> 执行纪律：严格按步骤推进，每完成一步并执行验证后，暂停等待确认，再进入下一步。不跨步实现。

---

## 目录

1. 执行约定
2. 第 0 步：引入 libhv 库
3. 第 1 步：Io 工程骨架与冻结接口
4. 第 2 步：IoBase 公共基类
5. 第 3 步：IoLoop 骨架
6. 第 4 步：钩子注册与能力机制
7. 第 5 步：IoPluginSet 宿主与空 LibhvPlugin
8. 第 6 步：LibhvPlugin 基于 WebSocket 收发
9. 第 7 步：请求-应答引擎
10. 第 8 步：解包与序列号编解码
11. 第 9 步：心跳能力
12. 第 10 步：限流与速率统计
13. 第 11 步：IoFilters 与 Filter 链
14. 验证总表
15. 执行纪律

---

## 1. 执行约定

### 1.1 步骤结构

每一步包含五项：目标、产出文件、实现要点、验证方法、验收标准。

### 1.2 推进规则

```mermaid
flowchart LR
    A["第 N 步实现"] --> B["执行本步验证"]
    B --> C{"验证通过?"}
    C -- 否 --> A
    C -- 是 --> D["暂停，等待确认"]
    D --> E["第 N+1 步"]
```

- 一步未完成验证，不进入下一步。
- 不提前实现后续步骤的功能。
- 每步只引入本步必须的代码。

### 1.3 通用约束

- 全工程 C++17，遵循《C++编码规范.md》。
- 定义按文件分工：常量与类型别名进 `io_def.h`，简单结构体与枚举进 `io_types.h`，复杂类各自单独建文件，见《C++编码规范.md》2.5 节。
- 变量名一律 `data`，不用 `payload`。
- 时间用 `std::chrono`，字段名不带单位后缀。
- 字节用 `cxx::byte` / `cxx::byte_array` / `cxx::byte_stream`。
- 所有 ID 参数叫 `id`，不出现 `deviceId`。
- 指针参数默认 `const T *`，非 const 例外必须在注释中说明原因。
- 类名约定：除插件契约 `IIoPlugin` 外，所有类不以 `I` 开头；`Io` 开头的类名允许。
- 不主动编译验证时，以静态检查和可编译的独立测试程序为准。

---

## 2. 第 0 步：引入 libhv 库

### 2.1 目标

把 libhv 作为第三方库接入工程，确认编译、链接、运行链路通畅，为插件实现做准备。

### 2.2 产出文件

- `3rdparty/libhv/`：libhv 源码
- 根 `CMakeLists.txt`：增加 `add_subdirectory`
- 一个最小验证程序

### 2.3 实现要点

- 将 libhv 源码加入工程，配置头文件路径与链接目标。
- 确认 WebSocket 客户端功能可用。
- 确认 DLL 部署路径与调试环境一致。
- 本步只验证 libhv 本身，不写任何 IO 模块代码。

### 2.4 验证方法

写一个最小程序：创建 WebSocket 客户端，连接本地 echo server，发送一条消息并收到回显。

```text
预期输出：send "ping" → recv "ping"
```

### 2.5 验收标准

- 头文件包含正确，无编译错误。
- 链接成功，无符号缺失。
- 运行时能完成一次 WebSocket 消息往返。

---

## 3. 第 1 步：Io 工程骨架与冻结接口

### 3.1 目标

建立 Io 工程，定义全部冻结接口，产出动态库。本步只有声明，没有实现。

### 3.2 产出文件

```
Io/
├── CMakeLists.txt              （BUILD_SHARED_LIBS，产出动态库）
├── include/Io/
│   ├── io_def.h                （常量 + 类型别名 + 函数类型）
│   ├── io_types.h              （枚举 + 纯数据结构体）
│   ├── endpoint.h
│   ├── iotransport.h
│   ├── iotransportset.h
│   ├── iofilter.h
│   ├── ioobserver.h
│   ├── iotask.h
│   ├── sequencecodec.h
│   ├── dataframer.h
│   ├── iocapability.h
│   ├── ioloop.h
│   ├── iioplugin.h
│   └── iopluginset.h
└── src/Io/
    └── iioplugin.cpp
```

### 3.3 实现要点

- `io_def.h`：类型别名（`Id`、`RequestId`、`WireSeq`、`Duration`、`TimePoint`、`Iid`）、函数类型（`CompletionHandler`、`DataHandler`）、全部常量。所有默认值写成 `DEFAULT_*` 常量，与架构文档 2.4 节符号表逐一对应：`DEFAULT_WINDOW_SIZE`、`DEFAULT_PRIORITY`、`DEFAULT_TIMEOUT`、`DEFAULT_MAX_RETRIES`、`DEFAULT_MAX_PENDING`、`DEFAULT_MAX_PENDING_BYTES`、`DEFAULT_RESUME_PENDING`、`DEFAULT_MAX_QUEUE_DELAY`、`DEFAULT_AGING_THRESHOLD`、`DEFAULT_URGENT_MARGIN`、`DEFAULT_MAX_RX_BUFFER_SIZE`、`DEFAULT_WHEEL_SLOTS`、`DEFAULT_TICK_INTERVAL`、`DEFAULT_MAX_TARGETS`、`DEFAULT_MISS_LIMIT`、`DEFAULT_HEARTBEAT_INTERVAL`，以及插件版本与 `INVALID_REQUEST_ID`。常量清单以架构文档 6.1 节为准。
- `io_types.h`：`Status` 枚举（含 `SendFailed`）、`Result`（`operator bool()` 放最前）、`RequestOptions`、`IoConfig`、`Version`、`CapabilityInfo`。结构体字段默认值引用 `io_def.h` 的 `DEFAULT_*` 常量，不写裸数字。`RequestOptions` 用 `DEFAULT_TIMEOUT`、`DEFAULT_MAX_RETRIES`、`DEFAULT_PRIORITY`；`IoConfig` 用 `DEFAULT_MAX_PENDING`、`DEFAULT_MAX_PENDING_BYTES`、`DEFAULT_RESUME_PENDING`、`DEFAULT_MAX_QUEUE_DELAY`、`DEFAULT_AGING_THRESHOLD`、`DEFAULT_URGENT_MARGIN`、`DEFAULT_MAX_RX_BUFFER_SIZE`。
- `endpoint.h`：`Endpoint` 基类含嵌套 `Type` 枚举；`NetworkEndpoint` 抽象中间层；`Ipv4Endpoint`、`Ipv6Endpoint`、`WebSocketEndpoint`、`SerialEndpoint` 子类。
- `iotransport.h`：方法顺序 `onData → open → send → close`，不提供 `isOpen()`；`send` 返回 `Io::Result` 反映底层发送成败。
- `iotransportset.h`：`transport(id)` 按 id 查找传输对象，非 const 例外注明懒创建写缓存。
- 五个钩子接口：`iofilter.h`（`IoFilter`，`onSend`/`onReceive`）、`ioobserver.h`（`IoObserver`，5 个采集事件：发送/接收/重试/超时/背压）、`iotask.h`（`IoTask`，`tick(const TimePoint &now)`）、`sequencecodec.h`（`SequenceCodec`，`encode`/`decode`）、`dataframer.h`（`DataFramer`，`split`）。五个接口互不继承，都不继承 `IoCapability`。`IoObserver` 只做采集，不承载在线状态。
- `iocapability.h`：`IoCapability` 基类，用 `DELETE_CLASS_DEFAULT_OPERATION_V(IoCapability)`（该宏已含虚析构），不重复写虚析构。
- `ioloop.h`：`IoLoop`，方法顺序按架构文档 6.7 节，含五个钩子注册入口（`addSequenceCodec`/`addDataFramer` 用 `const` 指针）、三个能力方法、`queryInterface<T>` 模板助手。非 const 指针参数在声明处注释原因。
- `iioplugin.h`：`IIoPlugin` + `PLUMA_PROVIDER_HEADER(IIoPlugin)`，这是唯一以 `I` 开头的类。
- `iioplugin.cpp`：`PLUMA_PROVIDER_SOURCE(IIoPlugin, IO_PLUGIN_VERSION, IO_PLUGIN_LOWEST_VERSION)`。
- 所有头文件用宏保护 `IO_XXX_H`，英文 Doxygen 注释。
- 所有接口类用 `DELETE_CLASS_DEFAULT_OPERATION_V` 禁用拷贝。

### 3.4 验证方法

写独立测试程序 `compile_test.cpp`，逐个 include 所有头文件，空 `main()`：

```cpp
#include "io/io_def.h"
#include "io/io_types.h"
#include "io/endpoint.h"
#include "io/iotransport.h"
#include "io/iofilter.h"
#include "io/ioobserver.h"
#include "io/iotask.h"
#include "io/sequencecodec.h"
#include "io/dataframer.h"
#include "io/iocapability.h"
#include "io/ioloop.h"
// ... 其余头文件

int main()
{
    return 0;
}
```

补充断言：

- `Io::Result{}` 转 bool 为 true；`{Io::Status::Timeout}` 转 bool 为 false。
- 构造 `Ipv4Endpoint{"192.168.0.1", 5050}`，基类指针 `dynamic_cast` 取回子类，读到 host 和 port。
- `RequestOptions{}` 的 `timeout` 为 `DEFAULT_TIMEOUT`，`maxRetries` 为 `DEFAULT_MAX_RETRIES`。
- 五个钩子接口之间、钩子与 `IoCapability` 之间没有继承关系（用 `std::is_base_of` 断言）。
- `IoTransport` 没有 `isOpen` 方法（编译期不可调用）。

### 3.5 验收标准

- 全部头文件可独立编译，零错误零警告。
- 断言全部通过。
- 接口清单与架构文档第 9 章一致。
- Io 工程产出动态库。

---

## 4. 第 2 步：IoBase 公共基类

### 4.1 目标

实现所有插件共用的状态管理与按 id 缓存，产出动态库，插件后续只需实现真实传输。

### 4.2 产出文件

```
IoBase/
├── CMakeLists.txt              （BUILD_SHARED_LIBS，产出动态库）
├── include/IoBase/
│   ├── basetransport.h
│   ├── basetransportset.h
│   └── iobase_export.h
└── src/IoBase/
    ├── basetransport.cpp
    └── basetransportset.cpp
```

### 4.3 实现要点

`BaseTransport` 实现 `IoTransport` 中不依赖具体 IO 技术的部分：

- `m_opened`：内部状态，供 `open`/`close` 维护；不对外暴露 `isOpen()`，在线状态由心跳能力的 `online(id, bool)` 回调通知。
- `onData(handler)` 把回调存进 `m_handler`
- `notifyData(data)`：追加到 `m_rxBuffer`，本步仅缓存，解包逻辑在第 8 步加入
- `open/close`：维护 `m_opened`，真实连接留给派生类 override
- `send()` 纯虚

`BaseTransportSet` 实现 `IoTransportSet`：

- `std::map<Id, std::unique_ptr<IoTransport>> m_transports`
- `transport(id)` 查缓存，未命中调 `createTransport(id)`，创建后缓存
- 析构用 `cxx::free(m_transports)`

### 4.4 验证方法

写 `FakeTransport : BaseTransport`，只实现 `send()`；写 `FakeSet : BaseTransportSet`，实现 `createTransport()`：

- `transport(1)` 两次返回同一对象（缓存命中）。
- `transport(1)` 与 `transport(2)` 返回不同对象。
- 调 `notifyData(data)` 后 `m_rxBuffer` 内容正确（本步只验证缓存）。
- 析构不崩溃、无泄漏。

### 4.5 验收标准

- 缓存命中与隔离正确。
- 生命周期方法行为正确。
- 无内存泄漏。
- IoBase 工程产出动态库。

---

## 5. 第 3 步：IoLoop 骨架

### 5.1 目标

让核心线程能启动、能接收外部任务，不处理任何业务。

### 5.2 产出文件

```
Io/include/Io/ioloop.h     （补充声明）
Io/src/Io/ioloop.cpp       （新增）
```

### 5.3 实现要点

- `std::thread` + `std::mutex` + `std::condition_variable` + `std::queue<std::function<void()>>`
- `run()` 循环：`wait` → 取任务 → 执行
- `post(task)` 压队列 + `notify_one()`
- `onData(data)` 跨线程被调用，只做两件事：拷贝 data、`post` 一个 `handleData` 任务
- `handleData(data)` 本步只打日志
- `stop()` 通知并 join 线程

### 5.4 验证方法

- 两个外部线程各 `post` 100 个任务，主线程等待，检查总数 200 且无丢失。
- 在 `handleData` 打印线程 id，确认与 `run()` 所在线程一致，且与调用线程不同。
- 调 `stop()` 后线程退出，程序正常结束。

### 5.5 验收标准

- 任务不丢、顺序正确。
- `onData` 投递的任务在 loop 线程执行。
- 停止干净，无卡死。

---

## 6. 第 4 步：钩子注册与能力机制

### 6.1 目标

实现五个钩子的注册存储与能力的注册、移除、查询，为后续所有扩展打基础。两类机制各自独立，核心不做类型分流。

### 6.2 产出文件

```
Io/src/Io/ioloop.cpp   （补充钩子与能力方法）
```

### 6.3 实现要点

钩子注册，五个入口各自存入对应的容器，彼此独立：

- `addFilter(IoFilter *)` → 追加到 filter 链
- `addObserver(IoObserver *)` → 追加到观察者列表
- `addTask(IoTask *)` → 追加到周期任务列表
- `addSequenceCodec(const SequenceCodec *)` → 保存为唯一编解码器
- `addDataFramer(const DataFramer *)` → 保存为唯一分帧器

能力注册，只处理服务型能力：

- `addCapability(IoCapability *capability)`：以能力自带的 Iid 为键存入能力表。不做任何 `dynamic_cast` 分流。
- `removeCapability`：从能力表移除。
- `queryInterface(iid)`：查能力表，未命中返回 nullptr。

### 6.4 验证方法

定义三类对象：一个 `IoFilter` 实现、一个 `IoObserver` 实现、一个 `IoCapability` 实现：

- 五个钩子入口注册后，各自容器内元素数正确增加；Codec 与 Framer 再次注册会替换旧对象。
- `addCapability` 后，`queryInterface<T>(loop)` 取回的指针与注册对象一致。
- 注册未知 Iid 的能力，再 `queryInterface` 该 Iid 能取到。
- `queryInterface` 一个未注册的 Iid 返回 nullptr。
- `removeCapability` 后能力表对应项被删除，查询返回 nullptr。
- 一个能力对象即使同时实现了钩子接口，若只调用 `addCapability`，它不会出现在任何钩子容器中。

### 6.5 验收标准

- 五个钩子容器各自独立，注册与替换行为正确。
- 能力查询与移除行为正确。
- 未知能力返回 nullptr，不崩溃。
- 没有基于类型的自动分流。

---

## 7. 第 5 步：IoPluginSet 宿主与空 LibhvPlugin

### 7.1 目标

让 Pluma 能发现、加载、卸载 LibhvPlugin，插件暂无实际功能。

### 7.2 产出文件

```
Io/include/Io/iopluginset.h      （补充声明）
Io/src/Io/iopluginset.cpp        （新增）
LibhvPlugin/
├── CMakeLists.txt
├── include/LibhvPlugin/
│   └── libhvioplugin.h
└── src/LibhvPlugin/
    ├── libhvioplugin.cpp
    ├── connector.cpp
    └── libhvtransportset.h（空壳）
```

### 7.3 实现要点

`IoPluginSet`：

- `acceptProviderType<IIoPluginProvider>()`
- `loadFromFolder("plugins/io", true)`
- `getProviders()` → `create()` → `initial()` → `transportSet()`
- 失败时 `cleanup()`，卸载前删除插件对象
- 用 id 去重，重复 id 拒绝

`LibhvIoPlugin`：

- `final : public Io::IIoPlugin`，`DELETE_CLASS_DEFAULT_OPERATION`
- `id()` 返回 `"LibhvPlugin"`
- `initial()/cleanup()` 打日志返回 `Io::Result{Status::Ok}`
- `transportSet()` 返回空的 `LibhvTransportSet`
- 头文件 `PLUMA_INHERIT_PROVIDER(LibhvIoPlugin, Io::IIoPlugin)`
- cpp 里写一份 `PLUMA_PROVIDER_SOURCE(IIoPlugin, IO_PLUGIN_VERSION, IO_PLUGIN_LOWEST_VERSION)`

`connector.cpp`：`PLUMA_CONNECTOR bool connect(pluma::Host &host)` 注册 provider。

CMake：`POST_BUILD` 把 DLL 复制到 `${PLUGINS_DIR}/io`。

### 7.4 验证方法

- 宿主调 `loadPlugin()`，返回 id 列表包含 `"LibhvPlugin"`。
- 构造两个 id 相同的插件，第二个被拒绝。
- 连续加载两次、卸载两次，无崩溃、无句柄泄漏。

### 7.5 验收标准

- 插件可被发现、加载、卸载。
- 重复 id 被拒绝。
- 生命周期调用顺序正确。

---

## 8. 第 6 步：LibhvPlugin 基于 WebSocket 收发

### 8.1 目标

插件能真正建立连接、发送数据、把收到的数据送回核心。

### 8.2 产出文件

```
LibhvPlugin/
├── include/LibhvPlugin/
│   ├── libhvtransport.h
│   └── libhvtransportset.h
└── src/LibhvPlugin/
    ├── libhvtransport.cpp
    └── libhvtransportset.cpp
```

### 8.3 实现要点

`LibhvTransportSet` 继承 `BaseTransportSet`，只实现 `createTransport(id)` → `new(std::nothrow) LibhvTransport`。

`LibhvTransport` 继承 `BaseTransport`：

- `open(endpoint)`：`dynamic_cast<const WebSocketEndpoint *>` 取 host/port/path/secure，创建 libhv `WebSocketClient`，设置 `onopen/onmessage/onclose`，连接；成功后置 `m_opened`
- `send(data)`：通过 WebSocket 帧发送，返回 `Io::Result` 反映本次发送成败
- `onmessage` 回调：收到完整消息（自带消息边界，不处理粘包）→ 调 `notifyData(data)`
- `close()`：关闭连接、清状态
- 连接相关错误通过 `open`/`send` 的 `Result` 与 `SendFailed` 回调上报；在线与离线由心跳能力的 `online(id, bool)` 通知，不提供 `isOpen()`

约束：插件内不许出现 asio、Qt 或其它 IO 库。

### 8.4 验证方法

- 起本地 WebSocket echo server。
- `open(WebSocketEndpoint{...})` 返回 `Status::Ok`。
- `send("ping")`，核心 `handleData` 收到 `"ping"`。
- 打印线程 id：libhv 读回调在插件线程，`handleData` 在 loop 线程，中间经过 `post`。
- 连接断开时 `send()` 返回失败状态，核心回调 `SendFailed`。

### 8.5 验收标准

- 字节双向流动正确。
- 线程归属正确，跨线程通过 post。
- WebSocket 连接与关闭正常，发送失败能被上层感知。
- 在线状态由心跳 `online(id, bool)` 回调通知，无 `isOpen()` 查询接口，`IoObserver` 不承载连接状态。

---

## 9. 第 7 步：请求-应答引擎

### 9.1 目标

实现 `request()`、`sendOnly()`、`cancel()`，以及入队准入、分层调度、超时重传、时间轮与幂等。

### 9.2 产出文件

```
Io/include/Io/requestengine.h
Io/src/Io/requestengine.cpp
Io/src/Io/ioloop.cpp（补充业务方法）
```

### 9.3 实现要点

数据结构：

- `orders`：`std::map<WireSeq, RequestId>`，一张表
- `Inflight`：最多 `N` 个槽位，每槽存 `RequestId`、`wire_seq`、`retryCount`、`attemptDeadline`、`generation`、`options`、`handler`
- `Pending`：分层优先队列，层内按 `requestDeadline` 升序
- 时间轮：`array<vector<TimerEntry>, W>` + 游标 + 每 `Δ` 一拍，`W`、`Δ` 为 `io_def.h` 常量

`generation` 是请求的代次，相当于版本号。每登记一次时间轮条目，请求的代次加 1，新条目带上该值；请求对象记住自己当前是第几代。取出条目时，条目代次与请求当前代次一致才处理，不一致说明它已被新登记取代或请求已结束，直接丢弃。这样旧条目不必从轮子里删除，靠代次自然失效。

`request()` 流程：

1. 在入口记 `requestDeadline = now + T × (K + 1)`，生成 `requestId`。计时从这一刻开始，调用方的等待时间计入预算。
2. 入队准入：`预估排队时间 = Pending 长度 / μ`，若 `now + 预估排队时间 ≥ requestDeadline`，立即通过 `handler` 回调 `Backpressure`，返回 `INVALID_REQUEST_ID`。
3. 准入通过则写入时间轮，条目类型 `Total`，`deadline = requestDeadline`。
4. 进入 Pending 对应优先级层，层内按 `requestDeadline` 升序。

调度，四条规则优先级依次生效：

1. 默认取最高非空层的队首。
2. 同一层内 `requestDeadline` 早的先发。
3. 低优先级层队首等待超过 `agingThreshold` 时逐级提升层级。
4. 任何队首满足 `requestDeadline - now < urgentMargin` 时无视优先级排到队首。

出队发送：

1. 出队后立即检查 `now ≥ requestDeadline`，是则判 `Timeout`、不发送。
2. 分配 `wire_seq`、记入 `orders`、`codec.encode` 填序列号。
3. 依次调用各 Filter 的 `onSend`。
4. 再次检查 `now ≥ requestDeadline`，是则判 `Timeout`、不发送。
5. 调 `transport.send(data)`。
   - 返回失败：清理 `orders`、释放槽位，立即同步回调 `SendFailed`，不重传。
   - 返回成功：记 `attemptDeadline = now + T`（不超过 `requestDeadline`），`generation` 加 1，进 `Inflight`，向时间轮登记新的 `Attempt` 条目（旧条目靠代次失效）。

时间轮到期处理：

- 取出条目时先比对 `generation`，与请求当前值不符则直接丢弃（惰性失效）。
- 类型 `Total`：请求未完成 → 最终 `Timeout`，清理状态，回调。
- 类型 `Attempt` 且 `retryCount < K`：`wire_seq+1`、`retryCount+1`、重算 `attemptDeadline`、`generation` 加 1、重新编码发送。
- 类型 `Attempt` 且 `retryCount >= K`：最终 `Timeout`，清理状态，回调。

收到 ACK：

- `codec.decode` 解析序列号，查 `orders`，命中则完成请求、回调成功。
- 请求状态改为终态，`generation` 加 1，使轮中残留条目失效。
- 遍历 `orders` 删除所有 value 等于该 `requestId` 的项。
- 释放槽位，触发下一轮调度。
- 未命中视为迟到 ACK 丢弃。

`sendOnly()`：分配 `wire_seq` 发出，不记 `orders`、不进 Inflight、不等 ACK。

`cancel()`：从 Pending 或 Inflight 移除，请求状态改为终态、`generation` 加 1，清理 `orders`，回调 `Canceled`。

### 9.4 验证方法

- 发一包、回 ACK，回调恰好 1 次。
- `T = 50ms`、`K = 3`，观察 `wire_seq` 依次 10、11、12、13。
- 完成后再回旧序列号，回调次数不增加。
- 重试次数用尽，回调 `Timeout` 一次，槽位释放，Pending 中的下一包被补入。
- 入队后人为拖延到 `requestDeadline` 之后才轮到出队，验证出队时不发送、直接回调 `Timeout`。
- 排队期间 `requestDeadline` 到期，验证时间轮主动结束请求并回调，不依赖出队。
- 低优先级请求在窗口被长期占用时，验证老化与紧急插队使其最终得到调度；超过总预算则回调 `Timeout`。
- `transport.send()` 返回失败时，验证立即回调 `SendFailed`、不发生重传。
- `sendOnly` 不产生任何回调。
- `cancel` 后不再回调。

### 9.5 验收标准

- 计时从 `request()` 入口开始，排队时间计入调用方预算。
- 重传对调用方透明，成功/超时回调各恰好一次。
- 幂等正确，迟到 ACK 不重复触发。
- 发送失败与超时是不同结果，前者不重传。
- 低优先级请求不被饿死，但也不突破总预算。

---

## 10. 第 8 步：解包与序列号编解码

### 10.1 目标

接入 `DataFramer` 与 `SequenceCodec` 两个钩子，解决粘包半包与序列号解析。

### 10.2 产出文件

```
IoBase/src/IoBase/basetransport.cpp（补充 notifyData）
Io/src/Io/ioloop.cpp（补充 handleData 流程）
```

### 10.3 实现要点

`DataFramer` 通过 `addDataFramer` 单实例注册，`SequenceCodec` 通过 `addSequenceCodec` 单实例注册。

`BaseTransport` 增加：

- `cxx::byte_array m_rxBuffer`
- `framer(const DataFramer *)` 注入点
- `notifyData(data)` 完整实现：
  1. 追加到 `m_rxBuffer`
  2. 超 `maxRxBufferSize` 记录错误并清空
  3. 调 `framer.split(m_rxBuffer, frames, consumed)`
  4. erase 已消费字节
  5. 对每个 frame 调 `handler`

`IoLoop::handleData` 完成：

1. `codec.decode(frame, seq)` 提取序列号
2. 查 `orders` → 完成 / 丢弃 / Push 路由
3. 通知观察者

发送侧：`request/sendOnly` 在 `send` 前对 data 拷贝一份，调 `codec.encode(data, seq)` 填序列号。

### 10.4 验证方法

写测试用的 framer 与 codec：

- 累积发送半包数据，验证解出 0 帧时缓冲区保留，凑齐后解出 1 帧。
- 一次收到 3 个完整包，验证 `split` 解出 3 帧、consumed 正确、缓冲区清空。
- 二进制 codec：写入 4 字节序列号，读出一致。
- JSON codec：写入 `{"seq":10}`，读出 10。
- 发送前 `encode` 后，数据中序列号与 `orders` 记录一致。
- 通过 `addDataFramer` / `addSequenceCodec` 注册，验证走独立钩子入口而非能力表。

### 10.5 验收标准

- 半包、多包处理正确。
- 两种 codec 都能正确编解码。
- 缓冲区不越界、不无限增长。
- 编解码器与分帧器通过各自钩子入口生效。

---

## 11. 第 9 步：心跳能力

### 11.1 目标

建立 IoCapacities 工程，实现心跳能力，支持显式增删目标、在线状态通知、动态批大小。

### 11.2 产出文件

```
IoCapacities/
├── CMakeLists.txt              （静态库）
├── include/IoCapacities/
│   └── heartbeat.h
└── src/IoCapacities/
    └── heartbeat.cpp
```

### 11.3 实现要点

`Heartbeat` 同时实现 `IoCapability` 与 `IoTask`，自带 Iid 与 Version。注册时走两个入口：`addCapability` 让调用方能查询，`addTask` 让核心每拍调用 `tick`。

对外能力方法：

- `enabled(bool)`：默认 false
- `interval(const Duration &)`：默认 30s
- `missLimit(int)`：默认 5
- `addTarget(Id id, const Endpoint &endpoint)` / `removeTarget(Id id)`
- `online(const std::function<void(Id, bool)> &handler)`

内部周期逻辑：

- 时间轮槽数 = `interval / Δ`，动态计算
- `slot = hash(id) % 槽数`
- `batchSize = ceil(活跃数 / 槽数)`
- 每拍逐目标判断 `missed[id]`：`>= missLimit` 回调 `handler(id, false)` 并标离线；否则发心跳并 `missed[id] += 1`
- 收心跳 ACK：`missed[id] = 0`，回调 `handler(id, true)`
- `removeTarget` 只停止心跳，不报离线
- 心跳有独立令牌桶，速率 = 活跃数 / 周期
- 通过 `IoObserver` 订阅 `onSent/onReceived`，数据正常收发也回调在线

### 11.4 验证方法

- 默认关闭时无心跳流量。
- 注册 10 个目标，观察批大小随计算变化；注册 M 个（默认 10000）目标，批大小随之变化。
- 某目标连续 5 拍无 ACK → 回调 `handler(id, false)`；中途应答 → 计数清零、回调 `handler(id, true)`。
- 长任务场景：`removeTarget` 后该目标不再发心跳，且不触发离线回调；`addTarget` 后恢复。
- 数据正常收发时，在线回调被触发。
- 只调 `addCapability` 不调 `addTask` 时，`tick` 不被引擎调用，验证两个入口各司其职。

### 11.5 验收标准

- 默认关闭，显式启用。
- 逐目标判定，非整批。
- 在线状态统一走一个回调出口。
- 心跳不进业务窗口、令牌桶、三张表。
- 能力入口与任务入口分工明确。

---

## 12. 第 10 步：限流与速率统计

### 12.1 目标

实现三层限流与速率统计能力。

### 12.2 产出文件

```
Io/include/Io/tokenbucket.h
IoCapacities/include/IoCapacities/ratestatistic.h
IoCapacities/src/IoCapacities/ratestatistic.cpp
Io/src/Io/ioloop.cpp（补充限流）
```

### 12.3 实现要点

限流三层：

1. 全局窗口 `N`（默认 10），每会话 `max(1, N/activeCount)`，轮询派发
2. 业务令牌桶：按包/字节计数，重传也消耗令牌
3. 心跳令牌桶：独立，速率 = 活跃数 / 周期

Pending 三重有界：包数、字节数、排队年龄任一超限即返回 `Backpressure`；降到 `resumePending` 才恢复。容量按架构文档 7.6 节的 Little's Law 推导，排出速率 `μ = N / RTT`，排队延迟上限 `D` 取最短 `T`，具体容量取 `μ × D`、`maxPendingBytes`、`λ_peak × D_burst` 三者最小值。

出队时检查 `now - enqueueTime > maxQueueDelay` 的包直接判 `Timeout` 且不发送。入队时就把 `requestDeadline` 写入时间轮，超时检测不遍历 Pending 队列，队列大小不影响检测开销。

`RateStatistic` 同时实现 `IoObserver` 与 `IoCapability`。注册时走两个入口：`addObserver` 让核心把事件推送给它，`addCapability` 让调用方能查询统计结果。

- 采集：`onSent/onReceived/onRetried/onTimeout/onBackpressure`
- 查询：每秒收发字节数、包数、重试次数、超时次数、背压次数、Pending 数、Inflight 数

### 12.4 验证方法

- 提交 10000 包，实际发出速率不超过配置上限。
- 5 个目标时每个窗口为 2；1 个目标时窗口为 10。
- 队列满时 `request()` 回调 `Backpressure`，降到低水位后恢复。
- 排队年龄超过 `maxQueueDelay` 的包出队时判 `Timeout` 且未发送。
- 计时从 `request()` 入口起算：人为延迟入队到发送的时间，验证该段延迟计入调用方预算。
- 速率统计：发送 N 包后，`sentPacketsPerSecond` 与预期一致；重试、超时、背压计数正确。

### 12.5 验收标准

- 速率可控，窗口公平，无饥饿。
- 拒绝明确，不静默丢包。
- 统计数值准确。
- 观察入口与能力入口分工明确。

---

## 13. 第 11 步：IoFilters 与 Filter 链

### 13.1 目标

建立 IoFilters 工程，实现通用 Filter，并在 IoLoop 中串接 Filter 链。

### 13.2 产出文件

```
IoFilters/
├── CMakeLists.txt              （静态库）
├── include/IoFilters/
│   ├── tlsfilter.h
│   └── compressfilter.h
└── src/IoFilters/
    ├── tlsfilter.cpp
    └── compressfilter.cpp
Io/src/Io/ioloop.cpp（补充 Filter 调用）
```

### 13.3 实现要点

- `IoFilters` 产出静态库，依赖 Io，不依赖上层模块。
- `TlsFilter` / `CompressFilter` 继承 `IoFilter`，实现 `onSend`/`onReceive`。
- `IoLoop::send` 按注册顺序调每个 filter 的 `onSend`。
- `IoLoop::handleData` 按注册顺序调每个 filter 的 `onReceive`（有状态，必须在 loop 线程）。
- 主工程里：创建 filter 对象 → `addFilter` 注册。

### 13.4 验证方法

- 编译 IoFilters 静态库并被主工程链接。
- 注册 TlsFilter 与 CompressFilter，明文经 `onSend → onReceive` 往返一致。
- 不注册任何 Filter 时，数据原样收发，插件代码零改动。
- 在上层工程写一个专用 Filter，通过 `addFilter` 注册，验证链机制对外部实现同样有效。

### 13.5 验收标准

- Filter 链按序调用，数据往返一致。
- 通用 Filter 内置、专用 Filter 外部注入，两条路径都可用。
- 不修改核心接口。

---

## 14. 验证总表

| 步骤 | 核心验证点 | 独立验证方式 |
| --- | --- | --- |
| 0 | libhv 可用 | WebSocket 最小收发 |
| 1 | 接口可编译 | compile_test + 断言 |
| 2 | 公共基类缓存 | FakeTransport/FakeSet |
| 3 | IoLoop 线程模型 | 多线程 post 不丢 |
| 4 | 钩子注册与能力查询 | 独立容器 + 能力表 |
| 5 | Pluma 加载卸载 | 空插件加载与 id 去重 |
| 6 | WebSocket 收发 | 本地 echo server |
| 7 | 计时起点、准入、调度、重传、幂等 | 排队超时 + 序列号递增 + 迟到 ACK |
| 8 | 粘包半包与编解码 | 半包/多包 + 两种 codec |
| 9 | 心跳与在线通知 | 逐目标判定 + 动态批大小 |
| 10 | 限流与统计 | 速率上限 + 统计数值 |
| 11 | Filter 链 | 往返一致 + 外部注入 |

---

## 15. 执行纪律

1. 每步完成后先执行本步验证，记录结果。
2. 验证通过后暂停，等待确认。
3. 确认后再进入下一步。
4. 不跨步实现，不提前引入后续步骤的功能。
5. 任何一步失败，回到该步重新实现，不带着问题进入下一步。
