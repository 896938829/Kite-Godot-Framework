# Framework — Kite for Godot

GDScript 运行时框架，Godot 4.6。Layer 逻辑树 + Autoload 服务集（EventBus/Singleton/Pool/Timer/FSM/Tween/DataTable/Debug/Profile/Log）。所有业务逻辑跑在 `RefCounted` Layer 子类内，Godot Node 仅作渲染/物理载体。

> **此文件 = 框架专用 AGENTS。** 主项目入口在仓库根 `AGENTS.md`。新增/改动业务代码不需要读本文；仅当扩展框架本身、加新模块、或排查框架行为时按需获取。

---

## Autoloads

注册位置：`godot/project.godot` `[autoload]` 段。命名加前缀避开 Godot 内建类（如 `KiteLog` 非 `Logger`）。

| Name | Script | Purpose |
|---|---|---|
| `KiteLog` | `framework/debug/logger.gd` | Tagged level-filtered logger |
| `EventBus` | `framework/event/event_bus.gd` | Pub/sub by `StringName`（snapshot-safe emit，自动清理死回调） |
| `SingletonRegistry` | `framework/singleton/singleton_registry.gd` | Singleton 生命周期调度 |
| `PoolManager` | `framework/pool/pool_manager.gd` | 多池注册表 |
| `TimerService` | （Singleton，经 Registry）| 全局定时调度 + 三时基桶 |
| `TweenService` | （Singleton，经 Registry）| 全局动画调度 + 三时基桶 |
| `DataTableManager` | `framework/datatable/datatable_manager.gd` | manifest + 懒加载 + 热重载 |
| `DataTableBootstrap` | `generated/datatable/_bootstrap.gd` | codegen 产物，注入 row_factory；必须排在 Manager 之后 |
| `KiteDebug` | `framework/debug/overlay/kite_debug.gd` | hotkey 监听 + DebugGate + 懒加载 overlay |
| `KiteProfileFramePump` | `framework/debug/perf/_internal/frame_pump.gd` | KiteProfile `_process` sweep + 周期 flush |

---

## WHERE TO LOOK

| Task | Location | Notes |
|------|----------|------|
| 新增框架模块 | `framework/<module>/` | autoload 在 `project.godot` 注册 |
| Layer 生命周期 | `framework/core/layer.gd` | 中文注释解释设计 rationale |
| 加测试 | `tests/<module>/test_*.gd` | API 详见 `tests/AGENTS.md`（runner 递归扫；CLI filter / lifecycle hooks / skip-focus / per-test timing / 结果落盘 / 退出码=失败数） |
| 设计决策 | `docs/superpowers/specs/` | 原始设计 spec |
| EventBus 用法 | `framework/event/event_bus.gd` | snapshot-safe emit |
| Singleton 用法 | `framework/singleton/singleton.gd` | `get_instance(Script)` / `destroy_instance(Script)`，headless 本地缓存回退 |
| Object pooling | `framework/pool/` | `ObjectPool`（RefCounted，`_active` Dictionary O(1)）+ `PoolManager`（autoload，`unregister`/`clear_all`） |
| Timer / 延时 | `framework/timer/` | `KiteTimer` 句柄 + `TimerService`；Layer.delay/every 语法糖；三时基（update/physics/realtime） |
| FSM / 状态机 | `framework/fsm/` | `KiteState` 基类 + `KiteStateMachine`；Layer.fsm() 工厂；栈式 push/pop 叠加态（`State.transparent_update` 控制下层是否继续 update）；pause/remove 自动联动 |
| Tween / 动画 | `framework/tween/` | `KiteTween` 句柄 + `TweenService`；`Layer.tween()` 工厂；三时基；段序列（to_float/to_vec2/to_vec3/to_color + delay/call_cb/set_v/then）；`to_xxx_from(getter,...)` 段启动取 from；单段 `repeat(n)` + 整序列 `loop(n)+yoyo()`；Penner 16 缓动（`KiteEasing.Ease`）；setter Callable 失效或绑定 Node `queued_for_deletion` 自动静默 cancel |
| 策划数据表 / DataTable | `framework/datatable/` + `godot/data/` + `generated/datatable/` | CSV → codegen 强类型 `XxxRow` → `DataTableManager.get_table(&"id").row(key)`；显式 `reload(id)` 热重载，emit `table_reloaded` 信号 + `EventBus[&"datatable.reloaded"]`；CSV 约定见 `godot/data/README.md` |
| 运行时调试叠层 / KiteDebug | `framework/debug/overlay/` + `generated/debug/` | autoload `KiteDebug` 监听 `Ctrl+Shift+~`（移动端右上角连点 5）；编辑器/debug 直开，release 走 DebugGate（SHA256 + 盐 + 3 错锁 5 分钟）；子模块全 static API：`DebugHUD.register_metric(...)` / `DebugConsole.register_runtime(...)` / `DebugLayerView.set_root(...)` / `DebugLogPanel.enable()`；指令 CSV → codegen 产 `DebugCmds` 类，事件名 `debug.cmd.*` 走 EventBus；详见 `framework/debug/overlay/README.md` |
| 性能 profile / KiteProfile | `framework/debug/perf/` | autoload `KiteProfileFramePump` 唯一 Node；`KiteProfile` 全 static API：`begin(&"tag")/end(&"tag")` 手动计时 + `LAYER_TRACKING=true` 自动包 Layer 三 tick；周期（每帧/1s/5s/30s/60s）聚合输出 `KiteLog.debug(&"perf", ...)`；`ENABLED` 默认 `OS.is_debug_build()`，release 走 DebugConsole `perf_on` 解锁；嵌套 OK 不同 tag，禁止跨帧；同 tag 重 begin = 上次漏 end，覆盖+WARN；详见 `framework/debug/perf/README.md` |

