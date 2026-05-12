extends "res://demo/common/sub_demo_base.gd"

const _SingletonDemoLayer := preload("res://demo/layers/singleton_demo_layer.gd")

@onready var _key_edit: LineEdit = $Layout/KvBar/KeyEdit
@onready var _val_edit: LineEdit = $Layout/KvBar/ValEdit
@onready var _result_label: Label = $Layout/GetResult
@onready var _state_label: Label = $Layout/StateLabel

func _build_demo() -> void:
	demo_root_layer = _SingletonDemoLayer.new(root, _state_label)

func _on_btn_set_pressed() -> void:
	if demo_root_layer == null: return
	demo_root_layer.set_kv(_key_edit.text, _val_edit.text)

func _on_btn_get_pressed() -> void:
	if demo_root_layer == null: return
	_result_label.text = "Get(%s) = %s" % [_key_edit.text, demo_root_layer.get_kv(_key_edit.text)]

func _on_btn_destroy_pressed() -> void:
	if demo_root_layer == null: return
	demo_root_layer.destroy_singleton()
