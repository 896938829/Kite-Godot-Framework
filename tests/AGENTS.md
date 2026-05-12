# Tests — Kite Unit Test Framework

GDScript 自研单测工具。Runner 在 `tests/test_runner.gd`，断言库 `tests/test_helpers.gd`，纯函数 helper `tests/_runner_util.gd`。

> **范围**：纯单元 (RefCounted)，不挂 SceneTree。Layer/Service 测试用手动 tick (`svc._on_update(d)`)，无 async。

---

## 快速开始

```gdscript
# tests/<module>/test_<module>.gd
extends RefCounted

const TestHelpers := preload("res://tests/test_helpers.gd")
const SUT := preload("res://framework/<module>/<module>.gd")

func test_basic_behavior(t: TestHelpers) -> void:
    var s := SUT.new()
    t.assert_eq(s.foo(), 42)
```

跑：
```
godot --headless --path godot res://tests/run_tests.tscn
```
退出码 = 失败数。

---

## 文件结构约定

```
tests/
├── AGENTS.md
├── run_tests.tscn           # 启动场景（运行 test_runner.gd）
├── test_runner.gd           # 反射 runner（勿改业务，加 feature 改 _runner_util.gd）
├── test_helpers.gd          # TestHelpers + assert_* (class_name TestHelpers)
├── _runner_util.gd          # 纯函数 helper（_ 起首 = 内部，runner 扫描时排除目录）
├── test_runner_util.gd      # _runner_util.gd 自测
├── test_helpers_self.gd     # test_helpers.gd 自测
└── <module>/
    └── test_<feature>.gd    # 业务测试
```

测试结构镜像框架：`tests/<module>/test_<module>.gd` ↔ `framework/<module>/`。

文件命名：
- `test_*.gd` — runner 扫描的测试文件
- `_*.gd` — 内部 helper (runner 扫到下划线起首的目录或 SKIP_FILES 名单跳过)
- 子目录可任意嵌套，递归扫

---

## Lifecycle 钩子

每 file 可选定义：

| 钩子 | 调用时机 | 接 TestHelpers? |
|---|---|---|
| `before_all()` | file 内第一个 test 前一次 | ❌ |
| `after_all()` | file 内最后一个 test 后一次 | ❌ |
| `before_each(t)` | 每 test 前 | ✅（disposable t，断言不归入本 test） |
| `after_each(t)` | 每 test 后 | ✅（同上） |

实例字段当 fixture 容器：

```gdscript
extends RefCounted
const TestHelpers := preload("res://tests/test_helpers.gd")
const TimerService := preload("res://framework/timer/timer_service.gd")

var _svc: TimerService

func before_each(_t: TestHelpers) -> void:
    _svc = TimerService.new()
    _svc._on_init()

func after_each(_t: TestHelpers) -> void:
    _svc._on_destroy()
    _svc = null

func test_one_shot(t: TestHelpers) -> void:
    _svc.delay(0.1, func(): pass)
    # ...
```

钩子失败：GDScript 无 try/catch — 钩子内 push_error 不阻 runner 推进，但状态污染要自己负责。

---

## 断言 API

`test_helpers.gd` 内全部。

### 基础
```
fail(msg)                       # 显式失败
pass_(msg)                      # 显式通过（避 pass 关键字）
assert_eq(a, b)                 # 深比较（Array/Dict 递归）
assert_ne(a, b)
assert_true(cond)
assert_false(cond)
assert_null(v)
assert_not_null(v)
```

### 数值 / 浮点
```
assert_gt(a, b)    # >
assert_lt(a, b)    # <
assert_ge(a, b)    # >=
assert_le(a, b)    # <=
assert_almost_eq(a, b, eps=1e-6)
```

### 容器
```
assert_in(item, container)        # Array/Dict (查 key)/String/Packed*
assert_not_in(item, container)
assert_size(c, n)
assert_empty(c)
assert_not_empty(c)
```

### 类型 / 字符串
```
assert_is(obj, Script_or_Class)   # Script 走 get_script() + base chain
assert_contains(s, sub)           # 子串
assert_match(s, regex)            # RegEx
```

### 日志
```
assert_log(level, tag, substr)        # level ∈ KiteLog.Level.{DEBUG,INFO,WARN,ERROR}
assert_log_warn(tag, substr)          # alias = assert_log(WARN, ...)
assert_logged_error(callable, tag, substr)
    # 内部 clear_recent() → call() → 扫 ERROR
```

约定：**框架业务/可恢复错误用 `KiteLog.error(tag, msg)`，`push_error()` 仅留编程错误**。`assert_logged_error` 依此约定工作。

---

## Skip / Focus

