# IO 模块详细设计文档

## 目录

1. 文档说明
2. 通用约定
3. 时间轮详细设计
4. 类别参数表详细设计
5. 待发队列详细设计
6. 请求引擎详细设计
7. 主循环详细设计
8. 插件基类详细设计
9. 在线状态能力详细设计
10. 速率统计详细设计
11. 接收缓冲详细设计
12. 分类参数取值依据
13. 边界条件与异常处理
14. 测试要点
15. 传输类别与容量参数详细设计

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

## 4. 类别参数表详细设计

### 4.1 数据结构

```cpp
struct CategoryQuota
{
    Iid categoryId{};
    int windowSize{0};                    // 在途窗口大小，本类别全部通道共享
    std::size_t singleChannelInflightLimit{0};  // 单通道在途上限
    std::size_t maxPending{0};            // 待发队列容量（包，短长两个队列之和）
    std::size_t maxRxBufferBytes{0};      // 每通道接收缓冲容量（字节）
    std::size_t lowTierReserve{0};        // 低优先级层保底名额
    std::size_t highTierReserve{0};       // 高优先级层保底名额
    std::size_t maxInflightTotal{0};      // 同时在途总量上限
    CategoryQueues pending;               // 短长两个优先队列，见 5.1 节
    std::size_t lowTierInflight{0};       // 低优先级层在途数
    std::size_t highTierInflight{0};      // 高优先级层在途数
};

class CategoryTable
{
public:
    explicit CategoryTable(const IoConfig &config);

    const CategoryQuota &quota(const Iid &categoryId) const;
    void registerCategory(const Iid &categoryId, std::size_t maxPending,
                          std::size_t maxRxBufferBytes);

    // 名额计算：见 6.4 节
    std::size_t availableLow(const Iid &categoryId) const;
    std::size_t availableHigh(const Iid &categoryId) const;
    std::size_t inflightTotal(const Iid &categoryId) const;

    // 单通道上限判断
    bool canSend(const Iid &categoryId, Id channelId) const;

    // 在途计数：发出时加一，请求终结时减一
    void onSent(const Iid &categoryId, Id channelId, PriorityTier tier);
    void onCompleted(const Iid &categoryId, Id channelId, PriorityTier tier);

private:
    std::map<Iid, CategoryQuota> m_quotas;
};
```

### 4.2 容量取值

核心按类别标识建立同构参数条目，容量取自 `IoConfig` 的具名变量：

| 类别 | `maxPending` | `windowSize` | `maxRxBufferBytes` |
| --- | --- | --- | --- |
| 网络类 | 1024 | 10 | 65536 |
| CAN 类 | 1024 | 10 | 8192 |
| 串口类 | 512 | 10 | 16384 |
| USB 类 | 512 | 10 | 16384 |

单包上限按传输方式由插件通过 `IoTransportSet::maxPacketBytes(Id)` 声明，核心入口校验：TCP/WebSocket 65536 B、UDP/ICMP 1200 B、经典 CAN 8 B、CAN FD 64 B、串口 1024 B、USB 4096 B。

**设计要点**：所有类别使用同一套规则，不区分计量方式，也不维护速率桶、字节水位与滞回状态；若要调整容量，只需修改 `io_def.h` 中对应的 `DEFAULT_*` 变量。接收缓冲容量不得小于该传输方式的单包上限，初始化时校验。

### 4.3 保底名额与总量上限的推导

```
lowTierReserve   = round(windowSize × lowTierReserveRatio)  // 默认 round(10 × 0.4) = 4
highTierReserve  = windowSize - lowTierReserve              // 默认 6
maxInflightTotal = windowSize + lowTierReserve             // 默认 14
```

`lowTierReserveRatio` 是低优先级层的保底比例，默认 0.4，取值可配置。低优先级层的保底小一些，因为这类请求数量少、单个占用时间短；高优先级层需要更多名额才能跑满带宽，因此其保底取 `N - R = 6`。

`maxInflightTotal` 比窗口大一个保底量，是为"高优先级层先占满窗口、低优先级请求随后到达"准备的：低优先级请求用保底名额发出时，链路上最多多出 `lowTierReserve` 个包，上界有界。

---

## 5. 待发队列详细设计

### 5.1 数据结构

每个传输类别维护两个优先队列，分别存放低优先级层与高优先级层的请求：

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
    std::size_t capacity(PriorityTier tier) const;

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

核心按传输类别各持有一个 `CategoryQueues`，`m_pending` 以类别标识为键。两个队列的容量按保底比例拆分：

```
lowCapacity  = round(maxPending × lowTierReserveRatio)
highCapacity = maxPending - lowCapacity
longCapacity  = maxPending - shortCapacity
```

代入网络类：`maxPending = 1024`，`shortCapacity = 410`，`longCapacity = 614`。

### 5.2 排序键

排序键是业务优先级与总预算截止时刻的组合：

