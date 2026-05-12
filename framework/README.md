# Kite for Godot — 框架使用手册

> 给项目新手开发者看的入门教程 + 模块说明 + 设计 rationale。  
> Agent / 工具视角的密集索引在 [`AGENTS.md`](AGENTS.md)；测试 API 在 [`../tests/AGENTS.md`](../tests/AGENTS.md)。

---

## 目录

1. [概览](#1-概览)
2. [5 分钟 Quick Start](#2-5-分钟-quick-start)
3. [核心概念](#3-核心概念)
4. [模块教程](#4-模块教程)
   - [4.1 Layer — 业务逻辑节点](#41-layer--业务逻辑节点深)
   - [4.2 EventBus — 发布/订阅](#42-eventbus--发布订阅深)
   - [4.3 Singleton — RefCounted 单例](#43-singleton--refcounted-单例深)
   - [4.4 ObjectPool — 对象池](#44-objectpool--对象池深)
   - [4.5 Timer — 定时器](#45-timer--定时器)
   - [4.6 FSM — 状态机](#46-fsm--状态机)
   - [4.7 Tween — 链式动画](#47-tween--链式动画)
   - [4.8 DataTable — 策划数据表](#48-datatable--策划数据表)
   - [4.9 KiteLog — 日志](#49-kitelog--日志)
   - [4.10 KiteDebug — 运行时调试叠层](#410-kitedebug--运行时调试叠层)
   - [4.11 KiteProfile — 性能 profile](#411-kiteprofile--性能-profile)
5. [反模式总览](#5-反模式总览)
6. [命令参考](#6-命令参考)
7. [路线图 / 待办](#7-路线图--待办)
8. [进一步阅读](#8-进一步阅读)

---

## 1. 概览

**Kite** 是一个跑在 Godot 4.6 上的 GDScript 业务框架。核心想法：

- 业务逻辑 **不** 写在 Godot Node 上，而是写在一棵独立的 **逻辑层（Layer）树** 里。Layer 是 `RefCounted`，每个 Layer 配对一个 Godot Node（只负责渲染/物理）。
- 跨模块通信走 **EventBus**（pub/sub）；共享服务走 **Singleton + SingletonRegistry**（统一 tick）；不绑业务的轻全局服务走 **autoload**（如 `KiteLog`、`EventBus`、`PoolManager`）。
- 配套工具：`ObjectPool` / `Timer` / `FSM` / `Tween` / `DataTable` / `KiteDebug` overlay / `KiteProfile`。

### 框架解决什么

- Godot Node `_process` 顺序难控 → 逻辑树自驱，前序/后序明确。
- Node 跨场景生命周期复杂、RefCounted 循环引用易泄漏 → Layer 双树同步释放 + WeakRef 父引用。
- 全局服务散落在 autoload 不易测 → Singleton 走 Registry 支持纯逻辑测试降级。

### 不解决什么

- 不替代渲染/物理：渲染、动画曲线播放、碰撞仍走 Godot Node。
- 不是 ECS：Layer 是 OOP 容器；没有 component / system 解耦。
- 不带网络/序列化层。

### 技术栈

- Godot **4.6** stable
- 物理：**Jolt**
- 渲染：**GL Compatibility**
- 语言：**GDScript only**（无 C#/C++/GDExtension）

---

## 2. 5 分钟 Quick Start

### 2.1 跑测试（验证环境）

```bash
cd godot
godot --headless --path . res://tests/run_tests.tscn
```

退出码 = 失败数；0 表示全过。CLI flags 详见 [`tests/AGENTS.md`](../tests/AGENTS.md)。

### 2.2 跑空项目

```bash
godot --headless --path godot --quit-after 5
```

或在 Godot 编辑器里直接打开 `godot/` 目录后 F5。

### 2.3 "Hello Layer"

新建 `godot/game/hello_layer.gd`：

```gdscript
extends "res://framework/core/layer.gd"

func _on_init() -> void:
    KiteLog.info(&"hello", "I'm alive")

func _on_update(delta: float) -> void:
    # 每帧调一次（前序：父先于子）
    pass

func _on_destroy() -> void:
    KiteLog.info(&"hello", "goodbye")
```

挂到 `LayerRoot` 下：编辑 `godot/main.gd` 的 `_bootstrap`：

```gdscript
const HelloLayer := preload("res://game/hello_layer.gd")

func _bootstrap() -> void:
    HelloLayer.new(root)   # root = LayerRoot；构造时自动挂入父
```

跑 `godot --path godot` 即可看到日志。

---

## 3. 核心概念

### 3.1 双树架构

```
LayerRoot (RefCounted)              SceneTree (Godot)
   └── PlayerLayer                     └── _RootNode (Node)
        └── BulletLayer                     └── PlayerNode (Sprite2D, ...)
                                                  └── BulletNode (Area2D, ...)
```

- 每个 Layer 持 `node: Node` 引用一个 Godot 节点（构造时若不传则自动 `Node.new()`）；父 Layer 的 node 会 `add_child` 子 Layer 的 node，两棵树同步。
- 业务字段、状态、tick 逻辑全部写在 Layer 子类里；Node 只挂 Sprite/Collider/AnimationPlayer 等渲染物理组件。
- 父引用是 **WeakRef**（`_parent_ref`），子引用是强引用（`children: Array`），构成树形 ownership，没有循环引用。

### 3.2 Autoload 一览

注册位置：[`godot/project.godot`](../project.godot) `[autoload]` 段。命名加 `Kite` 前缀避开 Godot 内建类。

| 名字 | 类型 | 作用 |
|---|---|---|
| `KiteLog` | Node | tag/level 过滤日志 |
| `EventBus` | Node | 发布/订阅 |
| `SingletonRegistry` | Node | Singleton 生命周期 + 统一 tick |
| `PoolManager` | Node | 多池注册中心 |
| `DataTableManager` | Node | CSV 数据表 manifest + 懒加载 |
| `DataTableBootstrap` | Node | codegen 产物；注入 row_factory（**必须排在 DataTableManager 之后**） |
| `KiteDebug` | Node | 调试 overlay hotkey 入口 |
| `KiteProfileFramePump` | Node | KiteProfile sweep + 周期 flush |

### 3.3 每帧 tick 顺序

由 [`LayerRoot._RootNode`](core/layer_root.gd) 在 Godot `_process / _physics_process` 里驱动：

```
普通帧 (_process):
  SingletonRegistry.tick_update(d)   # 所有 Singleton._on_update
  LayerRoot._tick_update(d)          # 前序：父 → 子（_on_update）
                                     #   Layer.fsm 也在此阶段 tick
  SingletonRegistry.tick_late(d)     # 所有 Singleton._on_late_update
  LayerRoot._tick_late(d)            # 后序：子 → 父（_on_late_update）

物理帧 (_physics_process):
  SingletonRegistry.tick_physics(d)
  LayerRoot._tick_physics(d)         # 前序，_on_physics_update
```

**为什么 Singleton 先、Layer 后**：单例提供全局服务（TimerService 推进、TweenService 推进），应早于业务逻辑读取它们的结果。

---

## 4. 模块教程

### 4.1 Layer — 业务逻辑节点（深）

源码：[`framework/core/layer.gd`](core/layer.gd)、[`framework/core/layer_root.gd`](core/layer_root.gd)

#### 生命周期钩子

```gdscript
extends "res://framework/core/layer.gd"

func _on_init() -> void: pass                         # 首次 tick 前一次（不是构造期）
func _on_update(delta: float) -> void: pass           # 每帧前序
func _on_late_update(delta: float) -> void: pass      # 每帧后序
func _on_physics_update(delta: float) -> void: pass   # 物理帧前序
func _on_destroy() -> void: pass                      # remove 时一次
```

**为什么 `_on_init` 延迟到首次 tick 而不是 `_init`**：Godot `_init` 调用时父类字段还未全部初始化，子类访问继承字段会拿到默认值；推迟到首 tick 保证全字段就绪。

#### 构造 + 嵌套

```gdscript
const Enemy := preload("res://game/enemy_layer.gd")
const Bullet := preload("res://game/bullet_layer.gd")

func _on_init() -> void:
    var enemy := Enemy.new(self)       # 第一个参数 = parent；自动挂入 children
    var bullet := Bullet.new(enemy)    # 嵌套
    # 自定义 Node（如 Sprite2D）：第二个参数传现成 Node
    var sprite := Sprite2D.new()
    sprite.texture = preload("res://...png")
    var fx := Enemy.new(self, sprite)
```

#### pause / remove

```gdscript
enemy.pause()        # 整子树停 tick；绑定的 Timer/FSM/Tween 自动 owner_paused
enemy.resume()       # 恢复；子层若自己也 paused=true，则保留其暂停主张
enemy.remove()       # 销毁自己 + 整子树；Timer/FSM/Tween 自动 cancel；Node queue_free
```

`remove` 是幂等的；多次调用无副作用。

#### 语法糖：Timer / FSM / Tween 绑定 Layer

```gdscript
# Timer：Layer remove/pause 时自动联动
delay(1.0, func(): print("1秒后"))
every(0.5, func(): print("每0.5秒"), 4)   # count=4 触发4次后死

# FSM：返回的 KiteStateMachine 自动接入 Layer
var fsm := fsm()
fsm.add_state_callable(&"idle", func(): pass, func(d): pass)
fsm.start(&"idle")

# Tween：返回的 KiteTween 自动接入
tween().to_float(node.set_position_x, 0.0, 100.0, 1.0).play()
```

#### 设计 rationale

- **Layer = RefCounted**：不挂场景树，避开 Node `_process` 顺序问题。前序/后序是显式遍历，可预测。
- **WeakRef 父引用**：父子都是 RefCounted，若双向强引用会循环不释放。父 → 子强，子 → 父弱，子层销毁后引用计数自然归零。
- **`children.duplicate()` 迭代**：子 Layer 的 `_on_update` 内可能 `add_child` / `remove`；先快照避免破坏迭代器。
- **Profile keys 预算**：`_init` 末尾算好 `<Class>.update/.late/.physics` StringName，避免每帧反射 class name。

#### 反模式

- ❌ 把游戏逻辑写在 Godot Node 脚本里 → Node 应只负责渲染/物理。
- ❌ 子 Layer 持父 Layer 的强引用 → 用 `get_parent_layer()`。
- ❌ 在 `_init` 里启动 Timer / Tween → 应在 `_on_init`（首 tick 前），此时 SingletonRegistry 已就绪。
- ❌ 不调 `remove`，靠 RefCounted 自动回收 → 子树及配对 Node 不会释放。

---

### 4.2 EventBus — 发布/订阅（深）

源码：[`framework/event/event_bus.gd`](event/event_bus.gd)

#### 基础用法

```gdscript
# 订阅
EventBus.subscribe(&"enemy.died", _on_enemy_died)

# 发布（args 数组按位置传给每个回调）
EventBus.emit(&"enemy.died", [enemy_id, score])

# 取消（同一 cb 重复 subscribe 自动去重）
EventBus.unsubscribe(&"enemy.died", _on_enemy_died)

# 清场（场景切换或测试 teardown）
EventBus.clear(&"enemy.died")
EventBus.clear_all()
```

#### Snapshot-safe emit

`emit` 内部对订阅列表 `.duplicate()` 后再遍历。这意味着：

- 回调中 `subscribe` 新的回调：本次 emit **不** 触发新回调（按订阅时序自然语义）
- 回调中 `unsubscribe` 自己或他人：本次 emit 不受影响（已快照）

#### 死回调自清

回调绑定的对象被释放（`Node.queue_free()` / RefCounted 引用归零）后，`emit` 时检测到 `cb.is_valid() == false` 或 `Node.is_queued_for_deletion() == true`，**自动从订阅表里摘除**，无需业务侧手动 `unsubscribe`。

#### 参数数量检查

debug 构建下，发布时检查 `cb.get_argument_count() == args.size()`；不匹配 `push_error`。release 跳过检查避免反射开销。

#### 设计 rationale

- **StringName 不是 String**：避免每次发布做字符串哈希；编辑器自动 intern。
- **Snapshot 而不是锁**：GDScript 单线程，迭代时改集合只会破坏迭代器而不会数据竞争；快照足够。
- **同帧 `queue_free` 的 Node 检测**：Godot `queue_free` 后同帧 `is_valid` 仍为 true（节点物理回收发生在帧末），单查 `is_valid` 不够，必须再查 `is_queued_for_deletion`。

#### 反模式

- ❌ 用 `String` 而非 `StringName` 当事件 id → 每次哈希。
- ❌ 高频事件（每帧 emit 几万次）→ EventBus 设计目标是低频解耦事件；高频走直接调用或 Singleton 共享数据。
- ❌ 在回调里同步发布同 id 事件 → 不会无限递归（快照里没新回调），但容易写出非预期顺序。

---

### 4.3 Singleton — RefCounted 单例（深）

源码：[`framework/singleton/singleton.gd`](singleton/singleton.gd)、[`framework/singleton/singleton_registry.gd`](singleton/singleton_registry.gd)

#### 基础用法

```gdscript
# 1. 定义
# game/save_system.gd
extends Singleton

var _data: Dictionary = {}

func _on_init() -> void:
    _load()

func _on_update(delta: float) -> void:
    # 每帧自动调；不需要就别 override
    pass

func _on_destroy() -> void:
    _save()

func get_value(key: StringName) -> Variant: return _data.get(key)
func set_value(key: StringName, v: Variant) -> void: _data[key] = v


# 2. 使用（任意位置）
const SaveSystem := preload("res://game/save_system.gd")

var save := Singleton.get_instance(SaveSystem)  # 首次创建并 _on_init；之后总返回同一实例
save.set_value(&"hp", 100)


# 3. 销毁（很少用；通常让 SingletonRegistry 在 _exit_tree 统一清）
Singleton.destroy_instance(SaveSystem)
```

#### Singleton vs autoload

|  | autoload (Node) | Singleton (RefCounted) |
|---|---|---|
| 注册位置 | `project.godot` 写死 | 业务侧按需 `get_instance` |
| 启动开销 | 一启动就 new + add_to_tree | 首次访问才 new |
| tick 来源 | Godot `_process` 各跑各的 | SingletonRegistry 统一驱动 |
| 顺序保证 | 不保证（autoload 顺序仅决定 `_ready`） | tick_update 顺序 = `_live.duplicate()` 插入顺序 |
| 纯逻辑测试 | 必须挂 SceneTree | **支持**：无 SceneTree 时走本地缓存降级 |
| 适合 | 全局服务、不绑业务、Engine 接口必需 | 业务侧领域服务、需要 tick、想测 |

#### 本地缓存降级

无 SceneTree（headless 单测）时，`get_instance` 通过 `_local_cache: Dictionary` 缓存实例，仍保证 process-wide 唯一。但 **不会** 进入 tick 循环（没有 SceneTree 就没 LayerRoot 驱动）。测试里手动 `svc._on_update(d)` 即可。

测试 teardown：

```gdscript
func after_each(_t):
    Singleton._clear_local_cache()
```

#### 设计 rationale

- **RefCounted 而不是 Node**：单例不该被 SceneTree 持，否则切场景要重建；RefCounted 由 Registry 持引用，跨场景不变。
- **方法名 `get_instance` 不是 `_get`**：`Object._get(StringName)` 是 Godot 虚函数，重名会被引擎拦截。
- **`destroy_instance` 同时处理两条路径**：Registry 与本地缓存；保证业务代码不需要知道当前跑在何种环境。

#### 反模式

- ❌ 在 SingletonRegistry 存在时假设 `get_instance` 走本地缓存 → 总是优先 Registry 路径，行为可预测。
- ❌ 把高频热数据放 Singleton 然后每帧 `get_instance` → 缓存到 Layer 字段（`_save_system: SaveSystem = Singleton.get_instance(SaveSystem)`），构造期取一次。

---

### 4.4 ObjectPool — 对象池（深）

源码：[`framework/pool/object_pool.gd`](pool/object_pool.gd)、[`framework/pool/pool_manager.gd`](pool/pool_manager.gd)

#### 场景：子弹池

```gdscript
# 1. 启动时注册池（一次性）
const BulletScene := preload("res://game/bullet.tscn")

func _on_init() -> void:
    PoolManager.register(
        &"bullet",
        func(): return BulletScene.instantiate(),         # factory：池空时造新对象
        func(b: Node): b.reset(),                          # reset：release 时归零状态
        prewarm := 50,                                     # 预热：先造 50 个
        max_size := 200                                    # 空闲上限：超出销毁不回收
    )

# 2. 取
var b: Node = PoolManager.acquire(&"bullet")
b.position = muzzle.position
add_child(b)

# 3. 还
PoolManager.release(&"bullet", b)
```

#### 参数说明

- `factory: Callable`（必填）：池空时构造新对象。
- `reset: Callable`（可选）：`release` 时调一次，把对象状态恢复"出厂设置"。Node 通常 `set_visible(false) + position = ZERO + ...`。
- `prewarm: int`：构造时预创建数量，规避首次大批 acquire 卡顿。
- `max_size: int`：**空闲池**上限（-1 = 无限）。超出时 `release` 不入池，直接释放（Node 走 `queue_free`）。

#### 设计 rationale

- **`_active: Dictionary`**：O(1) 查询是否本池发出（防止外部乱归还）；用 Array 要 O(n) 遍历。
- **`_idle: Array` 后进先出**：`pop_back()` 缓存局部性更好（刚 release 的对象 CPU cache 还热）。
- **Node 用 `queue_free`，RefCounted 不显式释放**：clear 时 `_idle.clear()` 移除最后引用，引用计数归零自然回收。

#### 反模式

- ❌ 把 Node 还回池后还在 add_child 处 → release 后应已 `remove_from_parent`，下次 acquire 由调用方重新挂。
- ❌ 不写 `reset` → 上次的 hp、状态遗留到下次。
- ❌ acquire 来的对象长期不 release → 池失效，并发不够用时退化为 `factory.call()`。

---

### 4.5 Timer — 定时器

源码：[`framework/timer/timer.gd`](timer/timer.gd)、[`framework/timer/timer_service.gd`](timer/timer_service.gd)

#### 全局 vs Layer-owned

```gdscript
# 全局（无 owner；活到 cancel）
var ts := Singleton.get_instance(TimerService)
ts.delay(1.0, func(): print("once"))
ts.every(0.5, func(): print("tick"), 10)   # 触发 10 次后死

# Layer 持有：随 Layer.pause/remove 联动
extends "res://framework/core/layer.gd"

func _on_init() -> void:
    var t := delay(1.0, _on_timeout)
    every(0.5, _on_tick)
    # 取消：t.cancel() / 暂停：t.pause()/t.resume()
```

#### 三时基

```gdscript
const TB := preload("res://framework/timer/timer.gd").TimeBase
delay(1.0, cb, TB.UPDATE)     # 默认；跟 Engine.time_scale
delay(1.0, cb, TB.PHYSICS)    # 物理帧 delta
delay(1.0, cb, TB.REALTIME)   # wall clock，不受 time_scale 影响（UI / 加载动画）
```

#### 重点

- `delay(time<=0, cb)`：下一帧触发；`every` 要求 `time > 0`。
- 双暂停标志：`_user_paused`（业务 `t.pause()`）+ `_owner_paused`（Layer 联动）；OR 关系，互不污染。
- 回调失效（绑定对象被释放 / Node `is_queued_for_deletion`）自动 `_dead = true`，下一帧 sweep 清出。

---

### 4.6 FSM — 状态机

源码：[`framework/fsm/state.gd`](fsm/state.gd)、[`framework/fsm/state_machine.gd`](fsm/state_machine.gd)

#### 基础（Callable 包装）

```gdscript
extends "res://framework/core/layer.gd"

func _on_init() -> void:
    var f := fsm()
    f.add_state_callable(&"idle",
        func(prev, args): KiteLog.info(&"ai", "enter idle"),
        func(d): pass,
        func(next): pass)
    f.add_state_callable(&"chase",
        func(prev, args): KiteLog.info(&"ai", "enter chase"))
    f.start(&"idle")
    # 转移
    f.change_state(&"chase")
    f.change_state(&"idle")
```

#### 完整子类

```gdscript
class IdleState extends KiteState:
    func _on_enter(prev: KiteState, args: Array) -> void: pass
    func _on_update(delta: float) -> void: pass
    func _on_exit(next: KiteState) -> void: pass

f.add_state(&"idle", IdleState.new())
```

#### 栈式叠加态

`push_state(id)` / `pop_state()` 而非 `change_state`：旧栈顶被压下不销毁，恢复时 `_on_resume` 回调。

```gdscript
f.push_state(&"pause_menu")   # 旧栈顶 _on_pause(new); 新状态 _on_enter
f.pop_state()                  # 弹出 _on_exit(new_top); 旧栈顶 _on_resume
```

**transparent_update**：状态.transparent_update = true 时，它在栈顶时下层状态继续 update（半透明 UI、可移动的暂停菜单等用）。

```gdscript
class HUDState extends KiteState:
    func _init():
        transparent_update = true   # 我在栈顶，下层 gameplay 还跑
```

#### 重点

- FSM 由 Layer 持有时（`layer.fsm()`）随 Layer pause/remove 联动；独立 FSM（`KiteStateMachine.new()`）需手动 `_tick_update(d)` / `_destroy()`。
- `change_state = pop + push`，钩子各发一次（含中间态 resume/pause）。

---

### 4.7 Tween — 链式动画

源码：[`framework/tween/tween.gd`](tween/tween.gd)、[`framework/tween/tween_service.gd`](tween/tween_service.gd)、[`framework/tween/easing.gd`](tween/easing.gd)

#### 基础

```gdscript
extends "res://framework/core/layer.gd"

func _on_init() -> void:
    tween()\
        .to_float(node.set_position_x, 0.0, 100.0, 1.0, KiteEasing.Ease.QUAD_OUT)\
        .delay(0.5)\
        .to_color(node.set_modulate, Color.WHITE, Color.RED, 0.3)\
        .then(func(): KiteLog.info(&"fx", "done"))\
        .play()
```

#### 段类型

| API | 段 | 说明 |
|---|---|---|
| `to_float / to_vec2 / to_vec3 / to_color` | TO | 段内 setter(lerp(from,to,eased)) |
| `to_xxx_from(getter, setter, to, dur)` | TO | from 段开始时调 getter 取实时值（如"从当前位置出发"） |
| `delay(t)` | DELAY | 纯等待 |
| `call_cb(cb)` / `then(cb)` | CALL | 进入即调一次（yoyo 反向跳过） |
| `set_v(setter, v)` | SET | 进入即赋值一次 |

#### 修饰器

```gdscript
tween()\
    .to_float(setter, 0, 1, 0.5).repeat(3)\   # 仅最近一段 TO 重播 3 次
    .loop(-1)\                                # 整序列无限循环（-1 / n>=1）
    .yoyo()\                                  # 循环时正反交替
    .base(KiteTween.TimeBase.REALTIME)\       # 切时基（play 前必须）
    .play()
```

#### 缓动

16 条曲线：`KiteEasing.Ease.LINEAR` + `SINE/QUAD/CUBIC/QUART/EXPO` × `IN/OUT/IN_OUT`。所有曲线端点严格 0/1，单调非降（无 BACK/ELASTIC/BOUNCE，方便 yoyo/repeat 推理）。

#### 重点

- `play()` 才注册到 TweenService；构造段不会自动跑。
- setter 失效（Node `queue_free` / Object 释放）自动静默 `cancel()`，不会崩。
- 全局动画用 `Singleton.get_instance(TweenService).tween()`；Layer 联动用 `layer.tween()`。

---

### 4.8 DataTable — 策划数据表

源码：[`framework/datatable/`](datatable/)；CSV 约定详见 [`../data/README.md`](../data/README.md)。

#### 三步工作流

**1. 写 CSV** — `godot/data/equipment.csv`：

```csv
id,name,hp,tags
int,String,int,Array[StringName]
# 注释行
1,木剑,10,weapon|common
2,铁剑,25,weapon|rare
```

**2. 在 manifest 加一项** — `godot/data/datatables.json`：

```json
{
  "tables": [
    { "id": "equipment", "csv": "res://data/equipment.csv", "key": "id", "row_class": "EquipmentRow" }
  ],
  "gen_dir": "res://generated/datatable"
}
```

**3. 跑 codegen**：

```bash
godot --headless --script res://framework/datatable/codegen.gd
```

会生成 `generated/datatable/equipment_row.gd`（强类型 Row 类）+ 更新 `_bootstrap.gd`。**产物入 git**（LSP 跳转 + CI 免跑 codegen）。

`class_name` 全局名首次还需 `godot --editor --quit` 扫一遍才注册。

#### 业务侧用法

```gdscript
var t := DataTableManager.get_table(&"equipment")
var row: EquipmentRow = t.row(1)
print(row.name, row.hp, row.tags)

# 遍历
for r: EquipmentRow in t.all():
    pass

# 热重载
DataTableManager.reload(&"equipment")
# 订阅 reload 事件后必须重新 t.row(id) 取新引用（旧实例不会原地变更）
EventBus.subscribe(&"datatable.reloaded", func(id):
    if id == &"equipment":
        my_cached_row = t.row(1)
)
```

#### 支持类型

`int / float / String / StringName / bool / Vector2 / Vector3 / Color / Array[T]`。多分量值用 `|` 分隔（避开 CSV 的 `,`）。

---

### 4.9 KiteLog — 日志

源码：[`framework/debug/logger.gd`](debug/logger.gd)

```gdscript
KiteLog.debug(&"ai", "thinking...")
KiteLog.info(&"net", "connected")
KiteLog.warn(&"physics", "tunneling detected")
KiteLog.error(&"save", "file corrupted")
```

#### 配置

```gdscript
KiteLog.min_level = KiteLog.Level.INFO      # 屏蔽 DEBUG
KiteLog.tag_filter = PackedStringArray(["ai", "net"])  # 白名单
KiteLog.tag_block = PackedStringArray(["spam"])        # 黑名单（优先级高于白名单）
KiteLog.to_file = true
KiteLog.file_path = "user://log.txt"
```

#### 约定

- **业务/可恢复错误** 用 `KiteLog.error(tag, msg)`
- **编程错误**（参数非法、API 误用）用 `push_error()`

`assert_logged_error(callable, tag, substr)` 测试断言依此约定工作。

#### DebugLogPanel tap

`KiteLog` 内置 `RECENT_LIMIT=500` 环形缓冲 + `log_emitted` 信号，DebugLogPanel 通过它拉历史和订阅新增。Panel 有独立二级过滤，所以 buffer 收的级别比终端输出宽（生产环境 `min_level=ERROR` 时 panel 仍能看 DEBUG）。

---

### 4.10 KiteDebug — 运行时调试叠层

源码：[`framework/debug/overlay/`](debug/overlay/)；详细文档：[`debug/overlay/README.md`](debug/overlay/README.md)

#### 激活

- 桌面：`Ctrl+Shift+~`
- 移动：屏幕右上角连点 5 次
- 编辑器 + debug build：直开（无密码）
- release：SHA256 密码门 + 3 错锁 5 分钟

#### 注册 HUD 指标

```gdscript
DebugHUD.register_metric(&"enemy_count",
    func(): return EnemyMgr.alive_count(),
    {"format": "敌人 %d", "group": &"biz", "refresh_hz": 2.0})
```

#### 注册指令

CSV 路线（持久指令，入 git）：

1. 编辑 `framework/debug/overlay/debug_commands.csv`
2. 跑 `godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd`
3. 业务订阅：`EventBus.subscribe(DebugCmds.SPAWN, _on_spawn)`

运行时路线（session 内）：

```gdscript
DebugConsole.register_runtime(&"hp", &"debug.cmd.hp",
    [{"name": "value", "type": TYPE_INT, "required": true}], "改血量")
```

#### Layer 树查看器

```gdscript
# 在 main.gd 创建 LayerRoot 之后
DebugLayerView.set_root(root)
```

---

### 4.11 KiteProfile — 性能 profile

源码：[`framework/debug/perf/`](debug/perf/)；详细文档：[`debug/perf/README.md`](debug/perf/README.md)

```gdscript
KiteProfile.enable()
KiteProfile.set_layer_tracking(true)    # Layer 三 tick 自动采（key = <Class>.update/.late/.physics）
KiteProfile.set_period(KiteProfile.Period.PER_1S)

# 手动标定
KiteProfile.begin(&"ai_step")
do_heavy_work()
KiteProfile.end(&"ai_step")
```

输出到 `KiteLog.debug(&"perf", ...)`：

```
[perf 1s] EnemyLayer.update count=60 total=12000us avg=200us max=350us p95=330us
```

#### 约束

- 主线程使用（框架全主线程，无锁）。
- `begin/end` 必须同帧配对；跨帧 begin 帧末 sweep 强清 + WARN。
- 不同 tag 可嵌套；同 tag 重 begin = 上次漏 end，覆盖 + WARN。
- release 默认关（`ENABLED = OS.is_debug_build()`）；QA 走 DebugConsole `perf_on` 解锁。

---

## 5. 反模式总览

| ❌ 反模式 | ✅ 正确做法 |
|---|---|
| 把游戏逻辑写在 Node 脚本 | 写在 Layer 子类 |
| 子 Layer 强引用父 Layer | 用 `get_parent_layer()`（WeakRef 已就位） |
| autoload 命名与 Godot 类同名（`Logger`、`Tween`） | 加 `Kite` 前缀 |
| 手改 `.uid` 文件 | Godot 4.6 自动管理 |
| 只 `cb.is_valid()` 检查 Node 回调 | 还要 `is_queued_for_deletion()`（同帧 queue_free 同样要拦） |
| 在 SingletonRegistry 存在时假设走本地缓存 | 总走 Registry 路径 |
| 每帧 `Singleton.get_instance(X)` | Layer 构造期缓存到字段 |
| 池里的 Node 不写 reset | 在 reset 里归零状态 |
| EventBus 当高频每帧广播总线 | 高频用直接调用或 Singleton 共享数据 |
| `class_name` 大量用 | 仅少数稳定类（ObjectPool/Singleton/TestHelpers/KiteState/...）；避免 autoload 循环依赖 |
| 把 lambda 写入 autoload 长期持有（捕获测试 self） | 测试 `after_all` 里清掉（避免 SIGSEGV） |

---

## 6. 命令参考

```bash
# 启动（headless 烟雾测试）
godot --headless --path godot --quit-after 5

# 跑全部测试
godot --headless --path godot res://tests/run_tests.tscn

# 跑单个 suite
godot --headless --path godot res://tests/run_tests.tscn -- --suite=pool

# DataTable codegen
godot --headless --script res://framework/datatable/codegen.gd

# DebugCommands codegen
godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd

# class_name 全局名注册（codegen 新增类后跑一次）
godot --editor --quit --path godot
```

测试 CLI 完整 flag 列表见 [`tests/AGENTS.md`](../tests/AGENTS.md)。

---

## 7. 路线图 / 待办

模块清单与状态。✔ = 已实现（章节 4 内有教程）；☐ = 待办。

### 已完成（高优先）

- ✔ **Timer** — Layer tick 内递减、一次性 / 重复 / 取消、暂停感知、UPDATE/PHYSICS/REALTIME 三时基（4.5）
- ✔ **FSM** — enter/update/exit + push/pop 状态栈 + `transparent_update` 叠加态（4.6）
- ✔ **DataTable** — CSV + manifest + codegen Row 类 + 热重载 + 强类型访问（4.8）
- ✔ **Tween** — 链式段、暂停感知、setter 失效静默、loop/yoyo/repeat、三时基（4.7）
- ✔ **KiteDebug overlay** — FPS/内存 HUD、DebugConsole、DebugLayerView、密码门 + 锁定（4.10）
- ✔ **KiteProfile** — begin/end + Layer 三 tick 自动采、周期 flush（avg/max/p95）、DebugConsole 控制（4.11）

### 待办（中优先）

- ☐ **ResourceLoader / 异步预加载** — `load_threaded_request` 封装；队列化、进度回调、缓存策略；防大场景切换卡帧
- ☐ **ScreenManager / UI 屏幕栈** — push/pop 屏幕、模态对话框阻断输入、焦点管理、与 Layer.pause 集成（打开 UI 自动暂停游戏层）
- ☐ **场景管理 / 过渡** — 异步加载进度、过渡动画、场景栈（push overlay / pop back）、切换时 PoolManager / EventBus 自动清理；替代裸 `get_tree().change_scene_to_packed()`
- ☐ **Save / Load** — `Saveable` 接口（serialize/deserialize）+ 注册表统一收集；推荐 protobuf 管理 schema
- ☐ **InputBuffer / 输入抽象** — 输入缓冲（格斗/平台跳）、上下文切换（UI 态自动屏蔽 gameplay）、组合键检测；超出 Godot `InputMap` 能力
- ☐ **AudioManager** — SFX 池化播放（避免 50 个 `AudioStreamPlayer`）、BGM crossfade、音量分组（music/sfx/voice）、Layer 暂停时 mute
- ☐ **Camera / 镜头管理** — 跟随、震屏、缩放、镜头切换插值

### 待办（低优先）

- ☐ **Command / 行为队列** — 回合制、RTS、需要 undo/replay 的游戏
- ☐ **网络同步层** — 多人游戏需要；单机跳过
- ☐ **本地化扩展** — Godot 内建 `tr()` 够简单需求用；复杂场景（多语言资源、运行时切换、占位符）再扩

---

## 8. 进一步阅读

- **Agent 视角速查**：[`AGENTS.md`](AGENTS.md)（Autoloads 表 / CODE MAP / CONVENTIONS / ANTI-PATTERNS）
- **测试 API**：[`../tests/AGENTS.md`](../tests/AGENTS.md)
- **DataTable CSV 约定**：[`../data/README.md`](../data/README.md)
- **KiteDebug overlay 细节**：[`debug/overlay/README.md`](debug/overlay/README.md)
- **KiteProfile 细节**：[`debug/perf/README.md`](debug/perf/README.md)
