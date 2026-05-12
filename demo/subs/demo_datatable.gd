extends "res://demo/common/sub_demo_base.gd"

const _DatatableDemoLayer := preload("res://demo/layers/datatable_demo_layer.gd")

@onready var _list_equip: ItemList = $Layout/Tabs/Equipment
@onready var _list_monster: ItemList = $Layout/Tabs/Monster
@onready var _list_demo: ItemList = $Layout/Tabs/DemoItem
@onready var _status: Label = $Layout/StatusLabel

func _build_demo() -> void:
	demo_root_layer = _DatatableDemoLayer.new(root, _list_equip, _list_monster, _list_demo, _status)

func _on_btn_reload_pressed() -> void:
	if demo_root_layer != null: demo_root_layer.reload_demo_item()

func _on_btn_filter_pressed() -> void:
	if demo_root_layer != null: demo_root_layer.filter_demo_rare_enabled()