- **业务优先级**：`options.priority`，数值越小越优先，由调用方在提交时指定，默认 `DEFAULT_PRIORITY = 10`。它解决同类请求之间的先后问题，例如紧急指令排在普通查询之前。
- **总预算截止时刻**：`requestDeadline`，优先级相同时先截止的先发。它保证同一优先级内不会有人被无限期推迟。

因为是两个键的组合，出队顺序在同类内完全确定，不需要额外的排序规则。

### 5.3 push

**职责**：按优先级层入队；该层队列已满则拒绝。

**算法**：

```
若 ctx.tier == PriorityTier::Low:
    若 m_lowQueue.size() >= m_lowCapacity: return false
    m_lowQueue.push(ctx)
否则:
    若 m_highQueue.size() >= m_highCapacity: return false
    m_highQueue.push(ctx)
return true
```

**设计要点**：满则丢弃新包。请求-应答场景由调用方将 `false` 转为 `Backpressure` 回调；只发不收场景直接丢弃。

### 5.4 pop

**职责**：从指定优先级层的队列取出堆顶请求。

**算法**：

```
若 tier == PriorityTier::Low:
    若 m_lowQueue.empty(): return false
    ctx = m_lowQueue.top()
    m_lowQueue.pop()
    return true
否则:
    若 m_highQueue.empty(): return false
    ctx = m_highQueue.top()
    m_highQueue.pop()
    return true
```

**作废请求的处理**：请求被取消时把 `state` 置为 `Canceled`，不从中途删除。出队时若取出的请求状态为 `Canceled`，直接丢弃并继续取下一个。堆不支持 O(1) 的任意删除，用作废标记避免退化成线性扫描。

### 5.5 入队准入

**职责**：校验单包长度、取业务指定的优先级层并尝试入队。

**算法**：

```
set = 在 m_transportSets 中查找拥有 ctx.id 的传输集合
limit = set->maxPacketBytes(ctx.id)
若 ctx.data.size() > limit:
    return 拒绝（Backpressure）

ctx.tier = ctx.options.tier          // 由业务层指定，默认低优先级层

queues = m_pending[set->categoryOf(ctx.id)]
若 !queues.push(ctx):
    return 拒绝（Backpressure）
return 接受
```

**设计要点**：准入条件只有三条——单包不超限、优先级层由业务给出、该层队列未满。核心不依据超时长短代为判定优先级：优先级高低是业务判断，固件升级、批量传输这类请求由业务层显式标为高优先级层。不做排队时间估算，也不维护过载态与恢复水位；派发时若请求已超总预算，直接终结，见 6.4 节。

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
ctx.state = Pending

// 准入检查（判定过程见 5.4 入队准入）
若 !admitToPending(ctx, now):
    handler(requestId, Result{Status::Backpressure}, {})
    return 空 optional

// 登记入队
写入 m_contexts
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
for each [categoryId, queues] in m_pending:
    quota = m_categories.quota(categoryId)

    // 名额计算：统计本类别两个优先级层的在途数与排队数
    lowInUse   = 本类别在途中低优先级层的数量
    highInUse  = 本类别在途中高优先级层的数量
    lowQueued  = queues.pending(Low)
    highQueued = queues.pending(High)

    lowAvailable  = max(0, quota.lowTierReserve - lowInUse)
                  + max(0, (windowSize - quota.lowTierReserve) - highInUse - highQueued)
    highAvailable = max(0, quota.highTierReserve - highInUse)
                  + max(0, quota.lowTierReserve - lowInUse - lowQueued)

    // 总量约束
    若 shortInUse + longInUse >= quota.maxInflightTotal:
        shortAvailable = 0
        longAvailable = 0

    // 派发顺序：先高优先级队列，后低优先级队列
    for tier in [High, Low]:
        available = (tier == High) ? highAvailable : lowAvailable
        while available > 0:
            ctx = queues.peek(tier)                 // 只看不取
            若未取到: break
            若 ctx.state == Canceled:                // 作废请求，出队丢弃
                queues.pop(tier, ctx)
                continue
            若 ctx.awaitsReply 且 ctx.requestDeadline <= now:   // 已超总预算
                queues.pop(tier, ctx)
                终结(ctx, Status::Timeout)
                continue
            若 该 ctx 所属通道的在途数 >= m_config.singleChannelInflightLimit:
                break                               // 本拍不再为该通道取数
            queues.pop(tier, ctx)
            发送单个请求(ctx)                        // 见下方算法
            若 tier == High:
                highAvailable -= 1
                highInUse += 1
            否则:
                lowAvailable -= 1
                lowInUse += 1
            若 lowInUse + highInUse >= quota.maxInflightTotal:
                break
```

**发送单个请求**：

```
data = 原始数据副本
ctx.wireSeq = 生成线上序号          // 每次发送都有唯一序号
若 ctx.awaitsReply:
    m_orders[ctx.wireSeq] = ctx.requestId     // 只有等待应答的才登记映射
