# KiteDebug HUD：可注册的运行时指标显示。
#
# 数据模型（全 static，无 Node 依赖；UI 由 DebugOverlay 拉取后渲染）：
#   _metrics:           {id(StringName) -> meta}
#     meta = {
#       "getter":      Callable() -> Variant
#       "format":      String   —— printf 风格；空 = str(value)
#       "group":       StringName  —— 分组（默认 GROUP_PERF）
#       "refresh_hz":  float    —— 刷新频率上限
#       "_last_t":     float    —— 上次取值时间戳
#       "_str":        String   —— 缓存的格式化字符串
#     }
#   _groups_collapsed:  {group(StringName) -> bool}
#
# Pull 模型：tick(now) 内按 refresh_hz 节流回调 getter，缓存格式化结果。
# 自适应刷新：每个 metric 单独配 refresh_hz —— 计划里的“自适应”就是显式按指标设定，
# 不做自动负载检测（KISS；调用方对各自指标的代价最了解）。
#
# 内置 metric：FPS（avg over ring buffer）/ 内存 / 渲染 draw_call+objects / 时钟 / uptime
# 全部归入 GROUP_PERF；业务自注册建议用 GROUP_BIZ。
class_name DebugHUD
extends RefCounted

const _RingBuffer := preload("res://framework/debug/overlay/_internal/ring_buffer.gd")

const GROUP_PERF := &"perf"
const GROUP_BIZ := &"biz"

# --- 静态状态 ---

static var _metrics: Dictionary = {}
static var _groups_collapsed: Dictionary = {}
static var _initialized: bool = false
# FPS 平滑窗口（30 帧 ≈ 0.5s @ 60Hz）
static var _fps_window: RefCounted = null
# 启动时间戳（uptime 计算）
static var _boot_ticks_msec: int = 0

# --- 公共 API ---

# 注册自定义指标。
# id      唯一；同 id 重复注册视为更新
# getter  无参 Callable，返回 Variant
# options {format: String, group: StringName, refresh_hz: float}
static func register_metric(id: StringName, getter: Callable, options: Dictionary = {}) -> void:
	_ensure_init()
	_metrics[id] = {
		"getter": getter,
		"format": String(options.get("format", "")),
		"group": StringName(options.get("group", GROUP_BIZ)),
		"refresh_hz": float(options.get("refresh_hz", 4.0)),
		# 立即标记一次取样以触发首次取值
		"_last_t": -1.0e9,
		"_str": "",
	}

static func unregister_metric(id: StringName) -> void:
	_metrics.erase(id)

static func has_metric(id: StringName) -> bool:
	return _metrics.has(id)

# 收/展某个分组
static func set_group_collapsed(group: StringName, collapsed: bool) -> void:
	_ensure_init()
	_groups_collapsed[group] = collapsed

static func is_group_collapsed(group: StringName) -> bool:
	return bool(_groups_collapsed.get(group, false))

# UI 调用：刷新指标缓存。now 是 Time.get_ticks_msec()/1000 的浮点秒。
# 返回是否有 metric 字符串发生变化（UI 可据此判断是否重绘）。
static func tick(now: float) -> bool:
	_ensure_init()
	# FPS 窗口持续采样（与 metric 节流解耦，保证平均值平滑）
	if _fps_window != null:
		_fps_window.push(Engine.get_frames_per_second())
	var changed: bool = false
	for id in _metrics.keys():
		var m: Dictionary = _metrics[id]
		var period: float = 1.0 / maxf(0.0001, float(m["refresh_hz"]))
		if now - float(m["_last_t"]) < period:
			continue
		m["_last_t"] = now
		# Callable 失效（绑定对象已销毁）→ 自动清理悬挂指标
		var cb: Callable = m["getter"]
		if not cb.is_valid():
			_metrics.erase(id)
			changed = true
			continue
		var val: Variant = cb.call()
		var fmt: String = m["format"]
		var new_str: String = (fmt % val) if not fmt.is_empty() else str(val)
		if new_str != m["_str"]:
			m["_str"] = new_str
			changed = true
	return changed

# UI 拉取：按分组组织的可见行列表。
# 返回结构：[{ "group": StringName, "collapsed": bool, "lines": Array[String] }, ...]
# 分组顺序：PERF 优先，其余按字典序。
static func snapshot() -> Array:
	_ensure_init()
	var by_group: Dictionary = {}
	for id in _metrics.keys():
		var m: Dictionary = _metrics[id]
		var g: StringName = m["group"]
		if not by_group.has(g):
			by_group[g] = []
		(by_group[g] as Array).append(m["_str"])
	# 排序：PERF 永远第一
	var groups: Array = by_group.keys()
	groups.sort_custom(func(a: StringName, b: StringName) -> bool:
		if a == GROUP_PERF: return true
		if b == GROUP_PERF: return false
		return String(a) < String(b)
	)
	var out: Array = []
	for g: StringName in groups:
		out.append({
			"group": g,
			"collapsed": is_group_collapsed(g),
			"lines": by_group[g],
		})
	return out

# 测试隔离：清空所有状态（保留再 init 时重新注册内置 metric）
static func _reset_for_test() -> void:
	_metrics.clear()
	_groups_collapsed.clear()
	_initialized = false
	_fps_window = null
	_boot_ticks_msec = 0

# --- 内置 metric ---

static func _ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_boot_ticks_msec = Time.get_ticks_msec()
	_fps_window = _RingBuffer.new(30)
	_register_builtins()

static func _register_builtins() -> void:
	register_metric(&"fps", _builtin_fps, {
		"format": "FPS %5.1f",
		"group": GROUP_PERF,
		"refresh_hz": 4.0,
	})
	register_metric(&"mem", _builtin_mem, {
		"format": "MEM %4dMB",
		"group": GROUP_PERF,
		"refresh_hz": 2.0,
	})
	register_metric(&"draw", _builtin_draw, {
		"format": "DRAW %d",
		"group": GROUP_PERF,
		"refresh_hz": 4.0,
	})
	register_metric(&"objects", _builtin_objects, {
		"format": "OBJ %d",
		"group": GROUP_PERF,
		"refresh_hz": 2.0,
	})
	register_metric(&"clock", _builtin_clock, {
		"format": "%s",
		"group": GROUP_PERF,
		"refresh_hz": 10.0,
	})
	register_metric(&"uptime", _builtin_uptime, {
		"format": "UP %s",
		"group": GROUP_PERF,
		"refresh_hz": 1.0,
	})

# Performance.get_monitor 在 headless 下也可用；返回 Variant
static func _builtin_fps() -> float:
	if _fps_window == null or _fps_window.is_empty():
		return Engine.get_frames_per_second()
	return _fps_window.avg()

static func _builtin_mem() -> int:
	# Performance.MEMORY_STATIC 单位字节；转 MB
	return int(Performance.get_monitor(Performance.MEMORY_STATIC) / (1024 * 1024))

static func _builtin_draw() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

static func _builtin_objects() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_COUNT))

static func _builtin_clock() -> String:
	# hh:mm:ss.ms
	var ms: int = int(fmod(Time.get_unix_time_from_system(), 1.0) * 1000)
	return "%s.%03d" % [Time.get_time_string_from_system(), ms]

static func _builtin_uptime() -> String:
	var sec: int = (Time.get_ticks_msec() - _boot_ticks_msec) / 1000
	var h: int = sec / 3600
	var m: int = (sec / 60) % 60
	var s: int = sec % 60
	return "%02d:%02d:%02d" % [h, m, s]
