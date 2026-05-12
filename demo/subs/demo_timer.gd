extends "res://demo/common/sub_demo_base.gd"

const _TimerDemoLayer := preload("res://demo/layers/timer_demo_layer.gd")
const _KiteTimer := preload("res://framework/timer/timer.gd")

@onready var _log_list: ItemList = $Layout/LogList
@onready var _opt_base: OptionButton = $Layout/Bar/OptBase
@onready var _time_scale_slider: HSlider = $Layout/Bar2/TimeScale
@onready var _time_scale_label: Label = $Layout/Bar2/TimeScaleLabel

func _build_demo() -> void:
	demo_root_layer = _TimerDemoLayer.new(root, _log_list)
	_opt_base.clear()
	_opt_base.add_item("UPDATE", _KiteTimer.TimeBase.UPDATE)
	_opt_base.add_item("PHYSICS", _KiteTimer.TimeBase.PHYSICS)
	_opt_base.add_item("REALTIME", _KiteTimer.TimeBase.REALTIME)
	_opt_base.item_selected.connect(_on_base_selected)
	_time_scale_slider.value_changed.connect(_on_time_scale)

func _on_base_selected(idx: int) -> void:
	if demo_root_layer != null:
		demo_root_layer.set_time_base(_opt_base.get_item_id(idx))

func _on_time_scale(v: float) -> void:
	Engine.time_scale = v
	_time_scale_label.text = "time_scale=%.2f" % v

func _on_btn_delay_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.delay_once(1.0)

func _on_btn_every_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.every_n(0.5, 8)

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	super._exit_tree()