codec.encode(data, ctx.wireSeq)

for filter in m_filters:
    data = filter.onSend(data)

// 第二次超时检查：编码与加密消耗的时间也算进总预算
若 ctx.awaitsReply 且 now >= ctx.requestDeadline:
    清理 m_orders 中该 wireSeq
    终结(ctx, Status::Timeout)
    return

result = transport(ctx.id).send(data)
若 result 失败:
    若 ctx.awaitsReply:
        清理 m_orders 中该 wireSeq
        终结(ctx, Status::SendFailed)
    否则:
        记录日志                    // 只发不收没有回调出口
    return

若 ctx.awaitsReply 为 false:
    return                          // 不记 orders，不占名额，不进时间轮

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
| 所属类别名额不足 | 本拍不派发，等名额释放；其它传输类别不受影响 |
| 同时在途达到总量上限 | 两类都暂停发送，等在途减少 |
| 取出的是已取消的请求 | 直接丢弃，继续取下一个 |
| 堆顶请求所属通道已达单通道上限 | 本拍不再为该通道取数，其余名额留给同类别其它通道 |
| 通道未打开 | `send` 返回失败，走 `SendFailed` 分支 |
| 排队期间总预算耗尽 | 出队时不发送，直接回调 `Timeout` |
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
handler(requestId, Result{Status::Ok}, frame)
终结(ctx, Status::Ok)
```

### 6.6 终结请求

**职责**：把请求置于终态并释放资源。

**算法**：

```
wasInflight = (ctx.state == Inflight)
ctx.state = 终态
ctx.generation += 1                   // 使轮中所有旧条目失效
若 wasInflight:
    归还所属类别的在途名额（按优先级层分别计数）
从 m_inflight 移除
从 m_contexts 移除
删除 m_orders 中所有 value == ctx.requestId 的项
触发一次派发（补位）
```

**设计要点**：`m_orders` 按 `requestId` 批量删除而非按 `wireSeq` 单条删除——重传会留下多个 `wireSeq` 指向同一请求，必须一次删干净，否则会误匹配。归还名额只针对真正处于在途状态的请求：发送前就失败的请求从未占用名额，不能多减一次，否则计数会越减越大。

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
set = 在 m_transportSets 中查找拥有 id 的传输集合
若 data.size() > set->maxPacketBytes(id):
    通知观察者 onBackpressure
    return
ctx.tier = ctx.options.tier            // 与请求-应答同一规则：由业务层指定
ctx.awaitsReply = false           // 不等应答，不判超时，不占名额
ctx.requestId = 生成唯一编号        // 便于取出原始数据时按编号索引
queues = m_pending[set->categoryOf(id)]
若 !queues.push(ctx):
    通知观察者 onBackpressure
    return
```

只发不收的数据进入所属类别对应优先级层的待发队列，由派发流程统一取出并发送；`awaitsReply` 为 `false`，因此不记 `orders`，不占在途名额，不进 `inflight`，不进时间轮，派发时也不判总预算。队列满时静默丢弃。

**为什么只发不收也要排队**：排队意味着它与业务数据共享同一个有界的入口，业务拥塞时不会被这类数据无限堆积。真正需要"立即发出"的场景用直发通道，见 6.11 节。

**边界**：发送失败无回调出口（该场景本就没有回调），仅记录日志。

### 6.10 单通道在途上限

同类别通道共享一套在途名额。为防止单个通道占满整类名额，统计在途请求中属于该通道的数量，单通道达到上限后本拍不再为它取数据，其余名额留给同类别其它通道。

**算法**：

```
统计 inflight 中属于该通道的数量
若已达单通道上限: 该通道本拍不派发
```

单通道上限由配置给出，默认取在途窗口的一半。

### 6.11 直发

**职责**：不排队地发送一个数据包，供保活探针、订阅握手等低频报文使用。

**算法**：

```
post 到核心线程执行：
    set = 在 m_transportSets 中查找拥有 id 的传输集合
    若 set 为空: return Result{Status::InvalidArgument}
    若 data.size() > set->maxPacketBytes(id):
        return Result{Status::Backpressure}
    transport = set->transport(id)
    若 transport 为空: return Result{Status::InvalidArgument}

    // 每通道频率上限
    counter = m_directCounters[id]
    若 m_config.directSendMaxPerSecond > 0:
        若 now - counter.windowStart >= 1 秒:
            counter.windowStart = now
            counter.count = 0
        若 counter.count >= m_config.directSendMaxPerSecond:
            通知观察者 onBackpressure(id)
            return Result{Status::Backpressure}
        counter.count += 1

    result = transport->send(data)
    若 result 失败: return result
    return Result{}
```

