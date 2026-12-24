# IO 模块详细设计文档

## 目录

1. 文档说明
2. 通用约定
3. 时间轮详细设计
4. 令牌桶详细设计
5. 待发队列调度详细设计
6. 请求引擎详细设计
7. 主循环详细设计
8. 插件基类详细设计
9. 心跳能力详细设计
10. 速率统计详细设计
11. 接收队列详细设计
12. 关键参数推导
13. 边界条件与异常处理
14. 测试要点
15. 传输类别与资源约束域详细设计

---

## 1. 文档说明

### 1.1 本文档解决什么问题

概要设计文档给出了类定义、数据结构和流程图。本文档下沉到函数级：每个函数负责什么、参数怎么校验、算法怎么走、边界情况怎么处理。

### 1.2 与其它文档的分工

| 文档 | 回答的问题 | 本文包含 |
| --- | --- | --- |
| 需求文档 | 做什么 | 不含 |
| 架构设计文档 | 宏观上怎么做 | 不重复 |
| 概要设计文档 | 模块内部怎么组织 | 不重复 |
| **详细设计文档（本文）** | **每个函数怎么实现** | **函数级算法、伪代码、边界处理** |
| 新手开发教程 | 从 0 到 1 怎么写出来 | 面向阅读者组织，代码可运行 |

### 1.3 阅读方式

每个函数按"职责 → 参数 → 返回 → 算法 → 边界"五段展开。算法用伪代码表示，不含具体语法；具体语法遵循《C++编码规范.md》。

---

## 2. 通用约定

### 2.1 时间取值

所有时间比较使用 `steady_clock`。同一时刻的多次比较必须使用同一个 `now` 值，不能在比较之间重新取当前时间——两次取时钟之间存在微小间隔，可能导致"刚判断未超时，下一步就超时"的不一致。

### 2.2 标识生成

| 标识 | 生成方式 | 起始值 |
| --- | --- | --- |
| `requestId` | 原子自增 | 1 |
| `wireSeq` | 原子自增 | 1 |

标识的具体类型由业务决定（见各文档的 `io_def.h`），生成器从 1 开始。跨过类型上限时回绕到 1，并跳过仍在使用的标识。

`request()` 的返回值使用 `std::optional<RequestId>`：入队成功返回有效编号，入队被拒时返回空值。不占用任何一个具体编号作为无效标记，因此不依赖"某个值保留为无效值"的约定。

### 2.3 错误处理

跨模块只返回 `Io::Result`，不抛异常。函数内部的可预期失败通过返回值表达；不可预期的异常（如 `new` 失败）由最外层捕获。

### 2.4 线程约束

| 函数 | 可调用线程 |
| --- | --- |
| `IoLoop::open` / `close` / `request` / `sendOnly` / `cancel` / `onPush` | 任意线程（内部投递任务） |
| `IoLoop::initial` / `run` / `stop` / `cleanup` | 主线程 |
| 钩子注册、能力注册 | `initial` 之后、`run` 之前，或核心线程内 |
| 全部钩子方法 | 核心线程 |
| 能力对象的方法 | 由调用方决定，能力实现需自行保证线程安全 |

---

## 3. 时间轮详细设计

### 3.1 数据结构

```cpp
class TimingWheel
{
public:
    explicit TimingWheel(std::size_t slots, Duration tick);

    void add(const TimerEntry &entry);
    std::vector<TimerEntry> poll(TimePoint now);

private:
    void advance(TimePoint now);

    std::size_t m_slots;
    Duration m_tick;
    TimePoint m_epoch;
    std::size_t m_cursor;
    std::vector<std::vector<TimerEntry>> m_buckets;
};
```

### 3.2 构造函数

**职责**：初始化环形数组与游标。

**算法**：

```
m_slots = slots
m_tick  = tick
m_epoch = 当前时刻
m_cursor = 0
m_buckets.resize(slots)
```

**边界**：`slots` 必须大于 0，否则取 1；`tick` 必须为正，否则取 1ms。

### 3.3 add

**职责**：登记一个定时点。

**参数**：`entry` 待登记的条目。

**算法**：

```
若 entry.deadline <= m_epoch：
    entry.deadline = m_epoch      // 已过期，归入当前格，立即可取
    entry.rounds = 0
否则：
    ticks = ceil((entry.deadline - m_epoch) / m_tick)
    entry.rounds = (ticks - 1) / m_slots
    slot = (m_cursor + ticks) % m_slots
    m_buckets[slot].push_back(entry)
```

**设计要点**：圈数与目标格分开计算。圈数决定"还要转几圈"，目标格决定"这一圈转到哪一格时检查"。

**圈数为什么是 `(ticks - 1) / m_slots` 而不是 `ticks / m_slots`**：圈数表示"到达目标格时，还要再等几圈才真正到期"。

以 4 格、每格 1 拍为例，在第 0 拍登记一个 4 拍后到期的条目，目标格是 `(0 + 4) % 4 = 0`。游标会在第 4 拍第一次到达格 0，此时条目已经到期，应当立即取出。

- 圈数取 `ticks / m_slots = 1`：第 4 拍看到圈数为 1，减去后变 0 并留在原格，要到第 8 拍才取出——整整晚了一圈。
- 圈数取 `(ticks - 1) / m_slots = 0`：第 4 拍看到圈数为 0，立即取出，准点生效。

用 `(ticks - 1) / m_slots` 可以验证三种情形都准点：1 拍到期时圈数为 0，第一拍取出；4 拍到期时圈数为 0，第四拍取出；5 拍到期时圈数为 1，第一拍减为 0 留下，第五拍取出。

**边界**：

| 情况 | 处理 |
| --- | --- |
| 到期时刻已过 | 归入当前格，`rounds = 0`，下一次 `poll` 立即取出 |
| 到期时刻超过一圈 | `rounds > 0`，圈数逐次递减 |
| 到期时刻刚好在圈边界 | `ticks` 恰为 `m_slots` 的整数倍时 `(ticks-1)/m_slots` 仍能让条目准点取出 |

