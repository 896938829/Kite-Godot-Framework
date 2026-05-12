# KiteProfile —— 框架性能 profile 工具（纯开发期）。
#
# 形态：全 static API + static 状态字典；不进 SingletonRegistry，不继承 Node。
# 仿 DebugHUD 套路，测试可裸调，无 Node 依赖。
#
# 两类入口：
#   1. 手动 begin(tag) / end(tag) 标记任意代码块
#   2. Layer 三 tick 自动包计时（需 LAYER_TRACKING=true）
#
# 数据流：begin 入 _pending → end 计算 elapsed_us 写 _buckets → FramePump 周期到点
# 调 _flush 拍 snapshot 并 KiteLog.debug 输出。
#
# 约束：
#   - 主线程使用（框架全主线程，不做锁同步）
#   - begin/end 必须同帧配对；跨帧 begin 会被帧末 sweep 强清并 WARN
#   - 不同 tag 可嵌套；同 tag 重 begin = 上次漏 end，覆盖 + WARN
#   - release 默认 ENABLED=false（OS.is_debug_build()）；可通过 DebugConsole perf_on 解锁
#   - 状态变更不写日志，避免 console 刷屏；唯一例外是配对错误 WARN
class_name KiteProfile
extends RefCounted

const _TAG := &"perf"
const _Bucket := preload("res://framework/debug/perf/_internal/stat_bucket.gd")

# 周期枚举：FramePump 按选定周期累积 delta 到点 flush。PER_FRAME = 每帧立即 flush。
enum Period { PER_FRAME, PER_1S, PER_5S, PER_30S, PER_60S }

# --- 公开状态（运行时可直接读写，亦提供方法封装）---
static var ENABLED: bool = OS.is_debug_build()    # 总开关；release 包默认 false
static var LAYER_TRACKING: bool = false           # Layer 三 tick 自动采开关；需 ENABLED 同时为 true 才生效
static var _period: Period = Period.PER_60S        # 当前周期；通过 set_period/get_period 访问

# --- 内部状态 ---
static var _buckets: Dictionary = {}              # {StringName: _Bucket} 按 tag 累加
static var _pending: Dictionary = {}              # {StringName: int us} 嵌套支持：每 tag 独立 begin 时刻

# --- 测试钩子：注入 mock 时间源，断言确定值 ---
# 默认走 Time.get_ticks_usec()；测试可赋一个返回固定 us 的 Callable
static var _now_us_provider: Callable = func() -> int: return Time.get_ticks_usec()

# --- 总控 API ---

# 打开 profile。release 包 QA 通过 DebugConsole `perf_on` 走这里。
static func enable() -> void:
	ENABLED = true

# 关 profile + 清状态（_buckets / _pending）。不动周期 / LAYER_TRACKING 设置。
# 注意：FramePump 的 _accum_sec 累积 delta 也清掉（通过 autoload 句柄）。
static func disable() -> void:
	ENABLED = false
	_buckets.clear()
	_pending.clear()
	# 通知 FramePump 重置周期累加器（autoload 拿不到时静默）
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var node: Node = tree.root.get_node_or_null("KiteProfileFramePump")
		if node != null and node.has_method("_reset_accum"):
			node._reset_accum()

# 清桶不关：保留 ENABLED + 周期 + LAYER_TRACKING；下一次 begin 重新积。
# DebugConsole `perf_reset` 走这里。
static func reset() -> void:
	_buckets.clear()
	_pending.clear()

# --- Period ---

static func set_period(p: Period) -> void:
	_period = p

static func get_period() -> Period:
	return _period

# --- Layer 自动采开关 ---

static func set_layer_tracking(b: bool) -> void:
	LAYER_TRACKING = b

# --- 代码块计时 ---

# 起一段计时，tag 作为 bucket key。要求 ENABLED=true 才记录。
# 边界：同 tag 已在 _pending 中 → 视为上次漏 end，WARN + 覆盖 begin 时刻。
static func begin(tag: StringName) -> void:
	if not ENABLED:
		return
	if _pending.has(tag):
		KiteLog.warn(_TAG, "duplicate begin (last end missing): %s" % String(tag))
	_pending[tag] = _now_us_provider.call() as int

# 结束一段计时，写入 bucket。要求 ENABLED=true 且有配对 begin。
# 边界：_pending 中无 tag → WARN，丢弃（不创 bucket）。
static func end(tag: StringName) -> void:
	if not ENABLED:
		return
	if not _pending.has(tag):
		KiteLog.warn(_TAG, "end without begin: %s" % String(tag))
		return
	var t0: int = _pending[tag] as int
	_pending.erase(tag)
	var elapsed: int = (_now_us_provider.call() as int) - t0
	if elapsed < 0:
		elapsed = 0
	_get_or_create_bucket(tag).record(elapsed)