**设计要点**：直发不进入待发队列、不占用在途名额、不等待应答，因此业务拥塞时探活报文仍能发出；底层写入失败即丢弃，不重传、不排队。频率上限按固定窗口计数，窗口起点为当前秒；上限配置为 0 表示不限制。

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
    categoryId = set->categoryOf(id)
    quota = m_categories.quota(categoryId)
    若 quota 为空: return Result{Status::InvalidArgument}
    若 quota.maxRxBufferBytes < set->maxPacketBytes(id):
        return Result{Status::InvalidArgument}
    transport->onData([this, id](const byte_array &data) {
        this->onData(id, data)
    })
    result = transport->open(endpoint)
    若 result 成功:
        初始化该 id 的 ReceiveBuffer（容量 = quota.maxRxBufferBytes）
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
    清除该 id 的接收缓冲与接收数据投递任务标记
    return result
```

**边界**：

| 情况 | 处理 |
| --- | --- |
| 通道未打开 | 返回 `Disconnected` |
| 关闭时该通道仍有在途请求 | 已登记的请求按各自总预算走超时或发送失败路径，不因通道关闭而跳过回调 |
| 关闭一个通道 | 其它 `id` 的 `IoTransport`、接收缓冲与在途请求不受影响 |

### 7.5 接收数据的投递

**算法**：

```
onData(id, data):        // 插件线程调用，闭包捕获了 id
    拷贝 data
    缓冲 = id 对应的 ReceiveBuffer
    若 !缓冲.append(data):
        调 flowControl.onOverload(id)
        return                    // 丢弃本次到达的数据
    批量投递任务到核心任务队列
```

**设计要点**：插件线程不解析数据，只拷贝与投递。批量投递而非逐包投递，减少任务数量。注册 `IoTransport::onData(DataHandler)` 时捕获 `id`，使插件线程无需感知通道归属，核心仍按 `Id` 区分数据。

接收缓冲是**每个 `IoTransport` 一个**，容量取自所属类别的 `maxRxBufferBytes`；所有类别采用同样的满则丢弃规则，不区分字节流与按帧收发，也没有高低水位与暂停读取。

### 7.6 接收缓冲的取出

**算法**：

```
handleData(id):          // 核心线程
    循环直到待处理数据为空或达到单拍处理上限:
        从 id 对应的接收缓冲取出已追加的数据
        追加到传输对象的 m_rxBuffer
        frames = framer.split(m_rxBuffer, frames, consumed)
        擦除已消费字节
        for each frame:
            走应答匹配或推送路径
```

`m_rxBuffer` 只保存尚未切出完整帧的半包，其长度上界由单包上限决定；完整帧切出后立即交由后续流程处理。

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
    m_transportSets.clear()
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

## 9. 在线状态能力详细设计

在线状态能力属于上层业务，实现放在 `IoCapacities` 工程中，核心不内置任何探活代码。本章说明它的内部算法与参数推导。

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

### 9.2 参数推导

探活只有两个业务输入：发送周期与判离线次数。其余时间参数由一个函数统一推导，避免周期变更后各处参数失配。

```cpp
Io::HeartbeatTiming Io::deriveHeartbeatTiming(const Duration interval, const int missLimit)
{
    HeartbeatTiming timing{};

    const auto upper{std::max<std::int64_t>(
        1, std::min<std::int64_t>(
            HEARTBEAT_TIMEOUT_MAX.count(),
            interval.count() - HEARTBEAT_TICK.count()))};
    const auto lower{std::min<std::int64_t>(
        HEARTBEAT_TIMEOUT_MIN.count(), upper)};
    const auto raw{static_cast<std::int64_t>(
        interval.count() * HEARTBEAT_TIMEOUT_RATIO)};
    timing.timeout = Duration{std::clamp<std::int64_t>(raw, lower, upper)};

    timing.tolerance = interval * std::max(1, missLimit);

    const auto perSecond{1000 / std::max<std::int64_t>(interval.count(), 1)};
    timing.directSendLimit = static_cast<int>(
        std::max<std::int64_t>(1, perSecond * 2));

    return timing;
}
```

| 输出 | 推导方式 | 作用 |
| --- | --- | --- |
| `timeout` | `0.6 × 周期`，限幅在 200 ms ~ 3000 ms，且严格小于周期 | 判定单次探针的应答是否有效 |
| `tolerance` | `周期 × 判离线次数` | 判定多久没有存活证据算掉线 |
| `directSendLimit` | `2 × 每秒基准次数`，基准为 `1000 / 周期` | 限制本通道的直发速率 |

三条约束的由来：

- 超时必须小于周期，否则本次探针还没判失败，下一次已经发出，同一目标会出现多次在途，漏答计数随之错位；
- 超时必须大于典型往返时延与对端处理时间，否则健康设备被误记漏答，因此取 200 ms 为下限；
- 周期调大时单次判定不无限拉长，因此取 3000 ms 为上限。

直发上限取基准速率的两倍：一倍余量留给抖动（探针刚发出、紧接一次重发），再高即为异常流量。代入默认周期 1000 ms、判离线 3 次：`timeout = 600 ms`、`tolerance = 3000 ms`、`directSendLimit = 2`。

### 9.3 探活策略

策略只负责产生存活证据，判定与通知由能力统一承担。

```cpp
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
```

策略只对**一个目标**发起一次探活；证据由策略通过 `reportEvidence` 交回能力，能力据此清零漏答计数。

三种内置策略：

| 策略 | probe 的动作 | 证据来源 |
| --- | --- | --- |
| 请求-应答式 | 调用 `sendDirect` 发送探针 | 收到该通道的应答数据 |
| 订阅推送式 | 不发送，`start` 时订阅一次 | 服务端定时推送的数据 |
| 周期扫描式 | 发起查询或设备枚举 | 查询成功返回结果 |

策略自身也要遵守直发上限：每次发送前检查本通道本秒的直发次数，达到上限则跳过本次发送，并把该目标记为一次漏答。

### 9.4 分批发送

**tick**：

```
now = 当前时刻