### 3.4 poll

**职责**：推进游标并取出所有已到期的条目。

**参数**：`now` 当前时刻。

**返回**：本拍到期的条目列表。

**算法**：

```
result = []
elapsed = now - m_epoch
若 elapsed < 0: return result
ticks = elapsed / m_tick
若 ticks == 0: return result

// 逐格推进，途经的每一格都要处理
for i in 1..ticks:
    m_cursor = (m_cursor + 1) % m_slots
    slot = m_buckets[m_cursor]
    取出该格中圈数为 0 的条目，加入 result
    该格中圈数大于 0 的条目，圈数减一，留在原格

m_epoch = now
return result
```

**设计要点**：游标每推进一格，就处理该格里的条目一次。条目在自己的格子上第一次被访问时，圈数已按 `(ticks-1)/m_slots` 算好，到期即取出；还没到期的条目留在原格，圈数逐次递减，等圈数归零时取出。

逐格推进（而不是直接跳到目标格）保证时间跳跃时途经的格子全部被处理——被跳过的圈数已经记在条目自身的 `rounds` 上，每经过一格减一次，不会漏掉本该到期的条目。

**边界**：

| 情况 | 处理 |
| --- | --- |
| 某拍时间跳跃很大（进程被挂起） | 逐格推进，途经的格全部处理，条目不会漏 |
| 同一格有多个条目 | 全部取出，按插入顺序 |
| 条目的 `rounds` 减到 0 后仍留在桶中 | 下一圈再次访问该格时取出；该条目此时确实已到期 |

### 3.5 代次机制

**问题**：同一个请求会多次登记时间轮（入队、发出、每次重传），旧条目留在桶中，到期时若照常处理，会对已结束的请求再回调一次。

**方案**：每个请求维护 `generation`，每次登记递增；条目带上登记时的 `generation`。

**比对规则**：

```
entry.generation == context.generation  → 有效，处理
entry.generation != context.generation  → 过期，丢弃
```

**典型场景**：

| 时刻 | 事件 | 轮中条目状态 |
| --- | --- | --- |
| t=0 | 入队，登记 Total 条目，代次 1 | 格 X 有代次 1 的条目 |
| t=5 | 发出，登记 Attempt 条目，代次 2 | 格 X 有代次 1，格 Y 有代次 2 |
| t=40 | 收到应答，状态转终态，代次 3 | 格 X 代次 1，格 Y 代次 2 |
| t=55 | 格 Y 到期，代次 2 ≠ 3 | 丢弃，不重传 |
| t=200 | 格 X 到期，代次 1 ≠ 3 | 丢弃，不回调超时 |

---

## 4. 令牌桶详细设计

### 4.1 数据结构

```cpp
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
```

### 4.2 构造函数

```
m_rate = rate
m_burst = burst
m_tokens = burst          // 初始满桶，允许立即突发
m_lastRefill = 当前时刻
```

**设计要点**：初始满桶，使模块刚启动时可以立即发出一批数据，与"允许短时突发"的目标一致。

### 4.3 refill

**职责**：按经过的时间补充令牌。

**算法**：

```
elapsed = now - m_lastRefill
若 elapsed <= 0: return
generated = elapsed.count() * m_rate / 1000.0
m_tokens = min(m_burst, m_tokens + generated)
m_lastRefill = now
```

**边界**：`rate` 为 0 时不产生令牌，`tryAcquire` 恒返回 false。

### 4.4 tryAcquire

**职责**：尝试消耗令牌。

**参数**：`count` 需要消耗的令牌数，`now` 当前时刻。

**返回**：令牌充足返回 true 并扣除；不足返回 false 且不扣除。

**算法**：

```
refill(now)
若 m_tokens < count:
    return false
m_tokens -= count
return true
```

**设计要点**：不足时不扣除，避免部分扣减导致令牌凭空消失。

**边界**：

| 情况 | 处理 |
| --- | --- |
| `count` 超过桶容量 | 恒返回 false（单个包就超过总配额） |
| `count` 为 0 | 返回 true，不消耗 |

### 4.5 按字节计量

业务令牌桶支持按包或按字节计量。按字节时 `count` 取数据包长度。此时桶容量应换算为字节数，`rate` 为字节/秒。两种计量方式不混用同一桶。

---

## 5. 待发队列调度详细设计

### 5.1 数据结构

```cpp
class PendingQueue
{
public:
    explicit PendingQueue(std::size_t layerCount);

    void push(RequestContext &ctx);
    bool pop(RequestContext &ctx, TimePoint now);
    std::size_t size() const;

private:
    std::size_t pickLayer(TimePoint now) const;

    std::vector<std::vector<RequestContext>> m_layers;
};
```

每层内部按 `requestDeadline` 升序排列，用小顶堆维护。

核心按传输类别各持有一个 `PendingQueue`，`m_pending` 以类别标识为键。同类别的请求共享一个队列，队列内部仍按优先级分层，因此紧急小报文不会被同类别的大批量报文挤出队列。

### 5.2 push

**职责**：把请求放入对应优先级层。

**算法**：

```
layer = clamp(ctx.options.priority, 0, m_layers.size() - 1)
m_layers[layer].push(ctx)      // 按 requestDeadline 插入有序位置
```

**边界**：`priority` 超出范围时钳制到最近的合法层，不报错——优先级是提示性参数，不应导致请求失败。

### 5.3 pickLayer

**职责**：选出本拍应当出队的层。

**算法**：

```
// 第一步：老化提升
for layer from 最低层 to 最高层:
    若该层非空:
        head = 该层队首
        若 now - head.enqueueTime >= agingThreshold:
            把 head 提升到上一层，继续检查新层的队首
        else:
            break

// 第二步：紧急插队
for layer from 最高层 to 最低层:
    若该层非空:
        head = 该层队首
        若 head.requestDeadline - now < urgentMargin:
            return 该层
        break

// 第三步：正常取最高非空层
for layer from 最高层 to 最低层:
    若该层非空:
        return 该层
return 无效层
```

