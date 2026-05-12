extends "res://demo/common/sub_demo_base.gd"

const _TweenDemoLayer := preload("res://demo/layers/tween_demo_layer.gd")
const _KiteEasing := preload("res://framework/tween/easing.gd")
const _KiteTween := preload("res://framework/tween/tween.gd")

@onready var _sprite: Sprite2D = $World/Sprite
@onready var _opt_ease: OptionButton = $Layout/Bar/OptEase
@onready var _cb_loop: CheckBox = $Layout/Bar/CbLoop
@onready var _cb_yoyo: CheckBox = $Layout/Bar/CbYoyo
@onready var _opt_base: OptionButton = $Layout/Bar/OptBase

func _build_demo() -> void:
	demo_root_layer = _TweenDemoLayer.new(root, _sprite)
	_opt_ease.clear()
	for name in _KiteEasing.Ease.keys():
		_opt_ease.add_item(name, _KiteEasing.Ease[name])
	_opt_ease.select(_KiteEasing.Ease.QUAD_OUT)
	_opt_ease.item_selected.connect(_on_ease_selected)
	_opt_base.clear()
	_opt_base.add_item("UPDATE", _KiteTween.TimeBase.UPDATE)
	_opt_base.add_item("PHYSICS", _KiteTween.TimeBase.PHYSICS)
	_opt_base.add_item("REALTIME", _KiteTween.TimeBase.REALTIME)
	_opt_base.item_selected.connect(_on_base_selected)
	_cb_loop.toggled.connect(_on_loop_toggled)
	_cb_yoyo.toggled.connect(_on_yoyo_toggled)

func _on_ease_selected(idx: int) -> void:
	if demo_root_layer != null:
		demo_root_layer.set_ease(_opt_ease.get_item_id(idx))

func _on_base_selected(idx: int) -> void:
	if demo_root_layer != null:
		demo_root_layer.set_base(_opt_base.get_item_id(idx))

func _on_loop_toggled(b: bool) -> void:
	if demo_root_layer != null: demo_root_layer.set_loop(b)

func _on_yoyo_toggled(b: bool) -> void:
	if demo_root_layer != null: demo_root_layer.set_yoyo(b)

func _on_btn_play_pressed() -> void:
	if demo_root_layer != null: demo_root_layer.play_sequence()

func _on_btn_cancel_pressed() -> void:
	if demo_root_layer != null: demo_root_layer.cancel_last()