// 槽分组在目标列表变化时预建，不在每拍重建
当前槽 = hash(当前时刻) % slots
for each 目标下标 in groups[当前槽]:
    target = m_targets[目标下标]
    若 target.missed >= m_missLimit:
        若 target.online:
            target.online = false
            回调 onlineHandler(id, false)
        continue
    m_probe->probe(target.id, now)      // 由策略完成本次探活
    target.lastSendTime = now
    target.missed += 1
```

**设计要点**：按槽分组使同一目标的探活周期稳定，不会因其它目标加入而抖动。默认周期 1000 ms、`Δ = 1 ms` 时 `slots = 1000`，一万台目标每拍处理 10 个。

分组必须在目标列表变化时预建。若每拍遍历全部目标重新分组，一万目标每秒要遍历一千万次，开销不可接受；预建后每拍只处理当前槽的约 10 个目标。

分组中保存的是**目标下标**而不是目标副本：副本会让分组里的漏答计数与目标列表脱节，计数永远清不掉。

### 9.5 存活证据的处理

**算法**：

```
收到存活证据（应答、推送或扫描结果）:
    target = 查找 id
    若不存在: return
    target.missed = 0
    若 target.online 为 false:
        target.online = true
        回调 onlineHandler(id, true)
```

正常业务数据收发同样作为存活证据：能力订阅 `IoObserver` 的 `onSent` 与 `onReceived` 事件，在其中清零对应目标的 `missed`。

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

### 10.3 容量约束

**设计要点**：接收缓冲容量必须大于等于该传输方式的单包上限，否则一个合法的最大包也无法完整接收；超过单包上限的提交在入口即被拒绝，不进入队列。

---

## 11. 接收缓冲详细设计

### 11.1 数据结构

```cpp
class ReceiveBuffer
{
public:
    explicit ReceiveBuffer(std::size_t capacity);

    bool append(const cxx::byte_array &data);
    void consume(std::size_t bytes);
    std::size_t size() const;

private:
    std::size_t m_capacity;
    cxx::byte_array m_buffer;
    std::size_t m_pendingBytes;
};
```

接收缓冲是**每个 `IoTransport` 一个**，容量取自所属类别的 `maxRxBufferBytes`；通道打开时校验其不小于该传输方式的单包上限。

### 11.2 append

**算法**：

```
若 m_pendingBytes + data.size() > m_capacity:
    return false                      // 满则丢弃本次到达的数据
m_buffer.append(data)
m_pendingBytes += data.size()
return true
```

**设计要点**：丢弃新到达的数据，保持已接收数据不被覆盖。所有类别采用同一规则，不设高低水位，也不暂停读取。

### 11.3 consume

**算法**：

```
consume(bytes):
    m_buffer.erase 前 bytes 字节
    m_pendingBytes = max(0, m_pendingBytes - bytes)
