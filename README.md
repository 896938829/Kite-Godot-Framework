# Kite Framework for Godot

> 轻量级 GDScript 业务框架 · Godot 4.6 · 双树架构（逻辑层 Layer + 渲染层 Node）

**语言：** [中文](README.md) | [English](README.en.md)

![Godot](https://img.shields.io/badge/Godot-4.6-478CBF?logo=godot-engine&logoColor=white)
![Language](https://img.shields.io/badge/GDScript-only-355570)
![License](https://img.shields.io/badge/license-MIT-green)
![Physics](https://img.shields.io/badge/physics-Jolt-orange)

---

## 这是什么

**Kite** 是一个跑在 Godot 4.6 上的轻量 GDScript 框架。核心想法：

- **业务逻辑不写在 Godot Node 上**，而是写在一棵独立的 **逻辑层（Layer）树** 里。Layer 是 `RefCounted`，每个 Layer 配对一个 Godot Node（Node 只负责渲染/物理）。
- 跨模块通信走 **EventBus**（pub/sub）；共享服务走 **Singleton + SingletonRegistry**（统一 tick）。
- 配套工具齐全：ObjectPool / Timer / FSM / Tween / DataTable / KiteDebug overlay / KiteProfile。

### 解决什么

- Godot Node `_process` 顺序难控 → 逻辑树自驱，前序/后序明确。
- Node 跨场景生命周期复杂、RefCounted 循环引用易泄漏 → Layer 双树同步释放 + WeakRef 父引用。
- 全局服务散落 autoload 不易测 → Singleton 走 Registry 支持纯逻辑测试降级。

### 不解决什么

- 不替代渲染/物理：渲染、动画曲线播放、碰撞仍走 Godot Node。
- 不是 ECS：Layer 是 OOP 容器，没有 component / system 解耦。
- 不带网络层 / 序列化层。

---

## 特性

| 模块 | 作用 |
|---|---|
| **Layer** | RefCounted 逻辑树；前序/后序 tick；pause/remove 子树联动 |
| **EventBus** | StringName pub/sub；snapshot-safe emit；死回调自清 |
| **Singleton** | RefCounted 单例 + Registry 统一 tick；headless 测试本地缓存降级 |
| **ObjectPool** | 单类型池 + 多池注册中心；prewarm / max_size / O(1) active 检查 |
| **Timer** | 三时基（update/physics/realtime）；Layer 绑定自动联动 pause/remove |
| **FSM** | 状态栈 push/pop；`transparent_update` 叠加态；Callable 或子类两种注册 |
| **Tween** | 链式段（to_float / vec2 / vec3 / color / delay / call / set）；loop / yoyo / repeat；16 条 Penner 缓动 |
| **DataTable** | CSV → codegen 强类型 Row 类；manifest 懒加载；显式 reload 热重载 |
| **KiteLog** | tag / level 过滤；文件输出；环形 buffer 供 DebugLogPanel tap |
| **KiteDebug** | 运行时调试 overlay：FPS/MEM HUD、Console、Layer 树查看、Log Panel；密码门 + 锁定 |
| **KiteProfile** | begin/end 计时 + Layer 三 tick 自动采；周期 flush avg/max/p95 |

---

## 技术栈

- Godot **4.6** stable
- 物理：**Jolt Physics**
- 渲染：**GL Compatibility**
- 语言：**GDScript only**（无 C# / C++ / GDExtension）

---

## 5 分钟上手

### 1. 克隆并打开

```bash
git clone https://github.com/<your-org>/Kite-Godot-Framework.git
cd Kite-Godot-Framework
```

Godot 4.6 编辑器导入项目目录即可。

### 2. 跑测试（验证环境）

```bash
godot --headless --path . res://tests/run_tests.tscn
```

退出码 = 失败数；0 表示全过。

### 3. 跑空项目（烟雾测试）

```bash
godot --headless --path . --quit-after 5
```

### 4. "Hello Layer"

新建 `game/hello_layer.gd`：

```gdscript
extends "res://framework/core/layer.gd"

func _on_init() -> void:
    KiteLog.info(&"hello", "I'm alive")

func _on_update(delta: float) -> void:
    pass

func _on_destroy() -> void:
    KiteLog.info(&"hello", "goodbye")
```

挂到 `LayerRoot` 下（`main.gd` 的 `_bootstrap`）：

```gdscript
const HelloLayer := preload("res://game/hello_layer.gd")

func _bootstrap() -> void:
    HelloLayer.new(root)
```

运行项目即可看到日志。

---

## 项目结构

```
.
├── framework/          # 框架源码（Layer / EventBus / Singleton / Pool / Timer / FSM / Tween / DataTable / Debug / Profile / Log）
├── tests/              # 自研测试 runner + 各模块测试套件
├── data/               # 策划数据表 CSV + manifest
├── generated/          # codegen 产物（DataTable Row 类、Debug 指令常量）
├── demo/               # 示例 demo（占位）
├── main.gd / main.tscn # 入口
└── project.godot
```

---

## 进一步阅读

- **框架完整教程**（中文）：[`framework/README.md`](framework/README.md)
- **Agent 视角速查 / API 索引**：[`framework/AGENTS.md`](framework/AGENTS.md)
- **测试 API**：[`tests/AGENTS.md`](tests/AGENTS.md)
- **DataTable CSV 约定**：`data/README.md`

---

## License

[MIT](LICENSE) © 2026 Wang ShangBin