**设计要点**：老化是持续提升——提升后要检查新层的队首，因为新层队首可能等待更久、更该被提升。紧急插队只检查最高非空层的队首，因为只有它才可能是全局最紧急的。

### 5.4 pop

**职责**：取出下一个应当发送的请求。

**算法**：

```
layer = pickLayer(now)
若 layer 无效: return false
ctx = m_layers[layer].front()
m_layers[layer].erase(begin)
return true
```

### 5.5 入队准入

**职责**：在入队前判断请求是否还有希望按时完成，以及类别队列是否还有余量。

**算法**：

```
domain = m_domains[ctx.categoryId]

// 滞回判定：队列满后进入过载态，需回落到恢复水位才重新接受
若 domain.pendingCount >= domain.maxPending:
    domain.overloaded = true
    return 拒绝（Backpressure）
若 domain.overloaded:
    若 domain.pendingCount > domain.resumePending:
        return 拒绝（Backpressure）
    domain.overloaded = false

// 排队时间估算
μ = domain.windowSize / rttAverage             // 所属类别的窗口排出速率
estimatedWait = domain.pendingCount / μ
若 now + estimatedWait >= ctx.requestDeadline:
    return 拒绝（Backpressure）
return 接受
```

**设计要点**：

- 排队时间计入总预算（见 6.3 节），所以排到队也来不及的请求应当在入口拒绝，而不是占用队列空间再超时。
- 滞回避免阈值附近的反复启停：队列达到上限后进入过载态，即使长度降到上限之下，只要还没回落到恢复水位就继续拒绝；回落到恢复水位以下才恢复接收。恢复水位取上限的一半，见 12.2 节。
- 待发计数由域持有，核心在真正入队与出队时分别调用 `onEnqueued()` 与 `onDequeued()` 更新，使配额判定与队列状态同源。

---

## 6. 请求引擎详细设计

### 6.1 职责划分

| 子职责 | 说明 |
| --- | --- |
| 请求创建 | 生成编号、计算两个截止时刻、准入检查、入队 |
| 派发 | 从待发队列取出、编码、发送、登记在途 |
| 应答匹配 | 解析序号、查表、完成请求 |
| 超时处理 | 时间轮条目到期后的重传或终结 |
| 资源回收 | 释放槽位、清理映射表、触发补位 |

### 6.2 请求创建

**输入**：通道编号、数据、请求选项、完成回调。

**算法**：

```
now = 当前时刻
ctx.requestId = 生成请求编号
ctx.id = 通道编号
ctx.options = 请求选项
ctx.handler = 完成回调
ctx.requestDeadline = now + timeout × (maxRetries + 1)
ctx.enqueueTime = now
ctx.state = Pending

// 准入检查（判定过程见 5.5 入队准入）
若 !admitToPending(ctx, now):
    handler(requestId, Result{Status::Backpressure}, {})
    return 空 optional

// 登记入队
写入 m_contexts
推入所属类别的 pending 层
domain.onEnqueued()                          // 待发计数加一
向时间轮登记 Total 条目（deadline = requestDeadline, generation = ++ctx.generation）
return ctx.requestId
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| `timeout` 为 0 | 视为不超时，不参与超时检测 |
| `maxRetries` 为负 | 钳制为 0，即只发一次 |
| 队列已满 | 回调 `Backpressure`，返回空 optional |

### 6.3 两个截止时刻的语义

| 时刻 | 计算 | 作用 |
| --- | --- | --- |
| `requestDeadline` | `入口时刻 + timeout × (maxRetries + 1)` | 总预算，到期即终结请求 |
| `attemptDeadline` | `本次发送时刻 + timeout` | 单次尝试超时，到期触发重传 |

`attemptDeadline` 不超过 `requestDeadline`。总预算包含排队时间、编码加密时间、发送时间、网络往返与对端处理时间。

### 6.4 派发

**触发**：每拍调度，或在途名额释放时。

**算法**：

```
for each [categoryId, queue] in m_pending:
    domain = m_domains[categoryId]
    若 queue 为空: continue
    若 domain 的在途窗口已满: continue      // 快速路径：本轮不取，窗口释放后再取

    ctx = queue.pop(now)
    若未取到: continue
    domain.onDequeued()                       // 待发计数减一

    // 单通道在途上限：防止一个通道独占整类配额
    若该 ctx 所属通道的在途数 >= 单通道在途上限:
        queue.push(ctx)
        domain.onEnqueued()                    // 退回队列，计数加回
        continue

    // 第一次超时检查：总预算与队列等待上限
    若 now >= ctx.requestDeadline:
        终结(ctx, Status::Timeout)
        continue
    若 now - ctx.enqueueTime >= m_config.maxQueueDelay:
        终结(ctx, Status::Timeout)
        continue

    // 准备发送
    ctx.wireSeq = 生成线上序号
    m_orders[ctx.wireSeq] = ctx.requestId
    data = 原始数据副本
    codec.encode(data, ctx.wireSeq)

    // 字节变换
    for filter in m_filters:
        data = filter.onSend(data)

    // 第二次超时检查
    若 now >= ctx.requestDeadline:
        终结(ctx, Status::Timeout)
        continue

    cost = domain.costOf(data)
    若 !domain.tryAcquire(cost, now):
        退回所属类别的待发队列
        domain.onEnqueued()                    // 退回队列，计数加回
        continue

    // 发送
    result = transport(ctx.id).send(data)
    若 result 失败:
        清理 m_orders 中该 wireSeq
        终结(ctx, Status::SendFailed)
        continue

    domain.onSent(cost, now)
    // 登记在途
    ctx.attemptDeadline = min(now + timeout, ctx.requestDeadline)
    ctx.state = Inflight
    写入 m_inflight
    向时间轮登记 Attempt 条目（deadline = ctx.attemptDeadline, generation = ++ctx.generation）
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| 编码失败 | 视为发送失败，回调 `SendFailed` |
| 发送失败 | 不重传，直接回调 `SendFailed`——发送失败是本地错误，不是"发出没回应" |
| 所属类别配额不足 | 本拍不派发，等下一拍；其它传输类别不受影响 |
| 通道未打开 | `send` 返回失败，走 `SendFailed` 分支 |

