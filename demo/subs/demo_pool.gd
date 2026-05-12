extends "res://demo/common/sub_demo_base.gd"

const _PoolDemoLayer := preload("res://demo/layers/pool_demo_layer.gd")

@onready var _world: Node2D = $World
@onready var _stats_label: Label = $Layout/StatsLabel
@onready var _max_slider: HSlider = $Layout/MaxBar/MaxSlider
@onready var _max_label: Label = $Layout/MaxBar/MaxValueLabel

func _build_demo() -> void:
	demo_root_layer = _PoolDemoLayer.new(root, _world, _stats_label,
		get_viewport().get_visible_rect().size)
	_max_slider.value_changed.connect(_on_max_changed)

func _on_btn_acquire1_pressed() -> void:
	if demo_root_layer != null: demo_root_layer.acquire(1)

func _on_btn_acquire10_pressed() -> void:
	if demo_root_layer != null: demo_root_layer.acquire(10)

func _on_btn_release_all_pressed() -> void:
	if demo_root_layer != null: demo_root_layer.release_all()

func _on_max_changed(v: float) -> void:
	_max_label.text = "max_size=%d" % int(v)
	if demo_root_layer != null:
		demo_root_layer.set_max_size(int(v))
