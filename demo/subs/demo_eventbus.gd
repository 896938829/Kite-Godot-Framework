extends "res://demo/common/sub_demo_base.gd"

const _EventbusDemoLayer := preload("res://demo/layers/eventbus_demo_layer.gd")

@onready var _label_a: Label = $Layout/SubLabels/LabelA
@onready var _label_b: Label = $Layout/SubLabels/LabelB
@onready var _label_extra: Label = $Layout/SubLabels/LabelExtra

func _build_demo() -> void:
	demo_root_layer = _EventbusDemoLayer.new(root, _label_a, _label_b, _label_extra)

func _on_btn_emit_hello_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.emit_hello()

func _on_btn_emit_tick_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.emit_tick()

func _on_btn_free_a_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.free_subscriber_a()

func _on_btn_reset_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.reset()