### 6.5 应答匹配

**输入**：收到的数据。

**算法**：

```
frame = 从接收数据中切出的一帧
若 codec.decode(frame, seq) 失败:
    视为非法帧，丢弃
若 m_orders 中无 seq:
    // 迟到的应答（请求已完成）或非应答报文
    若 m_pushHandler 非空: 调 m_pushHandler(id, frame)
    否则: 丢弃
    return

requestId = m_orders[seq]
ctx = m_contexts[requestId]
ctx.state = Completed
ctx.generation += 1                  // 使轮中旧条目失效
sampleRtt(now - ctx.sendTime)        // 采集一次 RTT 样本
handler(requestId, Result{Status::Ok}, frame)
终结(ctx, Status::Ok)
```

### 6.6 终结请求

**职责**：把请求置于终态并释放资源。

**算法**：

```
ctx.state = 终态
ctx.generation += 1                   // 使轮中所有旧条目失效
从 m_inflight 移除
从 m_contexts 移除
删除 m_orders 中所有 value == ctx.requestId 的项
触发一次派发（补位）
```

**设计要点**：`m_orders` 按 `requestId` 批量删除而非按 `wireSeq` 单条删除——重传会留下多个 `wireSeq` 指向同一请求，必须一次删干净，否则会误匹配。

### 6.7 超时处理

**输入**：时间轮取出的条目。

**算法**：

```
ctx = m_contexts[条目.requestId]
若不存在: return                        // 请求已终结
若条目.generation != ctx.generation: return   // 过期条目，丢弃

若 条目.kind == Total:
    // 总预算到期
    终结(ctx, Status::Timeout)
    return

// 单次尝试到期
若 ctx.retryCount >= ctx.options.maxRetries:
    终结(ctx, Status::Timeout)
    return

// 触发重传
ctx.retryCount += 1
ctx.wireSeq = 生成线上序号
m_orders[ctx.wireSeq] = ctx.requestId
data = 原始数据副本
codec.encode(data, ctx.wireSeq)
for filter in m_filters:
    data = filter.onSend(data)
ctx.attemptDeadline = min(now + timeout, ctx.requestDeadline)
result = transport(ctx.id).send(data)
若 result 失败:
    清理 orders
    终结(ctx, Status::SendFailed)
    return
向时间轮登记 Attempt 条目（generation = ++ctx.generation）
通知观察者 onRetried
```

### 6.8 取消请求

**算法**：

```
若 m_contexts 中无 requestId: return
ctx = m_contexts[requestId]
ctx.generation += 1
终结(ctx, Status::Canceled)
```

### 6.9 只发不收

**算法**：

```
now = 当前时刻
若 sendOnly 令牌不足:
    通知观察者 onBackpressure
    return
消耗 sendOnly 令牌
ctx.wireSeq = 生成线上序号
data = 原始数据副本
codec.encode(data, ctx.wireSeq)
for filter in m_filters:
    data = filter.onSend(data)
transport(id).send(data)
不记 orders，不进 inflight，不进时间轮
```

**边界**：发送失败无回调出口（该场景本就没有回调），仅记录日志。

### 6.10 单通道在途上限

同类别通道共享一套在途窗口。为防止单个通道占满整类配额，统计在途请求中属于该通道的数量，单通道达到上限后本拍不再为它取数据，其余名额留给同类别其它通道。

**算法**：

```
统计 inflight 中属于该通道的数量
若已达单通道上限: 该通道本拍不派发
```

单通道上限由类别资源约束给出，见 15.5 节。

---

## 7. 主循环详细设计

### 7.1 线程启动

**算法**：

```
run():
    m_running = true
    m_thread = std::thread([this]{ loop(); })
```

### 7.2 主循环

**算法**：

```
loop():
    while m_running:
        等待条件变量（带超时，保证每拍能醒一次）
        执行任务队列中的所有任务
        处理到期的定时点
        执行一次调度派发
        执行所有周期任务的 tick
```

**设计要点**：任务处理与定时扫描的顺序固定，保证"先处理外部投递的任务，再处理内部定时"，避免刚投递的请求被同一拍的超时逻辑误判。

### 7.3 任务投递

**算法**：

```
post(task):
    lock(m_mutex)
    m_tasks.push(task)
    unlock(m_mutex)
    m_cond.notify_one()
```

### 7.4 通道的打开与关闭

**open(id, endpoint)**

**职责**：按 `Io::Id` 打开一个通道；首次访问该编号时创建并缓存对应的 `IoTransport`。

**参数**：`id` 通道编号，`endpoint` 连接端点。

**返回**：`Io::Result`，打开失败时携带可区分的失败原因。

**算法**：

```
post 到核心线程执行：
    set = 在 m_transportSets 中查找拥有 id 的传输集合
    若 set 为空: return Result{Status::InvalidArgument}
    transport = set->transport(id)
    若 transport 为空: return Result{Status::InvalidArgument}
    domain = m_domains[set->categoryOf(id)]
    若 domain 为空: return Result{Status::InvalidArgument}
    transport->onData([this, id](const byte_array &data) {
        this->onData(id, data)
    })
    result = transport->open(endpoint)
    若 result 成功:
        初始化该 id 的接收队列与背压状态
    return result
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| 同一 `id` 重复打开 | 返回 `Busy`；已打开通道的状态不变 |
| 端点类型与传输实现不匹配 | `transport->open` 返回 `InvalidArgument`，通道保持未打开 |
| `id` 为 0 或传输对象创建失败 | 返回 `InvalidArgument` |
| 同一上层对象打开多个 `id` | 各 `id` 独立创建 `IoTransport`，互不影响 |

**close(id)**

**职责**：关闭 `id` 对应的通道并释放该通道专属资源。

**算法**：

```
post 到核心线程执行：
    set = 在 m_transportSets 中查找拥有 id 的传输集合
    若 set 为空: return Result{Status::InvalidArgument}
    transport = set->transport(id)
    若 transport 为空: return Result{Status::InvalidArgument}
    result = transport->close()
    清除该 id 的接收队列与背压状态
    清除该 id 的接收数据投递任务标记
    return result
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| 通道未打开 | 返回 `Disconnected` |
| 关闭时该通道仍有在途请求 | 已登记的请求按各自总预算走超时或发送失败路径，不因通道关闭而跳过回调 |
| 关闭一个通道 | 其它 `id` 的 `IoTransport`、接收队列、背压状态与在途请求不受影响 |