# 内部：拿或建桶
static func _get_or_create_bucket(tag: StringName) -> RefCounted:
	var b = _buckets.get(tag)
	if b == null:
		b = _Bucket.new()
		_buckets[tag] = b
	return b

# --- 查询（测试 / 工具用）---

# 返回当前所有 bucket 的浅快照：{key: {count, total_us, avg_us, max_us, p95_us}}。
# 不重置 bucket（与 snapshot_and_reset 区别）。
static func get_snapshot() -> Dictionary:
	var out: Dictionary = {}
	for k in _buckets.keys():
		var b: _Bucket = _buckets[k]
		# 周期 flush 后 bucket 内部清零但 dict key 仍在；快照视角下 count=0 等同"不存在"
		if b.count == 0:
			continue
		var avg: int = b.total_us / max(b.count, 1)
		out[k] = {
			"count": b.count,
			"total_us": b.total_us,
			"avg_us": avg,
			"max_us": b.max_us,
		}
	return out

# --- FramePump 内部接口（不要业务调用）---

# 帧末 sweep：清掉未配对的 begin 并 WARN。FramePump._process 调用。
static func _frame_end_sweep() -> void:
	if _pending.is_empty():
		return
	var names: Array = []
	for k in _pending.keys():
		names.append(String(k))
	KiteLog.warn(_TAG, "未配对 begin（帧末）：" + ", ".join(names))
	_pending.clear()

# 周期到点 flush：拍 snapshot + 写 KiteLog + 清桶。FramePump._process 调用。
# 输出格式：单行聚合 [perf <label>] tag1=avg/max(count) tag2=... 避免每 tag 一行刷屏
static func _flush(period: Period) -> void:
	var label: String = _period_label(period)
	var keys: Array = _buckets.keys()
	# 字典序排序，避免日志行序抖动（StringName 默认按 hash 不是字母序）
	keys.sort_custom(func(a, b): return String(a) < String(b))
	var parts: PackedStringArray = PackedStringArray()
	for k in keys:
		var snap: Dictionary = _buckets[k].snapshot_and_reset()
		if snap["count"] == 0:
			continue
		parts.append("%s=%dus/%dus(%d)" % [String(k), snap["avg_us"], snap["max_us"], snap["count"]])
	if parts.is_empty():
		return
	KiteLog.debug(_TAG, "[%s] %s" % [label, " ".join(parts)])

# Period → 输出标签
static func _period_label(p: Period) -> String:
	match p:
		Period.PER_FRAME: return "frame"
		Period.PER_1S:    return "1s"
		Period.PER_5S:    return "5s"
		Period.PER_30S:   return "30s"
		Period.PER_60S:   return "60s"
		_: return "?"

# --- 测试专用：等价 FramePump 行为，不依赖 autoload ---
static func _simulate_frame_end() -> void:
	_frame_end_sweep()

static func _flush_for_test(period: Period) -> void:
	_flush(period)

# --- DebugConsole 接入：FramePump._ready 调一次 ---
# 订阅 5 条 perf 指令；事件名走 DebugCmds.PERF_* 常量（Task 6 codegen 产）。
# 业务侧不要再重订阅，避免重复触发。
static func _bind_console() -> void:
	# DebugCmds 常量在 Task 6 codegen 后才有；这里用 hardcoded 事件名兜底，codegen 后会一致
	EventBus.subscribe(&"debug.cmd.perf_on", _on_cmd_perf_on)
	EventBus.subscribe(&"debug.cmd.perf_off", _on_cmd_perf_off)
	EventBus.subscribe(&"debug.cmd.perf_layer", _on_cmd_perf_layer)
	EventBus.subscribe(&"debug.cmd.perf_period", _on_cmd_perf_period)
	EventBus.subscribe(&"debug.cmd.perf_reset", _on_cmd_perf_reset)

static func _on_cmd_perf_on(_payload: Dictionary) -> void:
	enable()

static func _on_cmd_perf_off(_payload: Dictionary) -> void:
	disable()

static func _on_cmd_perf_layer(payload: Dictionary) -> void:
	set_layer_tracking(bool(payload.get("on", false)))

static func _on_cmd_perf_period(payload: Dictionary) -> void:
	var p: String = String(payload.get("p", "1s"))
	match p:
		"frame": set_period(Period.PER_FRAME)
		"1s":    set_period(Period.PER_1S)
		"5s":    set_period(Period.PER_5S)
		"30s":   set_period(Period.PER_30S)
		"60s":   set_period(Period.PER_60S)
		_: KiteLog.warn(_TAG, "perf_period: unknown value '%s' (frame/1s/5s/30s/60s)" % p)

static func _on_cmd_perf_reset(_payload: Dictionary) -> void:
	reset()
