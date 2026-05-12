# Kite Framework for Godot

> Lightweight GDScript gameplay framework · Godot 4.6 · Dual-tree architecture (logic Layer + render Node)

**Language:** [中文](README.md) | [English](README.en.md)

![Godot](https://img.shields.io/badge/Godot-4.6-478CBF?logo=godot-engine&logoColor=white)
![Language](https://img.shields.io/badge/GDScript-only-355570)
![License](https://img.shields.io/badge/license-MIT-green)
![Physics](https://img.shields.io/badge/physics-Jolt-orange)

---

## What is this

**Kite** is a lightweight GDScript framework for Godot 4.6. Core ideas:

- **Game logic does not live on Godot Nodes.** It lives on a separate **Layer tree**. Each `Layer` is a `RefCounted` paired with a Godot Node (the Node handles only rendering/physics).
- Cross-module communication via **EventBus** (pub/sub); shared services via **Singleton + SingletonRegistry** (unified tick).
- Batteries included: ObjectPool / Timer / FSM / Tween / DataTable / KiteDebug overlay / KiteProfile.

### What it solves

- Godot Node `_process` order is hard to control → logic tree is self-driven with explicit pre-order / post-order traversal.
- Cross-scene Node lifetimes are messy; RefCounted cycles leak → Layer dual-tree releases in sync, parent ref is `WeakRef`.
- Global services scattered across autoloads are hard to test → Singletons go through Registry with a headless-test local-cache fallback.

### What it doesn't solve

- Not a rendering/physics replacement: rendering, animation curves, collisions still go through Godot Nodes.
- Not an ECS: Layer is an OOP container; no component/system decoupling.
- No networking layer, no serialization layer.

---

## Features

| Module | Purpose |
|---|---|
| **Layer** | RefCounted logic tree; pre/post-order tick; pause/remove cascades through subtree |
| **EventBus** | StringName pub/sub; snapshot-safe emit; dead-callback auto-sweep |
| **Singleton** | RefCounted singleton + Registry-driven tick; headless local-cache fallback for pure-logic tests |
| **ObjectPool** | Single-type pool + multi-pool registry; prewarm / max_size / O(1) active check |
| **Timer** | Three time bases (update / physics / realtime); auto-paused/cancelled with owning Layer |
| **FSM** | State stack (push/pop); `transparent_update` for overlay states; register via Callable or subclass |
| **Tween** | Chainable segments (to_float / vec2 / vec3 / color / delay / call / set); loop / yoyo / repeat; 16 Penner easings |
| **DataTable** | CSV → codegen typed Row classes; manifest-driven lazy load; explicit hot reload |
| **KiteLog** | Tag/level filtering; file sink; ring buffer feeds DebugLogPanel |
| **KiteDebug** | Runtime debug overlay: FPS/MEM HUD, Console, Layer tree viewer, Log Panel; password gate + lockout |
| **KiteProfile** | begin/end timing + auto-instrumented Layer ticks; periodic flush of avg/max/p95 |

---

## Stack

- Godot **4.6** stable
- Physics: **Jolt**
- Rendering: **GL Compatibility**
- Language: **GDScript only** (no C# / C++ / GDExtension)

---

## 5-minute quick start

### 1. Clone and open

```bash
git clone https://github.com/<your-org>/Kite-Godot-Framework.git
cd Kite-Godot-Framework
```

Import the directory in the Godot 4.6 editor.

### 2. Run tests (verify environment)

```bash
godot --headless --path . res://tests/run_tests.tscn
```

Exit code = failure count; `0` means all green.

### 3. Smoke run

```bash
godot --headless --path . --quit-after 5
```

### 4. "Hello Layer"

Create `game/hello_layer.gd`:

```gdscript
extends "res://framework/core/layer.gd"

func _on_init() -> void:
    KiteLog.info(&"hello", "I'm alive")

func _on_update(delta: float) -> void:
    pass

func _on_destroy() -> void:
    KiteLog.info(&"hello", "goodbye")
```

Attach under `LayerRoot` (in `main.gd`'s `_bootstrap`):

```gdscript
const HelloLayer := preload("res://game/hello_layer.gd")

func _bootstrap() -> void:
    HelloLayer.new(root)
```

Run the project — logs appear.

---

## Project layout

```
.
├── framework/          # Framework source (Layer / EventBus / Singleton / Pool / Timer / FSM / Tween / DataTable / Debug / Profile / Log)
├── tests/              # In-house test runner + per-module test suites
├── data/               # Designer CSV data tables + manifest
├── generated/          # Codegen artifacts (DataTable Row classes, Debug command constants)
├── demo/               # Sample demo (placeholder)
├── main.gd / main.tscn # Entry point
└── project.godot
```

---

## Further reading

- **Full framework tutorial** (Chinese): [`framework/README.md`](framework/README.md)
- **Agent-view cheatsheet / API index**: [`framework/AGENTS.md`](framework/AGENTS.md)
- **Test API**: [`tests/AGENTS.md`](tests/AGENTS.md)
- **DataTable CSV convention**: `data/README.md`

---

## License

[MIT](LICENSE) © 2026 Wang ShangBin