### 7.5 接收数据的投递

**算法**：

```
onData(id, data):        // 插件线程调用，闭包捕获了 id
    拷贝 data
    推入 id 对应的接收队列
    若队列字节数 ≥ 队列容量 × defaultRxHighWatermark%:
        调 flowControl.pause(id)
    批量投递任务到核心任务队列
```

**设计要点**：插件线程不解析数据，只拷贝与投递。批量投递而非逐包投递，减少任务数量。注册 `IoTransport::onData(DataHandler)` 时捕获 `id`，使插件线程无需感知通道归属，核心仍按 `Id` 区分数据。

接收队列是**每通道一个**，队列容量取自 `defaultRxQueueBytes`；高低水位取自 `defaultRxHighWatermark` 与 `defaultRxLowWatermark`，按队列容量的**百分比**表示。只对网络类传输有意义；按帧收发的传输不具备"暂停读取回传压力"的链路，其接收约束由所属资源约束域的帧数缓冲上限承担，见 15.3。

### 7.6 接收队列的取出

**算法**：

```
handleData(id):          // 核心线程
    循环直到队列为空或达到单拍处理上限:
        从接收队列取出一条数据
        追加到传输对象的 m_rxBuffer
        若 m_rxBuffer.size() > defaultMaxRxBufferSize:
            清空 m_rxBuffer 并记录错误
        frames = framer.split(m_rxBuffer, frames, consumed)
        擦除已消费字节
        for each frame:
            走应答匹配或推送路径
    若队列字节数 ≤ 队列容量 × defaultRxLowWatermark%:
        调 flowControl.resume(id)
```

高低水位之间留出间隔，避免队列在阈值附近反复暂停与恢复。

### 7.7 停止

**算法**：

```
stop():
    m_running = false
    m_cond.notify_all()
    若线程可 join: join
```

### 7.8 清理

**算法**：

```
cleanup():
    stop()
    清空 m_tasks
    清空 m_contexts / m_orders / m_inflight / m_pending
    清空能力表与钩子容器（只清指针，不销毁对象——对象归调用方所有）
    m_transportSet = nullptr
```

---

## 8. 插件基类详细设计

### 8.1 BaseTransport::onData

**职责**：保存核心提供的接收回调。

**算法**：

```
m_handler = handler
```

### 8.2 BaseTransport::notifyData

**职责**：插件收到数据时调用，把数据送入接收缓冲并解包。

**算法**：

```
m_rxBuffer += data
若 m_rxBuffer.size() > maxRxBufferSize:
    记录错误日志
    清空 m_rxBuffer
    return
若 m_framer 为空: return
frames = []
consumed = m_framer.split(m_rxBuffer, frames, consumed)
若 consumed > 0:
    擦除 m_rxBuffer 前 consumed 字节
for each frame:
    若 m_handler 非空: m_handler(frame)
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| 缓冲超上限 | 记录错误并清空，防止无限增长 |
| 分帧器未注册 | 只缓冲不处理 |
| 解出 0 帧 | 半包，保留缓冲等下次 |
| 解出多帧 | 逐帧回调 |

### 8.3 BaseTransportSet::transport

**职责**：按通道编号取传输对象，不存在则创建。

**算法**：

```
查找 m_transports 中 id
若命中: return 命中的指针
若未命中:
    obj = createTransport(id)
    若 obj 为空: return nullptr
    存入 m_transports
    return obj
```

**边界**：创建失败返回 nullptr，调用方需判空。

### 8.4 派生类的 open / send / close

派生类负责：

| 方法 | 职责 | 失败情形 |
| --- | --- | --- |
| `open` | 建立连接，置 `m_opened = true` | 连接失败、参数非法 |
| `send` | 把字节交给通信库 | 连接未开、缓冲满、传输层错误 |
| `close` | 关闭连接，清 `m_opened` | — |

`send` 必须在 `m_opened` 为 false 时返回失败状态。

---

## 9. 心跳能力详细设计

### 9.1 目标管理

**addTarget**：

```
若 id 已在列表中: 更新其端点
否则: 追加新目标，missed = 0，online = true
```

**removeTarget**：

```
从列表移除该 id
不触发离线回调
```

**设计要点**：移除不触发离线回调——目标在执行长任务时不是掉线。

### 9.2 分批发送

**tick**：

```
若 m_enabled 为 false: return
now = 当前时刻

// 计算槽数与批大小
slots = max(1, m_interval.count() / tickInterval.count())
batchSize = max(1, ceil(m_targets.size() / slots))

// 按槽分组
groups[slots] = 空
for each target:
    groups[hash(id) % slots].push(target)

// 本拍只处理部分槽
当前槽 = hash(当前时刻) % slots
选出本拍要处理的 batchSize 个槽
for each 槽 in 选中:
    for each target in 该槽:
        若 target.missed >= m_missLimit:
            若 target.online:
                target.online = false
                回调 onlineHandler(id, false)
            continue
        // 发送心跳
        若心跳令牌不足: break
        取心跳令牌
        发出心跳包
        target.missed += 1
```

**设计要点**：按槽分组使同一目标的心跳周期稳定，不会因其它目标加入而抖动。

### 9.3 心跳应答的处理

**算法**：

```
收到心跳应答:
    target = 查找 id
    若不存在: return
    target.missed = 0
    若 target.online 为 false:
        target.online = true
        回调 onlineHandler(id, true)
