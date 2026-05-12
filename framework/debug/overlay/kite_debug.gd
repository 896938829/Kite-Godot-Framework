# KiteDebug：调试叠层入口（autoload）。
#
# 职责：
#   1. 监听激活快捷键：桌面 Ctrl+Shift+~（反引号），移动 右上角连点 5 次
#   2. 走 DebugGate：编辑器/debug build 直开，release 弹密码框 + 错误锁
#   3. 懒加载 DebugOverlay：首次激活才创建实例并挂入场景
#
# 零成本承诺：未激活时只在 _input 里做事件类型判断，不入 SingletonRegistry tick，
# 也不持有 overlay 引用；release 版日常运行额外开销 ≈ 0。
#
# 注意：不加 class_name —— 与 EventBus / KiteLog 等其他 autoload 保持一致风格，
# 全局名通过 autoload 注册（project.godot）暴露。
extends Node

const _DebugGate := preload("res://framework/debug/overlay/debug_gate.gd")
const _DebugOverlay := preload("res://framework/debug/overlay/debug_overlay.gd")

# 桌面快捷键：KEY_QUOTELEFT 是反引号 `（与 ~ 共键）；配合 ctrl_pressed + shift_pressed
const _HOTKEY := KEY_QUOTELEFT

# 移动端连点参数
const _MOBILE_TAP_NEEDED := 5
const _MOBILE_TAP_WINDOW_SEC := 2.0
# 触控判定区：屏幕右上角宽/高各占 25% 的矩形
const _MOBILE_CORNER_RATIO := 0.25

# 门禁实例（持有错误计数）
var _gate: RefCounted = null
# 懒加载的 overlay；首次激活才 new()
var _overlay: Node = null
# 移动连点时间戳队列
var _mobile_taps: Array[float] = []

func _ready() -> void:
	_gate = _DebugGate.new()
	# pause 也能弹（虽然不暂停游戏，留 ALWAYS 防意外暂停场景）
	process_mode = Node.PROCESS_MODE_ALWAYS

# 全局输入监听。事件不消费的话向后传递，避免影响业务输入。
func _input(event: InputEvent) -> void:
	# 桌面快捷键
	if event is InputEventKey:
		var k: InputEventKey = event
		if k.pressed and not k.echo and k.keycode == _HOTKEY \
				and k.ctrl_pressed and k.shift_pressed:
			_request_toggle()
			get_viewport().set_input_as_handled()
		return

	# 移动端：屏幕触摸/鼠标点击进入右上角累加计数
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed and _is_mobile() and _is_top_right(t.position):
			_record_mobile_tap()
		return
	if event is InputEventMouseButton and _is_mobile():
		var m: InputEventMouseButton = event
		if m.pressed and m.button_index == MOUSE_BUTTON_LEFT and _is_top_right(m.position):
			_record_mobile_tap()
		return

func _is_mobile() -> bool:
	return OS.has_feature("mobile")

func _is_top_right(p: Vector2) -> bool:
	var v: Viewport = get_viewport()
	if v == null:
		return false
	var sz: Vector2 = v.get_visible_rect().size
	# 右上：x 在右侧 25%，y 在顶部 25%
	return p.x >= sz.x * (1.0 - _MOBILE_CORNER_RATIO) \
			and p.y <= sz.y * _MOBILE_CORNER_RATIO

func _record_mobile_tap() -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	_mobile_taps.append(now)
	# 仅保留滑动窗口内的点击
	var cutoff: float = now - _MOBILE_TAP_WINDOW_SEC
	while not _mobile_taps.is_empty() and _mobile_taps[0] < cutoff:
		_mobile_taps.pop_front()
	if _mobile_taps.size() >= _MOBILE_TAP_NEEDED:
		_mobile_taps.clear()
		_request_toggle()

# 内部：触发激活流程。直开 vs 走密码门由 _gate 决定。
func _request_toggle() -> void:
	if _gate.allow_direct_open():
		toggle()
	else:
		_gate.request_unlock(self, Callable(self, "toggle"))

# 公开 API：toggle / 查询是否激活。
# 编辑器或业务脚本可直接 KiteDebug.toggle() 调起（跳过门禁）。
func toggle() -> void:
	if _overlay == null:
		_overlay = _DebugOverlay.new()
		add_child(_overlay)
	_overlay.toggle_visible()

func is_active() -> bool:
	return _overlay != null and _overlay.is_overlay_visible()