```

核心线程取出数据并完成分帧后调用，释放已消费字节占用的空间。

---

## 12. 分类参数取值依据

所有容量与上限均集中定义在 `io_def.h` 的 `DEFAULT_*` 变量中，可按现场实测调整。取值分两类来源：行业标准或主流中间件默认值，以及按物理约束与工程公式推导的折中值。

### 12.1 单包上限 `L`

| 传输方式 | 值 | 来源 |
| --- | --- | --- |
| TCP / WebSocket | 65536 B | OPC UA Part 6 默认分块 65535 B；TCP 按 MSS 1460 自行分段，不发生 IP 分片 |
| UDP / ICMP | 1200 B | 以太网 MTU 1500 − IPv4 头 20 − UDP 头 8 = 1472 B，留隧道/VLAN 余量取 1200 B（与 QUIC 一致） |
| 经典 CAN / CAN FD | 8 B / 64 B | ISO 11898 CAN 2.0B / CAN FD 帧载荷硬上限 |
| 串口 | 1024 B | 工程推导：115200 bps 下约 89 ms，控制大帧造成的队头阻塞可控 |
| USB | 4096 B | 工程推导：USB 高速批量端点 512 B × 8 事务 |

UDP 若超过 1472 B 会触发 IP 分片，任一分片丢失即导致整个数据报作废，因此必须以 1200 B 为上限。超过单包上限的业务数据由调用方分片后提交。

### 12.2 在途窗口 `N` 与待发队列 `P_c`

在途窗口统一取 `DEFAULT_WINDOW_SIZE = 10`。按带宽时延积估算填满管道所需窗口：

```
W_needed = ceil(BDP / L),   BDP = 带宽 × RTT
```

100 Mbps、RTT 50 ms 时 `BDP ≈ 625 KB`，配合 64 KB 的 TCP 单包上限，`W_needed = 10`，与默认值一致；若单包上限降至 1500 B，所需窗口会升到 417，因此 64 KB 分块与小窗口是配套设计。同时 10 个名额远大于单通道的常规并发请求数。

待发队列容量按内存上界 `P_c × L` 与突发吸收 `P_c ≥ 峰值包率 × 吸收时长` 取折中：网络类 1024 包（同 EMQX `max_mqueue_len` 1000、ZeroMQ HWM 1000）、CAN 类 1024 包、串口类 512 包、USB 类 512 包。各类别最坏待发内存分别为 64 MB、64 KB、512 KB、2 MB。

### 12.3 接收缓冲 `B`

统一约束为 `B ≥ max(L, 峰值字节率 × 抖动容忍秒数, k × L)`，其中 `k` 为期望容纳的最大帧数，属工程选择：

| 类别 | 值 | 来源 |
| --- | --- | --- |
| 网络类 | 65536 B | 行业默认（OPC UA 65535 B、Kafka 64 KB、HTTP/2 初始流窗口 64 KB），且等于 TCP 单包上限 |
| CAN 类 | 8192 B | 工程折中：128 个 CAN FD 最大帧 / 1024 个经典 CAN 最大帧 |
| 串口类 | 16384 B | 工程折中：16 个 1024 B 最大帧；Linux `N_TTY_BUF_SIZE` 为 4096 B |
| USB 类 | 16384 B | 工程折中：4 个 4096 B 最大消息 |

### 12.4 探活槽数与批大小

```
slots     = max(1, 探活周期 / Δ)
batchSize = max(1, ceil(活跃目标数 / slots))
```

代入默认周期 1000 ms、`Δ = 1 ms`、活跃目标数 10000：`slots = 1000`，`batchSize = 10`，即每拍发送 10 个探针，合计 10000 个/秒。槽分组在目标列表变化时预建，每拍只处理当前槽。

### 12.5 优先级层由业务指定

优先级层不是由核心推导出来的，而是调用方在提交时指定的，默认低优先级层。

理由：优先级高低是业务判断。固件升级、批量传输希望尽快跑满带宽，普通控制命令不希望被它们拖住——这两件事与请求超时多长没有必然关系。若核心按总预算长短替业务决定优先级，业务想调整顺序就得改核心代码，业务的意图也被埋进了底层。

因此核心只做三件事：把请求放进业务指定的那一层队列、按层分配名额、按层排队派发。

### 12.6 保底比例

保底比例 `DEFAULT_LOW_TIER_RESERVE_RATIO = 0.4` 决定低优先级层的保底名额 `R = round(N × ρ)`，默认 4 个。取值依据：

- 低优先级请求数量少、单个占用时间短，4 个名额已足够覆盖同一对象的并发控制命令；
- 高优先级请求需要更多名额才能跑满带宽，因此高优先级层保底取 `N - R = 6`；
- 两个方向的保底互相防止饿死：低优先级层靠保底不被高优先级层挤掉，高优先级层靠保底不被低优先级层占满窗口；
- 比例 0.4 使两层都不至于完全饿死；取值范围 0.3 ~ 0.5 都可用，可按现场实测调整。

同时在途总量上限 `N + R = 14`：高优先级层占满 10 个名额后，低优先级的控制命令仍能用保底名额立即发出，代价是链路上最多多 4 个包。

保底名额是"至少可用的名额数"，不是从窗口里预先划出的固定位置：窗口由两层共享，谁有排队需求谁先使用；对方没有排队需求时，空闲名额可以被本层借用。

### 12.7 直发频率上限

`DEFAULT_DIRECT_SEND_MAX_PER_SECOND = 2` 是每通道每秒的直发次数上限，等于探活基准速率（每秒一次）的两倍。取值依据：

- 协议层对自发报文普遍按小倍数放行，QUIC 的反放大限制取已收字节的 3 倍，2 倍属于同一量级的安全余量；
- 通用保活周期远大于 1 秒（MQTT Keep Alive 默认 60 秒、Linux TCP keepalive 默认 2 小时），1 秒一次的探活已属高频，上限不宜再宽松；
- 量级校验：2 次/秒 × 约 100 B ≈ 200 B/秒/通道，一万通道合计约 2 MB/s，占 100 Mbps 链路的 0.16%。

上限的作用是兜底：上层实现出现死循环或重试风暴时，最坏也只有 2 包/秒/通道冲击传输层。

---

## 13. 边界条件与异常处理

### 13.1 参数边界

| 参数 | 非法值 | 处理 |
| --- | --- | --- |
| `timeout` | 0 | 视为不超时 |
| `timeout` | 负数 | 钳制为 0 |
| `maxRetries` | 负数 | 钳制为 0 |
| `windowSize` | 0 | 钳制为 1 |
| `maxPending` | 0 | 钳制为 1 |
| `singleChannelInflightLimit` | 0 | 钳制为 1 |
| 单包上限 | 0 | 拒绝该传输方式声明 |
| `priority` | 负数 | 钳制为 0 |
| 类别标识 | 为空 | 拒绝该类别声明 |
| 通道编号 | 0 | 返回 `InvalidArgument` |
| `lowTierReserveRatio` | 不在 0~1 之间 | 钳制到该区间 |
| 探活周期 | ≤ `Δ` | 钳制为 `Δ` |

### 13.2 运行时异常

| 情况 | 处理 |
| --- | --- |
| 传输对象未打开时发送 | `send` 返回失败，回调 `SendFailed` |
| 编码失败 | 视为发送失败，回调 `SendFailed` |
| 解码失败 | 丢弃该帧，不影响其它帧 |
| 接收缓冲满 | 丢弃本次到达的数据，调 `onOverload(id)` |
| 单包超过上限 | 拒绝提交，请求回调 `Backpressure` |
| 待发队列满 | 请求回调 `Backpressure`，只发不收静默丢弃 |
| 直发超过每通道频率上限 | 丢弃本次直发，回调 `onBackpressure(id)`，返回 `Backpressure` |
| 同时在途达到总量上限 | 两类都暂停发送，等在途减少 |
| 时间轮条目对应请求已消失 | 直接丢弃 |
| 时间轮条目代次不匹配 | 直接丢弃 |
| 插件加载失败 | 记录原因，继续其它插件 |

### 13.3 回调触发次数保证

| 事件 | 回调次数 |
| --- | --- |
| 一次请求 | 恰好一次（成功、超时、取消、发送失败、过载拒绝五者之一） |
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

### 14.2 类别参数表

| 用例 | 期望 |
| --- | --- |
| 按类别查询容量 | 返回对应类别的待发容量与接收缓冲容量 |
| 接收缓冲小于单包上限 | 通道打开时返回 `InvalidArgument` |
| 调整 `io_def.h` 中的容量变量 | 各类别容量随之变化，核心规则不变 |

### 14.3 待发队列

| 用例 | 期望 |
| --- | --- |
| 同一优先级连续入队 | 先截止的先出队 |
| 业务优先级不同 | 优先级数值小的先出队 |
| 高低两个队列都有请求 | 高优先级队列先派发 |
| 队列未满 | 入队成功，不阻塞调用方 |
| 队列已满 | 请求回调 `Backpressure`，只发不收静默丢弃 |
| 单包超过上限 | 回调 `Backpressure`，不入队 |
| 请求在排队期间被取消 | 出队时直接丢弃，不发送也不回调 |
| 名额不足 | 数据留在队列，名额释放后立即补入 |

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

### 14.5 优先级层与名额

| 用例 | 期望 |
| --- | --- |
| 未指定层级 | 归入低优先级层 |
| 指定 `PriorityTier::High` | 归入高优先级层，与超时长短无关 |
| 高优先级层占满 10 个名额后到来低优先级请求 | 低优先级层用 4 个保底名额立即发出，总在途不超过 14 |
| 低优先级层有排队需求时高优先级层派发 | 高优先级层退到自己的保底池，最多 6 个在途 |
| 对方无排队需求时 | 本层可占满整个窗口（10 个名额） |
| 同时在途达到 14 | 两层都停止发送 |
| 单通道灌满 | 受单通道在途上限约束，其余名额留给同类别其它通道 |

### 14.6 直发

| 用例 | 期望 |
| --- | --- |
| 直发正常发送 | 不进待发队列，不占在途名额，直接交给传输层 |
| 每秒直发次数达到上限 | 丢弃本次直发，回调 `onBackpressure(id)`，返回 `Backpressure` |
| 业务队列拥塞时直发 | 直发仍然成功发出 |
| 直发写入失败 | 返回失败，不重试、不排队 |

### 14.7 在线状态能力

| 用例 | 期望 |
| --- | --- |
| 默认周期与阈值 | 1000 ms 周期、连续 3 次未获证据回调离线、应答超时 600 ms |
| 业务队列拥塞时探活 | 探活经直发通道发出，不受业务队列影响 |
| 收到存活证据 | 漏答计数清零，回调在线 |
| 连续 3 次没有证据 | 回调离线 |
| 移除目标 | 不再探活，不触发离线 |
| 调整探活周期 | `deriveHeartbeatTiming` 推导出新的超时、容忍窗口与直发上限 |
| 大量目标 | 每拍只处理当前槽的分组，不遍历全部目标 |

### 14.8 接收缓冲

| 用例 | 期望 |
| --- | --- |
| 缓冲未满 | 数据正常追加并投递 |
| 缓冲满 | 丢弃本次到达的数据，触发 `onOverload(id)`，已接收数据不被覆盖 |
| 不同通道独立缓冲 | 一个通道灌满不影响其它通道 |
| 高频上报 | 内存不超上限，核心线程不失响应 |

### 14.9 多通道

| 用例 | 期望 |
| --- | --- |
| 同一对象打开两个 `Io::Id` | 各自创建独立 `IoTransport`，请求按 `ctx.id` 路由到对应通道 |
| 两个通道同时推送数据 | 推送回调分别携带各自的 `Io::Id`，数据不串扰 |
| 关闭其中一个通道 | 其余通道的收发、接收缓冲、在途请求不受影响 |
| 重复打开同一 `Io::Id` | 返回 `Busy`，原通道状态不变 |

### 14.10 传输类别

| 用例 | 期望 |
| --- | --- |
| 同类别两个通道并发发送 | 共享同一窗口与待发队列，总在途不超过窗口与保底之和 |
| 不同类别并发发送 | 各类别配额独立，互不挤占 |
| 类别内单通道灌满 | 受单通道在途上限约束，不独占类别配额 |
| 各类别队列满 | 各自满则丢弃，互不影响 |
| 两插件声明同一类别 | 复用同一队列与参数条目，配额共享 |
| 新增传输方式并声明类别 | 核心不做任何修改，类别容量表正常生效 |

---

## 15. 传输类别与容量参数详细设计

### 15.1 类别注册

**职责**：在 `initial` 阶段按插件声明建立类别容量条目，并校验单包上限与接收缓冲的关系。

**算法**：

```
for each transportSet in transportSets:
    for each id in transportSet 支持的编号集合:
        categoryId = transportSet->categoryOf(id)
        若 categoryId 为空: return Result{Status::InvalidArgument}
        若 m_categories 中无 categoryId:
            按类别名取容量参数（见 4.2 节）：
                maxPending       = 对应类别的 DEFAULT_*_MAX_PENDING
                maxRxBufferBytes = 对应类别的 DEFAULT_*_RX_BUFFER_BYTES
            m_categories.registerCategory(categoryId, maxPending, maxRxBufferBytes)
        若 m_categories.quota(categoryId).maxRxBufferBytes < transportSet->maxPacketBytes(id):
            return Result{Status::InvalidArgument}