```

### 9.4 数据收发触发的在线状态

数据正常收发也视为在线。实现方式：心跳能力订阅 `IoObserver` 的 `onSent` / `onReceived` 事件，在其中把对应目标的 `missed` 清零。

---

## 10. 速率统计详细设计

### 10.1 采集

```
onSent(id, bytes):
    m_sentPackets += 1
    m_sentBytes += bytes
    通知观察者（若有）

onReceived(id, bytes):
    m_receivedPackets += 1
    m_receivedBytes += bytes

onRetried(id, seq):
    m_retryCount += 1

onTimeout(id, requestId):
    m_timeoutCount += 1

onBackpressure(id):
    m_backpressureCount += 1
```

### 10.2 每秒速率

**算法**：

```
now = 当前时刻
若 now - m_windowStart >= 1 秒:
    m_sentPacketsPerSecond = m_sentPackets
    m_receivedPacketsPerSecond = m_receivedPackets
    m_sentBytesPerSecond = m_sentBytes
    m_receivedBytesPerSecond = m_receivedBytes
    计数器清零
    m_windowStart = now
返回上次统计值
```

**设计要点**：采用固定窗口而非滑动窗口，实现简单、开销小。窗口切换时整体清零再统计。

### 10.3 容量限流

**设计要点**：若按字节计量令牌桶，包长超过桶容量时永远无法发送。因此按字节计量时，桶容量必须大于等于最大允许包长。

---

## 11. 接收队列详细设计

### 11.1 数据结构

```cpp
class ReceiveQueue
{
public:
    explicit ReceiveQueue(std::size_t capacity);

    void push(const cxx::byte_array &data);
    bool pop(cxx::byte_array &data);
    std::size_t bytes() const;
    bool empty() const;

private:
    std::size_t m_capacity;
    std::deque<cxx::byte_array> m_items;
    std::size_t m_bytes;
};
```

接收队列是**每通道一个**，容量取自配置中的通道接收资源默认参数 `defaultRxQueueBytes`。

### 11.2 push

**算法**：

```
m_items.push_back(data)
m_bytes += data.size()
若 m_bytes > m_capacity:
    // 溢出：丢弃最旧的一条
    oldest = m_items.front()
    m_bytes -= oldest.size()
    m_items.pop_front()
