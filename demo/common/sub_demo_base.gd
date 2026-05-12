class_name SubDemoBase extends Node

const _LayerRoot := preload("res://framework/core/layer_root.gd")

var root: RefCounted = null
var demo_root_layer: RefCounted = null

func _ready() -> void:
	root = _LayerRoot.new(self)
	DebugLayerView.set_root(root)
	_build_demo()

func _exit_tree() -> void:
	DebugLayerView.set_root(null)
	if root != null:
		root.remove()
		root = null

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		_back_to_hub()

func _back_to_hub() -> void:
	get_tree().change_scene_to_file("res://demo/demo_hub.tscn")

func _on_pause_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.pause()

func _on_resume_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.resume()

func _on_remove_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.remove()
		demo_root_layer = null

func _build_demo() -> void:
	pass