return Result{}
```

同一类别标识由多个插件声明时，核心保留先创建的参数条目，后续插件复用该条目，从而使同类别通道共享一套待发队列与在途窗口。核心不区分计量方式，也不校验类别标识的"字节类/帧类"属性。

### 15.2 类别内的公平分配

同类别通道共享一套队列与窗口，靠单通道在途上限避免单一通道独占整类窗口：派发时统计各通道在途数，达到 `singleChannelInflightLimit` 后本拍不再为它取数据，其余名额留给其它通道，流程见 6.4 节。

派发时按类别轮流取队列，任一类别都无法独占核心线程：

```
for each [categoryId, queue] in m_pending:
    dispatch(categoryId, queue, m_categories.quota(categoryId), now)
```

### 15.3 探活与业务队列的隔离

探活报文由上层经直发通道发出，不进入业务类别的待发队列，也不占用在途名额；探活应答走通道接收缓冲，与业务数据同通道混合。因此业务队列满时只丢弃业务数据，探活仍按自己的节奏发出，满足探活与业务流量隔离的要求。

### 15.4 类别内的优先级层

同一类别内部再按调用方指定的优先级层分为高优先级层与低优先级层，各自有待发队列与保底名额。派发时先高优先级队列、后低优先级队列，队列内部按业务优先级与总预算截止时刻排序。名额计算见 4.3 节与 6.4 节。

这样安排的效果是：被标为高优先级的大批量传输不会挡住普通控制命令，控制命令也不必等大批量传输全部结束；两层都不至于被对方完全饿死。核心不参与优先级判断，层级完全由业务给出。

### 15.5 与物理出口的关系

模块不识别物理网卡，也不推断通道走哪块网卡。出口由操作系统的路由表按目的地址决定，应用无法可靠预知，多网卡、链路聚合与故障转移都会改变实际出口。

物理网卡与物理总线的带宽分配由操作系统按设备整形承担。模块负责的是类别之间的逻辑隔离与类别内部的公平分配：某一类别的高流量不会耗尽另一类别的配额。