```

**设计要点**：丢弃最旧、保留最新。遥测类数据新鲜度比完整性重要。

### 11.3 pop

**算法**：

```
若 m_items 为空: return false
data = m_items.front()
m_items.pop_front()
m_bytes -= data.size()
return true
```

---

## 12. 关键参数推导

### 12.1 RTT 与排出速率

**RTT**（Round-Trip Time，往返时间）指一个包从发出到收到对端应答所经历的时间，类似寄信到收到回信的时长。

**RTT 的获取**：核心在每次请求发出时记录发送时刻，在收到该请求的应答时算出 `应答时刻 - 发送时刻`，作为一次 RTT 采样。核心维护最近若干次采样的滑动平均值作为当前 RTT，样本不足时用 `timeout` 作为初始估计值。采样值只影响排队深度的估算，不影响超时判定。

设某个传输类别的窗口大小为 `N`。窗口里有 `N` 个包在途，每过一个 RTT 完成一轮，因此：

```
μ = N / RTT        排出速率（包/秒）
```

代入 `N = 10`、`RTT = 50ms`：`μ = 10 / 0.05 = 200 包/秒`。

`μ` 是运行期推导量，由所属类别的 `N` 与实测 RTT 共同决定，核心每次做入队准入检查时按所属类别重新计算。

### 12.2 待发队列深度

按 Little's Law：队列中的平均请求数 = 到达率 × 平均等待时间。稳态下到达率等于排出速率。

```
maxPending = μ × D
```

`D` 取总预算 `T × (K + 1)`：调用方从发起请求开始计时，一个请求最多活 `T × (K + 1)`。排队等待不能超过总预算，否则排到队也来不及。

代入 `N = 10`、`RTT = 50ms`、`T = 50ms`、`K = 3`：

```
μ        = 10 / 0.05 = 200 包/秒
D        = 50ms × 4 = 200ms
maxPending = 200 × 0.2 = 40 包
```

`DEFAULT_MAX_PENDING` 取 `N × (K + 1)`，与推导结果一致；`DEFAULT_RESUME_PENDING` 取其一半作为恢复水位，避免队列在阈值附近反复抖动。实际容量还需取包数、字节数、突发吸收三者的最小值。

### 12.3 老化阈值与紧急插队阈值

```
agingThreshold = T / 2
urgentMargin   = max(Δ × 10, T / 5)
```

代入 `T = 50ms`、`Δ = 1ms`：`agingThreshold = 25ms`、`urgentMargin = 10ms`。

老化阈值取单次超时的一半：等待超过半个超时周期还没被调度，说明确实被饿着了。紧急插队阈值取十分之一拍或五分之一个超时，取较大者，保证在 tick 精度与超时尺度上都可感知。

### 12.4 高低水位

```
Q_h = Q × 80%
Q_l = Q × 40%
```

两水位之间留 40% 的间隔，避免在阈值附近反复启停读取。

### 12.5 心跳槽数与批大小

```
slots     = max(1, 心跳周期 / Δ)
batchSize = max(1, ceil(活跃目标数 / slots))
```

代入 `心跳周期 = 30s`、`Δ = 1ms`：`slots = 30000`，即每 30 秒转一圈，每拍发一批。

---

## 13. 边界条件与异常处理

### 13.1 参数边界

| 参数 | 非法值 | 处理 |
| --- | --- | --- |
| `timeout` | 0 | 视为不超时 |
| `timeout` | 负数 | 钳制为 0 |
| `maxRetries` | 负数 | 钳制为 0 |
| `priority` | 超出层数范围 | 钳制到最近合法层 |
| `windowSize` | 0 | 钳制为 1 |
| `maxPending` | 0 | 钳制为 1 |
| `rxHighWatermark` / `rxLowWatermark` | 不在 0~100 之间 | 钳制到该区间 |
| `rxHighWatermark` ≤ `rxLowWatermark` | 低水位高于高水位 | 钳制为高水位的一半 |
| 类别标识 | 为空 | 拒绝该类别声明 |
| 通道编号 | 0 | 返回 `InvalidArgument` |

### 13.2 运行时异常

| 情况 | 处理 |
| --- | --- |
| 传输对象未打开时发送 | `send` 返回失败，回调 `SendFailed` |
| 编码失败 | 视为发送失败，回调 `SendFailed` |
| 解码失败 | 丢弃该帧，不影响其它帧 |
| 接收缓冲超上限 | 记录错误并清空 |
| 令牌不足 | 等待下一拍，不报错 |
| 队列满 | 回调 `Backpressure` |
| 时间轮条目对应请求已消失 | 直接丢弃 |
| 时间轮条目代次不匹配 | 直接丢弃 |
| 插件加载失败 | 记录原因，继续其它插件 |

### 13.3 回调触发次数保证

| 事件 | 回调次数 |
| --- | --- |
| 一次请求 | 恰好一次（成功、超时、取消、发送失败四者之一） |
| 一次发送失败 | 一次 `SendFailed` |
| 一次过载拒绝 | 一次 `Backpressure` |
| 一次超时 | 一次 `Timeout` |

保证手段：请求终结时 `generation` 递增，使时间轮中的所有旧条目失效；`m_orders` 按 `requestId` 批量清理，使迟到应答查不到对应关系。

---

## 14. 测试要点

### 14.1 时间轮

| 用例 | 期望 |
| --- | --- |
| 到期时刻在当前圈内 | 一次 `poll` 后取出 |
| 到期时刻超过一圈 | 圈数递减到 0 后取出 |
| 到期时刻已过 | 立即取出 |
| 时间跳跃超过一圈 | 途经的条目全部取出，无遗漏 |
| 同格多个条目 | 全部取出，顺序正确 |

### 14.2 令牌桶

| 用例 | 期望 |
| --- | --- |
| 初始满桶 | 可立即取满 `burst` 个 |
| 长时间未取 | 令牌不超过 `burst` |
| 取令牌不足 | 返回 false 且不扣除 |
| 速率为 0 | 恒返回 false |

### 14.3 待发调度

| 用例 | 期望 |
| --- | --- |
| 高优先级有请求 | 优先发送高优先级 |
| 同优先级不同截止期 | 截止期早的先发 |
| 低优先级等待超阈值 | 层级提升，能被调度 |
| 队首即将超时 | 无视优先级排到最前 |
| 准入检查不通过 | 回调 `Backpressure`，不入队 |

### 14.4 请求引擎

| 用例 | 期望 |
| --- | --- |
| 正常应答 | 回调一次，状态为成功 |
| 重试次数用尽 | 回调一次超时 |
| 迟到应答 | 查不到映射，被丢弃，无回调 |
| 发送失败 | 回调一次 `SendFailed`，不重传 |
| 排队期间总预算耗尽 | 回调一次超时，不发送 |
| 取消后 | 不再有回调 |
| 出队前已超时 | 不发送，直接回调超时 |

### 14.5 心跳

| 用例 | 期望 |
| --- | --- |
| 默认关闭 | 无心跳流量 |
| 目标连续未应答达阈值 | 回调离线 |
| 中途应答 | 计数清零，回调在线 |
| 移除目标 | 不再发心跳，不触发离线 |

### 14.6 接收背压

| 用例 | 期望 |
| --- | --- |
| 队列达到高水位 | 触发暂停读取 |
| 队列降到低水位 | 触发恢复读取 |
| 队列溢出 | 丢弃最旧，保留最新 |
| 背压机制停用 | 数据走原有直接投递路径 |

### 14.7 多通道

| 用例 | 期望 |
| --- | --- |
| 同一对象打开两个 `Io::Id` | 各自创建独立 `IoTransport`，请求按 `ctx.id` 路由到对应通道 |
| 两个通道同时推送数据 | 推送回调分别携带各自的 `Io::Id`，数据不串扰 |
| 关闭其中一个通道 | 其余通道的收发、背压、在途请求不受影响 |
| 重复打开同一 `Io::Id` | 返回 `Busy`，原通道状态不变 |

### 14.8 传输类别

| 用例 | 期望 |
| --- | --- |
| 同类别两个通道并发发送 | 共享同一窗口与待发队列，总在途不超类别窗口 |
| 不同类别并发发送 | 各类别配额独立，互不挤占 |
| 类别内单通道灌满 | 受单通道在途上限约束，不独占类别配额 |
| 同类别高低优先级混排 | 高优先级先出队，不被低优先级持续推迟 |
| 按帧收发的类别发送 | 按帧扣减配额，按帧间隔 pacing，不套用字节水位 |
| 两插件声明同一类别 | 复用同一域实例，配额共享 |
| 同类别标识的计量方式不一致 | 初始化返回失败 |
| 新增传输方式并声明类别 | 核心不做任何修改，类别账本正常生效 |

---

## 15. 传输类别与资源约束域详细设计

### 15.1 基类 TrafficDomain

**职责**：定义所有类别共有的状态与虚接口，不承载任何与计量方式相关的字段。

**算法**：

```
acquireWindow(size, now):
    若 m_inflight + 1 > m_windowSize: return false
    若 m_pendingCount + 1 > m_maxPending: return false
    return true
