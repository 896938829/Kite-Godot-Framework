# KiteDebug Overlay

运行时调试叠层。桌面 `Ctrl+Shift+~` / 移动 右上角连点 5 次激活；编辑器和 debug build 跳门，release 走 SHA256 密码门 + 3 次错 5 分钟锁。

## 模块组成

| 文件 | 类 | 角色 |
|------|----|------|
| `kite_debug.gd` | autoload `KiteDebug` | 入口：监听快捷键 / 连点 → 走 DebugGate → 懒加载 DebugOverlay |
| `debug_gate.gd` | `DebugGate` | 激活检测 + 密码门 + 错误锁 + 持久化 |
| `debug_overlay.gd` | `DebugOverlay` | 顶层 CanvasLayer（layer=128），HUD 渲染 |
| `debug_console.gd` | `DebugConsole` | 指令解析 + EventBus 派发（static API） |
| `debug_hud.gd` | `DebugHUD` | metric 注册 + tick 节流 + 分组（static API） |
| `debug_layer_view.gd` | `DebugLayerView` | Layer 树快照 + 帧间 diff（static API） |
| `debug_log_panel.gd` | `DebugLogPanel` | KiteLog tail + 过滤（static API） |
| `_internal/pw_hash.gd` | — | SHA256(salt+pw) hex |
| `_internal/pw_dialog.gd` | — | LineEdit 密码框 |
| `_internal/persistence.gd` | — | `user://kite_debug.cfg` 读写 |
| `_internal/ring_buffer.gd` | — | FPS 平滑用环形缓冲 |
| `_internal/cmd_codegen.gd` | — | `--script` 入口：CSV → `DebugCmds` 类 |
| `debug_commands.csv` | — | 指令配置源 |
| `generated/debug/debug_commands.gd` | `DebugCmds` | codegen 产物（入 git） |

## 快速集成

1. **autoload** 已在 `project.godot` 注册（`KiteDebug`），无须额外配置。
2. **业务订阅指令**：
   ```gdscript
   EventBus.subscribe(DebugCmds.SPAWN, _on_spawn)
   func _on_spawn(payload: Dictionary) -> void:
       # payload = {"type": String, "count": int}
       ...
   ```
3. **自定义 HUD 指标**：
   ```gdscript
   DebugHUD.register_metric(&"enemy_count",
       func(): return EnemyMgr.alive_count(),
       {"format": "敌人 %d", "group": &"biz", "refresh_hz": 2.0})
   ```
4. **Layer 树查看器**：在 `main.gd` 创建 LayerRoot 之后调一次
   ```gdscript
   DebugLayerView.set_root(root)
   ```
5. **临时指令**（不入 CSV，session 内有效）：
   ```gdscript
   DebugConsole.register_runtime(&"hp", &"debug.cmd.hp",
       [{"name": "value", "type": TYPE_INT, "required": true}], "改血量")
   ```

## CSV → 代码生成流程

1. 编辑 `framework/debug/overlay/debug_commands.csv`
2. 跑 `godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd`
3. 产物 `generated/debug/debug_commands.gd` 更新；提交到 git

新增 `class_name` 首次需 `godot --editor --quit` 扫一遍（与 datatable codegen 同套路）。

## 密码部署

默认密码 `"kite"`，`_internal/pw_hash.gd` 中 `_STORED_HASH_HEX` 为空时走明文 fallback。**正式部署必须**：

1. 改 `_SALT` 常量为自家专属字符串
2. 离线算 `DebugGate._pw_hash.compute_hash("你的密码")` 拿 hex
3. 把 hex 填回 `_STORED_HASH_HEX`，清空 `_DEFAULT_PLAINTEXT_FALLBACK`

错误锁：3 次错 → 锁 5 分钟，KiteLog WARN 记 `device_id + 时间戳`，存 `user://kite_debug.cfg`。

## EventBus 命名约定

所有 codegen 指令事件名以 `debug.cmd.*` 起首。业务勿用同名前缀。

## 手测清单

- [ ] **桌面 hotkey**：编辑器 F5 → `Ctrl+Shift+~` → overlay 直开(无密码框)
- [ ] **debug build hotkey**：`godot --debug` 导出 → 同上跳门
- [ ] **release 密码门**：导出发布版 → 按 hotkey → 弹密码框 → 输错 3 次 → 锁 5 分钟提示 + KiteLog 写入 → 等过 → 输对解锁
- [ ] **移动端连点**：导出 Android APK → 屏幕右上角连点 5 次 → 弹密码框 → 触屏键盘输入解锁
- [ ] **HUD 内置指标**：FPS / MEM / DRAW / OBJ / 时钟 / uptime 全部显示
- [ ] **HUD 自注册**：业务 `register_metric` 出现在 BIZ 组
- [ ] **HUD 折叠**：`set_group_collapsed(&"biz", true)` 后该组数据行消失
- [ ] **持久化**：关 overlay → 重启 → 命令历史 / 几何 / 错误次数还原
- [ ] **测试套件**：`godot --headless --path godot res://tests/test_layer.tscn` 全过

> Layer 树 / Console / Log 面板的可视 UI 当前为最小 HUD 形态，数据层完整可用。Tab 化的可交互 UI 留待后续 commit（每个 panel 的 static API 已稳定，UI 仅是渲染器）。

## 零成本承诺

- 未激活：autoload 仅 `_input` 事件类型判断，不入 SingletonRegistry tick
- DebugOverlay 直至首次 `toggle()` 才 `new()` 并 add_child
- 各 static 模块（HUD / Console / LayerView / LogPanel）的 `_ensure_init` 仅在公共 API 首次被调时执行

## 与其他模块的接触面

- **EventBus**：指令派发
- **KiteLog**：错误锁警告 + LogPanel tail（新增 `log_emitted` 信号 + `get_recent()` API）
- **Layer**：LayerView 读 `children` / `_timers` / `_fsms` / `_tweens` / `paused` / `node` 字段（只读，无写入）
- **SingletonRegistry**：KiteDebug **不**注册，独立 autoload，避免 tick 开销