---

## CODE MAP

| Script | Extends | class_name | Role |
|--------|---------|------------|------|
| `framework/core/layer.gd` | RefCounted | — | Logic tree node (update/late/physics ticks) |
| `framework/core/layer_root.gd` | layer.gd | — | Root layer，owns `_RootNode`（inner class） |
| `framework/debug/logger.gd` | Node | — | Autoload: level+tag filtered logger |
| `framework/event/event_bus.gd` | Node | — | Autoload: pub/sub event bus |
| `framework/pool/object_pool.gd` | RefCounted | ObjectPool | Single-type pool with factory Callable |
| `framework/pool/pool_manager.gd` | Node | — | Autoload: multi-pool registry |
| `framework/singleton/singleton.gd` | RefCounted | Singleton | Base class for singletons |
| `framework/singleton/singleton_registry.gd` | Node | — | Autoload: singleton lifecycle |
| `framework/timer/timer.gd` | RefCounted | KiteTimer | 定时器句柄（cancel/pause/resume） |
| `framework/timer/timer_service.gd` | Singleton | TimerService | 全局调度 + 三时基桶 |
| `framework/fsm/state.gd` | RefCounted | KiteState | 状态基类 + 钩子（enter/exit/update/pause/resume）+ transparent_update |
| `framework/fsm/state_machine.gd` | RefCounted | KiteStateMachine | 注册表 + push/pop 栈 + diff-based 活跃集 + Callable 包装 |
| `framework/tween/easing.gd` | RefCounted | KiteEasing | static 缓动函数集 + Ease enum（LINEAR + SINE/QUAD/CUBIC/QUART/EXPO × IN/OUT/IN_OUT = 16 值） |
| `framework/tween/tween.gd` | RefCounted | KiteTween | 段队列（TO/DELAY/CALL/SET）+ 链式 API + `_tick` 主循环 |
| `framework/tween/tween_service.gd` | Singleton | TweenService | 全局调度器 + 三时基桶 |
| `framework/datatable/csv_parser.gd` | RefCounted | — | 静态 CSV 解析 + 类型转换（int/float/String/StringName/bool/Vector2/3/Color/Array[T]） |
| `framework/datatable/datatable.gd` | RefCounted | — | 单表内存视图：主键索引 + 顺序保持 + row/has/all/filter |
| `framework/datatable/datatable_manager.gd` | Node | — | Autoload `DataTableManager`：manifest + 懒加载 + register_row_factory + reload + table_reloaded 信号 |
| `framework/datatable/codegen.gd` | SceneTree | — | `--script` 入口：读 manifest → 生成 `<id>_row.gd` + `_bootstrap.gd` |
| `generated/datatable/_bootstrap.gd` | Node | — | Autoload `DataTableBootstrap`（产物）：注入 row_factory；必须排在 DataTableManager 之后 |
| `framework/debug/overlay/kite_debug.gd` | Node | — | Autoload `KiteDebug`：hotkey/连点监听 + DebugGate + 懒加载 overlay |
| `framework/debug/overlay/debug_gate.gd` | RefCounted | DebugGate | SHA256 密码门 + 3 错锁 5 分钟 + 持久化 |
| `framework/debug/overlay/debug_overlay.gd` | CanvasLayer | DebugOverlay | layer=128 顶层；持有 HUD 渲染 + UI 入口 |
| `framework/debug/overlay/debug_hud.gd` | RefCounted | DebugHUD | static metric 注册 + tick 节流 + 分组（内置 FPS/MEM/DRAW/OBJ/CLOCK/UPTIME） |
| `framework/debug/overlay/debug_console.gd` | RefCounted | DebugConsole | static 指令解析（CSV + runtime）+ EventBus 派发；Payload=Dictionary |
| `framework/debug/overlay/debug_layer_view.gd` | RefCounted | DebugLayerView | static Layer 树快照 + 帧间 diff |
| `framework/debug/overlay/debug_log_panel.gd` | RefCounted | DebugLogPanel | static KiteLog tail + 级别/tag 二级过滤 |
| `framework/debug/overlay/_internal/cmd_codegen.gd` | SceneTree | — | `--script` 入口：`debug_commands.csv` → `generated/debug/debug_commands.gd` |
| `generated/debug/debug_commands.gd` | RefCounted | DebugCmds | codegen 产物：常量族 `Cmds.XXX` + `META` 字典 |
| `framework/debug/perf/kite_profile.gd` | RefCounted | KiteProfile | 全 static API：begin/end + LAYER_TRACKING + Period + DebugConsole 5 指令订阅 |
| `framework/debug/perf/_internal/stat_bucket.gd` | RefCounted | — | per-key 累加器（count/total/max + samples for P95） |
| `framework/debug/perf/_internal/frame_pump.gd` | Node | — | Autoload `KiteProfileFramePump`：`_process` sweep + 周期 flush |

