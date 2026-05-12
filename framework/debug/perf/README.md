# KiteProfile

框架性能 profile 工具（纯开发期）。

## 模块组成

| 文件 | 类 | 角色 |
|------|----|------|
| `kite_profile.gd` | `KiteProfile` | 全 static API + Period enum + 状态字典 |
| `_internal/stat_bucket.gd` | — | per-key 累加器（count/total/max + P95 samples） |
| `_internal/frame_pump.gd` | autoload `KiteProfileFramePump` | `_process` 驱动 sweep + 周期 flush |

## 快速使用

```gdscript
# 1. 打开
KiteProfile.enable()
KiteProfile.set_layer_tracking(true)     # Layer 三 tick 自动采
KiteProfile.set_period(KiteProfile.Period.PER_1S)

# 2. 手动标定任意代码块
KiteProfile.begin(&"ai_step")
do_heavy_work()
KiteProfile.end(&"ai_step")

# 3. 看 KiteLog 输出（tag=&"perf"）：
#    [perf 1s] EnemyLayer.update count=60 total=12000us avg=200us max=350us p95=330us
```

## DebugConsole 指令

激活 KiteDebug overlay（`Ctrl+Shift+~`）后输入：

| 指令 | 说明 |
|------|------|
| `perf_on` | 打开 |
| `perf_off` | 关闭 + 清状态 |
| `perf_layer on` / `off` | Layer 自动采开关 |
| `perf_period 1s` / `5s` / `30s` / `60s` / `frame` | 周期切换 |
| `perf_reset` | 清桶不关 |

## 约束

- 主线程使用（框架全主线程，无锁同步）
- `begin/end` 必须同帧配对；跨帧 `begin` 帧末 sweep 强清 + WARN
- 不同 tag 可嵌套；同 tag 重 `begin` = 上次漏 end，覆盖 + WARN
- `release` 默认 `ENABLED=false`（`OS.is_debug_build()`）；QA 走 DebugConsole `perf_on` 解锁
- 状态变更不写日志，避免 console 刷屏；唯一例外是配对错误 WARN

## 测试

```
godot --headless --path godot res://tests/test_layer.tscn
```

测试文件：`tests/debug/test_kite_profile_bucket.gd` / `test_kite_profile.gd` / `test_kite_profile_pump.gd` / `test_kite_profile_layer.gd`。
