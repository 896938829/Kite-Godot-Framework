# Kite 框架 Demo 使用指南

按模块切分的子 demo 套件，覆盖框架全部公共模块。F6 跑 Hub，按钮进入子 demo，ESC 返回 Hub。

## 入口

**`demo/demo_hub.tscn`** —— F6 启动场景。

Hub 在 `_ready` 一次性做：

- `KiteProfile.enable()` + `set_layer_tracking(true)` + 周期 `PER_1S`
- 注册 3 个 `DebugHUD` metric（`demo` 组）：`LAYERS` / `SINGLETONS` / `POOL_ACTIVE`
- 注册 1 条 `DebugConsole` runtime 指令：`demo_spawn_enemy` → `demo.spawn_enemy`

子 demo 切换不影响这些注册，跨场景持续生效。`_exit_tree` 全部 unregister，F6 重跑 Hub 幂等。

## 调试 Overlay

任意子 demo 内按 **Ctrl+Shift+~** 唤出 KiteDebug overlay：

- HUD 一栏 `demo` 组有 LAYERS / SINGLETONS / POOL_ACTIVE 三行
- DebugLayerView 栏显示当前场景 Layer 树
- DebugConsole 可输 `demo_spawn_enemy` 在 FSM 子 demo 内追加 sprite
- DebugLogPanel tag 过滤为 `perf` 看 KiteProfile 输出

## 目录结构

```
demo/
  demo_hub.gd / .tscn         Hub 主菜单
  common/
    sub_demo_base.gd          子 demo 公共脚手架：LayerRoot + ESC 返 Hub + Pause/Resume/Remove 三按钮
  subs/
    demo_<module>.gd / .tscn  子 demo 场景脚本（UI 转发到 Layer）
  layers/
    <module>_demo_layer.gd    子 demo 根 Layer（业务逻辑在此）
    eventbus_subscriber_layer.gd  EventBus 子 demo 用的订阅者 Layer
    demo_save_system.gd       Singleton 演示用业务单例
```

每个 `subs/demo_xxx.gd` `extends SubDemoBase`，只 override `_build_demo()` 构造自己的根 Layer；UI Node 在 `.tscn` 编辑，按钮 `pressed` 信号在 `.tscn` 中绑到 `_on_xxx_pressed` 方法。

## 子 demo

### 1. EventBus —— `demo/subs/demo_eventbus.tscn`

事件名 `demo.eventbus.hello` / `demo.eventbus.tick`。

- **Emit "hello"** —— 触发两个 Subscriber Layer 的回调，hits 各 +1
- **Free Subscriber A** —— `_sub_a.remove()` 后 EventBus 自动清死回调；再 Emit 只 B 涨
- **Emit "tick"** —— 回调内 `subscribe` 新订阅者，snapshot-safe emit 保证当次不触发；下一次 tick 才能命中
- **Reset** —— 全清重建

### 2. Singleton —— `demo/subs/demo_singleton.tscn`

`DemoSaveSystem extends Singleton`；构造期一次 `Singleton.get_instance(_SaveSystem)` 缓存，避免每帧 `get_instance` 反模式。

- **Set / Get** —— k/v 字典；snapshot label 实时刷新
- 切到别处再回来字典仍在（process-wide）
- **Destroy Instance** —— 单例销毁；snapshot 显示 `<destroyed>`；再 Set 重建

### 3. ObjectPool —— `demo/subs/demo_pool.tscn`

`PoolManager.register(&"demo_bullet", factory, reset, 20, 100)`。池内放裸 `Sprite2D` Node（不放 Layer，避免 `Layer.remove()` 与池冲突）；活跃子弹用 Dictionary 管理。

- **Acquire 1 / 10** —— 池里取 Sprite，斜向飞
- 出屏自动 release（`_on_update` 内检测）
- **max_size 拖条** —— `unregister` + 重 `register`；多出的 release 直接 queue_free
- DebugHUD `POOL_ACTIVE` metric 实时反映活跃数

### 4. Timer —— `demo/subs/demo_timer.tscn`

`Layer.delay()` / `Layer.every()` 三时基：`UPDATE` / `PHYSICS` / `REALTIME`。

- **delay 1s** —— 1 秒后日志列表追加 1 行
- **every 0.5s ×8** —— 触发 8 次
- **time_scale 拖条** —— `Engine.time_scale`；UPDATE / PHYSICS 受影响，REALTIME 不变
- **Pause Layer** —— 绑定 timer 全部冻结；Resume 恢复
- 退出本子 demo 自动复位 `time_scale = 1.0`

### 5. FSM —— `demo/subs/demo_fsm.tscn`

`enemy.fsm()` 注册两种 state 形式：