---

## CONVENTIONS

- **Language**: GDScript only（no C++/C#/GDExtension）
- **Comments**: 中文写设计 rationale，英文写 API 名
- **Autoload naming**: 加前缀避开 Godot 内建（如 `KiteLog` 非 `Logger`）
- **Layer pattern**: 所有游戏逻辑放在 `RefCounted` Layer 子类内，**不**写在 Godot Node 上。Node = "dumb" 渲染/物理载体。
- **WeakRef for parent**: 父子 Layer 链用 `WeakRef`，防 RefCounted 循环
- **`children.duplicate()` during iteration**: 遍历前快照（remove-safe）
- **Autoloads extend Node**: 框架服务（EventBus/PoolManager/SingletonRegistry/KiteLog）= Node autoload；域对象（Layer/ObjectPool/Singleton）= RefCounted
- **Test structure mirrors framework**: `tests/<module>/test_<module>.gd` ↔ `framework/<module>/`
- **Test framework**: 自研 runner + assertion lib，详见 `tests/AGENTS.md`。**Lifecycle hooks** (before_each/after_each/before_all/after_all)、**skip/focus** (`xtest_/ftest_` 前缀)、**CLI filter** (`--suite/--filter/--file`)、**per-test timing**、结果落盘 `user://test_results/<timestamp>.txt`。退出码 = 失败数（CI-ready）
- **Lambda capture caveat**: GDScript lambda 创建时 by value 捕获。前向引用 Callable 用 Array 间接。
- **Timer ownership**: 全局定时 = `Singleton.get_instance(TimerService).delay(...)`；绑 Layer 生命周期 = `layer.delay(...) / layer.every(...)`，Layer remove/pause 自动联动
- **FSM ownership**: Layer 持 = `var fsm = layer.fsm(); fsm.add_state(...); fsm.start(&"id")`，Layer remove/pause 自动联动；独立用 = `KiteStateMachine.new()`（不绑 Layer），需手动 `_tick_update / _destroy`。叠加态语义靠 `State.transparent_update`：`false`（默认）= 栈顶独占，`true` = 透传下层继续 update
- **Tween ownership**: 全局动画 = `Singleton.get_instance(TweenService).tween()...play()`，无 owner 永不被 Layer.remove 联动；绑 Layer 生命周期 = `layer.tween()...play()`，Layer remove/pause 自动联动。setter Callable 失效（`is_valid=false`）或绑 Node `is_queued_for_deletion=true` 自动静默 cancel（双检；同 TimerService sweep 套路）。CALL/SET 段在 yoyo 反向阶段不触发（避免重复副作用）；单段 `repeat(n)` 与整序列 `loop(n)+yoyo()` 各自独立。enum 名 `Ease`（避 Godot 内建 `Curve` 冲突）；默认 ease 参数用裸 `0`（=`Ease.LINEAR`）绕开 Godot 4.6 不能在默认值位置解析 preload-const enum 成员的限制
- **DataTable convention**: CSV 第 1 行 = 列名（StringName），第 2 行 = 类型注解，`#` 起首整行 = 注释。Array/Vector/Color 多分量值用 `|` 分隔（避开 CSV `,`）。改 CSV / 加表后跑 `godot --headless --script res://framework/datatable/codegen.gd`，`generated/datatable/*.gd` 入 git（LSP 跳转 + CI 免跑 codegen）。`class_name` 全局名首次需 `godot --editor --quit` 扫一遍才注册。Row 实例 reload 后**不会原地变更**，业务方收到 `table_reloaded` 后需重 `row(id)` 取新引用
- **KiteDebug convention**: 子模块（DebugHUD/DebugConsole/DebugLayerView/DebugLogPanel）全 `static` API + 静态状态字典，**不**进 SingletonRegistry，**不**继承 Node — 测试可直接调静态函数无 Node 依赖；UI 由 DebugOverlay 拉数据渲染。未激活时只有 `KiteDebug._input` 一处开销。新增指令：编辑 `framework/debug/overlay/debug_commands.csv` → 跑 `godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd` → 提交 `generated/debug/debug_commands.gd`。`DebugConsole.lookup_meta(id)` 命名避开 `Object.get_meta` 重名。`Array[StringName]` 排序用 `sort_custom(func(a,b): return String(a)<String(b))` — 默认 `.sort()` 按 hash 不是字典序。发布版密码门：改 `_internal/pw_hash.gd` 的 `_SALT` + `_STORED_HASH_HEX`；3 错锁 5 分钟，状态存 `user://kite_debug.cfg`
- **KiteProfile convention**: 全 static API + static 状态字典（仿 DebugHUD），**不**进 SingletonRegistry，**不**继承 Node（除 FramePump autoload）。`begin/end` 必须同帧配对；不同 tag 可嵌套；同 tag 重 begin = 上次漏 end 覆盖+WARN；跨帧 begin 由 FramePump `_process` 帧末 sweep 强清+WARN。timing 源用 `Time.get_ticks_usec()`（4.x 已迁离 OS）。release 默认 `ENABLED=false`（`OS.is_debug_build()`），走 DebugConsole `perf_on/off/layer/period/reset` 5 条指令解锁。Layer 三 tick 自动采时 key 用 `<class>.update / .late / .physics`，class name 优先 `get_script().get_global_name()`，回退 script 文件名。状态变更不写日志（enable/disable/reset/set_period），唯一例外配对错误 WARN