方法名前缀：
- `test_*` — 普通跑
- `ftest_*` — focus。全局检测到任一 ftest 则只跑 ftest，其他降级 skipped
- `xtest_*` — 始终 skip

runner 末尾若 focused 模式跑了 → stdout WARN：`focused tests detected (ftest_*). Did you mean to commit this?`（不阻退出码）

---

## CLI flags

`OS.get_cmdline_user_args()` 解析 `--` 之后参数。

```
godot --headless --path godot res://tests/run_tests.tscn -- [flags]
```

| Flag | 语义 |
|---|---|
| `--filter=<sub>` | method 名子串匹配；多次叠加 OR |
| `--file=<prefix>` | 文件路径前缀（相对 `tests/`）；多次 OR |
| `--suite=<name>` | `--file=<name>/` 简写 |
| `--out=<dir>` | 输出目录（默认 `user://test_results/`） |
| `--no-write` | 禁结果文件落盘 |

例：
```
# 仅跑 pool suite
godot ... -- --suite=pool

# 多 suite
godot ... -- --suite=pool --suite=timer

# method 名含 acquire 或 release
godot ... -- --filter=acquire --filter=release

# 输出到仓库内
godot ... -- --out=res://test_results/

# CI: 静默 + 仓库内
godot ... -- --no-write
```

---

## 输出格式

### stdout (KiteLog tag=`test`)
```
=== test runner start ===
filter: --suite=pool
-- pool/test_pool.gd (5 cases) --
  OK    test_acquire_release         0.83ms (2/2)
  FAIL  test_pool_clear              4.12ms (1/2)
  xSKIP test_pool_legacy             -
  fOK   test_focused_only            0.50ms (1/1)
...
--- failures ---
[pool/test_pool.gd::test_pool_clear] expected 0, got 1
=== 140 passed, 2 failed, 1 skipped in 142.3ms (38 files, 142 cases) ===
```

### 结果文件 (`<out>/<timestamp>.txt`)
含 stdout 完整复刻 + header：
```
# kite test results
# generated: 2026-05-11T14:32:01
# godot: 4.6.stable
# args: --suite=pool
# duration: 142.3ms
---
<stdout content>
```

时间戳：`YYYY-MM-DD_HHMMSS`（避 `:` 跨平台问题）。

清理：runner 不自动删历史；按需手清 `user://test_results/`。

---

## 常见模式

### Singleton / autoload 隔离
`SingletonRegistry` autoload 跑时全局共享。每 file 用：
```
func after_each(_t):
    Singleton._clear_local_cache()
```
或显式 `Singleton.destroy_instance(MyService)`。

### Lambda capture 前向引用
GDScript lambda 按值捕获。要在 lambda 内引用尚未赋值的 Timer/Tween 句柄：
```
var tm_ref: Array = [null]
tm_ref[0] = svc.every(0.1, func():
    hits[0] += 1
    tm_ref[0].cancel()
)
```

### Service 手动 tick
```
var svc := TimerService.new()
svc._on_init()
svc.delay(0.1, func(): pass)
svc._on_update(0.2)  # 手动推进
```

### Callback 失效模拟
```
var holder := RefCounted.new()
var tm := svc.delay(0.1, Callable(holder, "to_string"))
holder = null  # ref count → 0, callable 失效
svc._on_update(0.2)  # 应 silent skip
```

### Autoload 持悬挂闭包
test_kite_profile*.gd 把 lambda 写入 `KiteProfile._now_us_provider`，lambda 捕获 `self`。run_tests.tscn 末尾 `quit()` 触发 autoload 析构时若 provider 仍指向已释放 test 实例 → SIGSEGV。**对策**：定义 `after_all() -> void: KiteProfile._now_us_provider = Callable()`。

---

## 反模式

- ❌ 在测试里 await SceneTree (runner 不挂 tree)
- ❌ 跨 test file 共享 mutable 全局状态（除 KiteLog buffer，每 test 自己 clear_recent）
- ❌ test method 内 fork 异步任务（runner 不等）
- ❌ `class_name` 在 test 文件（避 autoload 循环）
- ❌ ftest_ 提交（runner WARN 提醒）

---

## 扩展

加新断言：
1. 改 `test_helpers.gd`
2. 加 case 到 `test_helpers_self.gd`
3. 在本文档 "断言 API" 段添行

加 runner feature：
1. 加纯函数到 `_runner_util.gd`
2. 加 case 到 `test_runner_util.gd`
3. 接入 `test_runner.gd`
4. 在本文档 "CLI flags" 或相关段补充

加新 hook 类型：
- 改 runner `_ready()` 反射处 + 文档 "Lifecycle 钩子" 表