- `idle` —— `add_state_callable` Callable 形式
- `chase` / `attack` / `pause_menu` / `hud_overlay` —— `add_state` 子类形式

按钮：

- **→ chase** —— Sprite 横向跑动
- **→ attack** —— 链一个 tween（scale 抖动）
- **Push PauseMenu** —— `transparent_update=false`（默认），下层 chase 停
- **Push HUD** —— `transparent_update=true`，下层 chase 继续 tick
- **Pop** —— 弹栈，上层 resume

DebugConsole 输 `demo_spawn_enemy` → `demo.spawn_enemy` 事件 → 本层 EventBus 订阅者多挂一个 Sprite。

> 注意：AttackState 用 `WeakRef` 引 Layer，避免 RefCounted 循环引用。

### 6. Tween —— `demo/subs/demo_tween.tscn`

`Layer.tween()` 链式：`to_vec2(set_position).delay(0.2).to_color(set_modulate).then(...).base(...)`。

- **OptionButton ease** —— 16 缓动从 `KiteEasing.Ease` 枚举填
- **CheckBox loop / yoyo** —— 调用 `.loop(-1)` 或 `.yoyo()`
- **OptionButton time_base** —— UPDATE / PHYSICS / REALTIME
- **Play / Cancel** —— `cancel_last()` 走 `KiteTween.cancel()`
- **Pause Layer** —— tween 冻结

### 7. DataTable —— `demo/subs/demo_datatable.tscn`

三表 tab：`equipment` / `monster` / `demo_item`。

- **DemoItem tab** —— 覆盖 CSV parser 全类型：`int / String / StringName / float / bool / Vector2 / Vector3 / Color / Array[StringName] / Array[int]`
- **Filter** —— `t.filter(...)` 取 enabled && tags has rare 的行
- **Reload demo_item** —— `DataTableManager.reload(&"demo_item")` 触发 `datatable.reloaded` 事件，本层订阅后 `_refill_all`；编辑器外改 `data/demo_item.csv` 再点 Reload 即可看到更新

### 8. KiteLog —— `demo/subs/demo_log.tscn`

4 级别 + 白/黑名单 + 文件输出。

- **DEBUG / INFO / WARN / ERROR 按钮** —— 用 `tag` + `msg` LineEdit 内容触发
- **min_level OptionButton** —— 实时改 `KiteLog.min_level`
- **tag_filter / tag_block** —— 逗号分隔，`Apply` 后立即生效
- **to_file CheckBox** —— 同时写 `user://demo_log.txt`（或自定义路径）

> 退出本子 demo 自动复位 `min_level` / `tag_filter` / `tag_block` / `to_file`，不污染其他 demo。

## 跑通流程（手测）

1. F6 跑 `demo/demo_hub.tscn`，看 Hub 按钮列表
2. 任意进一个子 demo，按 ESC 返回 Hub
3. 每个子 demo 用 TopBar 的 Pause / Resume / Remove Layer 验证 Layer 生命周期
4. Ctrl+Shift+~ 唤 KiteDebug overlay，看 HUD 数字随交互变化

## 跑通流程（headless 烟雾）

```bash
godot --headless --path godot --quit-after 3 res://demo/demo_hub.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_eventbus.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_singleton.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_pool.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_timer.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_fsm.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_tween.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_datatable.tscn
godot --headless --path godot --quit-after 3 res://demo/subs/demo_log.tscn
```

每条退出码 0、无 `ERROR` / `SCRIPT ERROR`。

## 范式

- **UI Node 在 `.tscn` 编辑，业务逻辑在 Layer 子类。** 子 demo 脚本只做：`_build_demo()` 构造 Layer + `_on_btn_xxx_pressed()` 转发 UI 信号到 Layer 方法。
- **每子 demo 一个 LayerRoot + 一个根 Layer。** `SubDemoBase._exit_tree` 显式 `DebugLayerView.set_root(null)` + `root.remove()`，避免 WeakRef 悬空到下一帧。
- **跨 Layer 用 EventBus，跨场景用 Singleton。** 不在 Layer 上挂 autoload。
- **修改全局状态退出时复位。** Timer 子 demo 复位 `Engine.time_scale`，Log 子 demo 复位 KiteLog 配置。

## 新增 demo

1. `demo/layers/foo_demo_layer.gd` —— `extends "res://framework/core/layer.gd"`，业务在此
2. `demo/subs/demo_foo.gd` —— `extends "res://demo/common/sub_demo_base.gd"`，`_build_demo()` 实例化 Layer
3. `demo/subs/demo_foo.tscn` —— UI Node 编辑器画，按钮 `pressed` 绑 `_on_btn_xxx_pressed`
4. `demo/demo_hub.gd` 的 `_SUB_PATHS` 字典 + Hub 场景按钮：加一项指向 `demo_foo.tscn`