---

## ANTI-PATTERNS

- **DO NOT** 把逻辑写进 Node 脚本 — 用 Layer 子类
- **DO NOT** 用 strong ref 从子 Layer 指回父 Layer（泄漏）
- **DO NOT** 给 autoload 取与 Godot 类同名的名字
- **DO NOT** 手改 `.uid` 文件 — Godot 4.6 自动管理
- **DO NOT** 只靠 `is_valid()` 判 Node 回调 — 还要 `is_queued_for_deletion()`（见 EventBus emit）
- **DO NOT** 在 `SingletonRegistry` autoload 存在时调 `Singleton.get_instance()` 期望走本地缓存 — 始终优先 Registry 路径

---

## COMMANDS

```bash
# Run（headless）
godot --headless --path godot --quit-after 5

# Test（递归跑所有 test 文件）
godot --headless --path godot res://tests/run_tests.tscn

# DataTable codegen
godot --headless --script res://framework/datatable/codegen.gd

# DebugCommands codegen
godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd
```

---

## NOTES

- 无 build system — 纯 GDScript，开 `godot/` 进 Godot 4.6 编辑器即可
- 物理引擎 = Jolt，渲染 = GL Compatibility
- 测试框架自实现（无 GUT/GdUnit）：`test_runner.gd` 反射 ftest_/test_/xtest_ 方法，递归扫子目录；详见 `tests/AGENTS.md`
- `.uid` = Godot 4.6 UID 追踪文件，勿手改
- `class_name` 谨慎使用（只 ObjectPool / Singleton / TestHelpers 等少数），避 autoload 循环依赖
- `Singleton.destroy_instance(script)` 同时处理 Registry 与本地缓存路径
- `Singleton._clear_local_cache()` 用于测试 teardown，防 test case 间状态污染
