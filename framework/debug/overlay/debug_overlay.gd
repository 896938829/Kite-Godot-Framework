# KiteDebug 顶层叠层容器。
#
# 当前形态（Phase 3）：
#   - 始终常驻一个 HUD 角条（左上），显示 DebugHUD.snapshot 的格式化指标
#   - toggle_visible() 控制“整体可见 / 隐藏”——隐藏时连 HUD 也不画，符合“未激活零成本”
#   - HUD 行 `[GROUP]` 前缀点击逻辑暂未接入鼠标事件；通过 DebugHUD.set_group_collapsed
#     可代码方式折叠分组（后续 phase 加 UI 按钮）
#
# 后续 phase 将把 Console / Layer 树 / Log 面板叠加为 tab；目前仅 HUD。
#
# 设计要点：
#   - 直接继承 CanvasLayer，layer=128 顶层覆盖业务 UI
#   - HUD 标签用 mouse_filter=IGNORE，避免吞游戏点击（不像背景需要拦截）
#   - 几何（位置/尺寸/收起态）由 _Persistence 读写，关闭时落盘
class_name DebugOverlay
extends CanvasLayer

const _Persistence := preload("res://framework/debug/overlay/_internal/persistence.gd")
const _DebugHUD := preload("res://framework/debug/overlay/debug_hud.gd")

# CanvasLayer 顺序：128 是约定俗成的“调试顶层”，与业务 UI 拉开足够间距
const _CANVAS_LAYER := 128

var _root: Control = null
# HUD 行容器（VBox，按 group 重建）
var _hud_box: VBoxContainer = null
# 业务可读：当前是否处于显示态
var _visible: bool = false

func _init() -> void:
	layer = _CANVAS_LAYER

func _ready() -> void:
	# 默认即使引擎处于 PAUSE 也能响应（虽然计划不暂停游戏，但先保留 ALWAYS）
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	# 默认收起：用户主动 toggle 才显示
	_root.visible = false

func _process(_d: float) -> void:
	if not _visible:
		return
	# 拉式刷新：tick 内按各 metric 的 refresh_hz 节流取值
	var changed: bool = _DebugHUD.tick(Time.get_ticks_msec() / 1000.0)
	if changed:
		_redraw_hud()

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "DebugOverlayRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 整层透传点击：HUD 角条不拦截游戏输入；只有未来弹窗/tab 区域才个别拦截
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# HUD 容器：固定左上，半透明背景框 + VBox 行
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(8, 8)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 用半透明 StyleBoxFlat 给一点对比
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.set_content_margin_all(6.0)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)

	_hud_box = VBoxContainer.new()
	_hud_box.add_theme_constant_override("separation", 2)
	panel.add_child(_hud_box)

	_redraw_hud()

# 按 DebugHUD.snapshot 重建标签。
# 折叠分组：仅显示 [GROUP -] 标题行，省略数据行。
func _redraw_hud() -> void:
	# 移除旧 children；标签复用对小 N（≤ 几十行）没必要优化
	for c in _hud_box.get_children():
		c.queue_free()
	for grp_entry in _DebugHUD.snapshot():
		var group: StringName = grp_entry["group"]
		var collapsed: bool = grp_entry["collapsed"]
		var lines: Array = grp_entry["lines"]
		var header := Label.new()
		header.text = "[%s%s]" % [group, " -" if collapsed else ""]
		header.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
		_hud_box.add_child(header)
		if collapsed:
			continue
		for line in lines:
			var lbl := Label.new()
			lbl.text = "  " + String(line)
			lbl.add_theme_color_override("font_color", Color.WHITE)
			_hud_box.add_child(lbl)

# 切换显示。toggle 自身不做密码校验——上游 KiteDebug 已经走完门禁。
func toggle_visible() -> void:
	_visible = not _visible
	_root.visible = _visible
	# 收起时持久化几何，便于跨会话保留
	if not _visible:
		_save_geometry()

func is_overlay_visible() -> bool:
	return _visible

func _save_geometry() -> void:
	# Phase 1 没有可拖动子窗口：position/size 暂保留默认；后续 phase 接入再写真实值
	_Persistence.save_overlay({
		"position": _root.position,
		"size": _root.size,
		"collapsed": not _visible,
	})