```

**接口语义**：

| 方法 | 职责 |
| --- | --- |
| `kind()` | 返回计量方式：字节类或帧类，用于校验同类别标识的一致性 |
| `costOf(data)` | 子类解释 `size` 的含义：字节流域返回字节数，帧域返回 1 |
| `tryAcquire(size, now)` | 判定本类别的窗口与配额是否允许本次发送 |
| `onSent(size, now)` | 计入在途，扣减本类别配额 |
| `onCompleted(size, now)` | 释放在途，归还配额 |
| `onReceive(data, now)` | 按子类机制累计接收量，帧类另检查帧数缓冲上限 |

**共有状态**：

| 成员 | 说明 |
| --- | --- |
| `m_id` | 类别标识 |
| `m_windowSize` | 在途窗口，本类别全部通道共享 |
| `m_inflight` | 当前在途数量 |
| `m_maxPending` | 待发队列上限 |
| `m_pendingCount` | 当前待发数量 |
| `m_resumePending` | 恢复水位，滞回判定用，见 5.5 |
| `m_overloaded` | 过载标志，滞回判定用 |

### 15.2 ByteStreamDomain

**职责**：按字节计量资源的资源约束域，适用于网络类传输（TCP、UDP、WebSocket、ICMP）。

**tryAcquire**：

```
若 !acquireWindow(1, now): return false
若 !m_bucket.tryAcquire(size, now): return false
若 now - m_lastSent < m_pacingInterval: return false
return true
```

**onReceive**：

```
m_rxBytes += data.size()
```

只累计接收字节，供速率统计与观测使用。接收侧的高低水位属于**每通道的接收队列**，不在域内，判断过程见 7.6 接收队列的取出。

**边界**：

| 情况 | 处理 |
| --- | --- |
| 待发字节超过 `m_maxPendingBytes` | 入队拒绝，回调 `Backpressure` |
| 暂停读取 | 由通道接收队列的水位触发，依赖 TCP 接收窗口回传压力；不具备该链路的传输不归入本类 |

### 15.3 FrameDomain

**职责**：按帧计量资源的资源约束域，适用于 CAN、串口、USB 等按帧收发的传输。

**tryAcquire**：

```
若 !acquireWindow(1, now): return false
若 now - m_lastSent < m_frameInterval: return false
return true
```

**onReceive**：

```
若 m_preserveOrder: 按帧序写入缓冲
若缓冲帧数 > m_maxBufferedFrames: 丢弃最旧帧
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| 字节水位 | 本类不定义任何字节水位字段 |
| 暂停读取 | 不具备压力回传链路，本类不采用暂停读取策略 |
| 硬件缓冲暂停与恢复 | 由插件的 `IoFlowControl` 钩子实现 |

### 15.4 类别注册与资源约束创建

**职责**：在 `initial` 阶段按插件声明的类别描述创建资源约束实例，并校验同一类别标识的一致性。

**算法**：

```
for each transportSet in transportSets:
    for each spec in transportSet->domainSpecs():
        found = m_domains.find(spec->m_categoryId)
        若 found 存在:
            若 found->second->kind() != spec 的计量方式:
                return Result{Status::InvalidArgument}
            复用 found->second，不重复创建
        否则:
            domain = createDomain(spec, m_config)      // 按计量方式创建
            若 domain 为空: return Result{Status::InvalidArgument}
            m_domains[spec->m_categoryId] = domain
    for each id in transportSet 支持的编号集合:
        若 m_domains 中无 transportSet->categoryOf(id):
            return Result{Status::InvalidArgument}
return Result{}
```

**createDomain(spec, config)** 按 `DomainSpec` 的实际类型创建对应的资源约束实例，参数取自 spec，未指定的采用 `config` 中的类别资源默认参数：

```
若 spec 为 ByteDomainSpec:
    windowSize    = spec->m_windowSize    ? spec->m_windowSize    : config.defaultWindowSize
    maxPending    = spec->m_maxPending    ? spec->m_maxPending    : config.defaultMaxPending
    resumePending = spec->m_resumePending ? spec->m_resumePending : config.defaultResumePending
    maxPendingBytes = spec->m_maxPendingBytes ? spec->m_maxPendingBytes : config.defaultMaxPendingBytes
    tokenRate     = spec->m_tokenRate     ? spec->m_tokenRate     : config.defaultTokenRate
    tokenBurst    = spec->m_tokenBurst    ? spec->m_tokenBurst    : config.defaultTokenBurst
    pacing        = spec->m_pacingInterval
    return new ByteStreamDomain(categoryId, windowSize, maxPending,
                                 resumePending, tokenRate, tokenBurst,
                                 maxPendingBytes, pacing)

若 spec 为 FrameDomainSpec:
    windowSize = spec->m_windowSize ? spec->m_windowSize : config.defaultWindowSize
    maxPending = spec->m_maxPending ? spec->m_maxPending : config.defaultMaxPending
    resumePending = spec->m_resumePending ? spec->m_resumePending : config.defaultResumePending
    frameInterval = spec->m_frameInterval
    preserveOrder = spec->m_preserveOrder
    maxBufferedFrames = spec->m_maxBufferedFrames
    return new FrameDomain(categoryId, windowSize, maxPending,
                            resumePending, frameInterval, preserveOrder,
                            maxBufferedFrames)
```

同一类别标识由多个插件声明时，核心保留先创建的实例，后续插件复用该实例，从而让同类别通道共享一套配额。计量方式不同的类别标识不予复用，注册失败。

### 15.5 类别内的公平分配

同类别通道共享一套配额，靠两条规则保证不互相饿死：

**规则一：待发队列按优先级分层**。类别队列内部按优先级分层，层内按截止期排序；紧急小报文优先于同类别的大批量报文出队。

**规则二：单通道在途上限**。派发时统计各通道的在途数，单个通道的在途量达到上限后本拍不再为它取数据，其余名额留给其它通道。派发流程见 6.4 节，其中退回队列的分支会同时把待发计数加回。

派发时按类别轮流取队列，任一类别都无法独占核心线程：

```
for each [categoryId, queue] in m_pending:
    dispatch(categoryId, queue, m_domains[categoryId], now)
```
```

### 15.6 与物理出口的关系

模块不识别物理网卡，也不推断通道走哪块网卡。出口由操作系统的路由表按目的地址决定，应用无法可靠预知，多网卡、链路聚合与故障转移都会改变实际出口。

物理网卡与物理总线的带宽分配由操作系统按设备整形承担。模块负责的是类别之间的逻辑隔离与类别内部的公平分配：某一类别的高流量不会耗尽另一类别的配额。
