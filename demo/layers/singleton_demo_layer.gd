extends "res://framework/core/layer.gd"

const _SaveSystem := preload("res://demo/layers/demo_save_system.gd")

var _save: Object = null
var _label: Label

func _init(p_parent: RefCounted, label: Label) -> void:
	super._init(p_parent)
	node.name = "SingletonDemoLayer"
	_label = label

func _on_init() -> void:
	_save = Singleton.get_instance(_SaveSystem)
	_refresh_label()

func set_kv(k: String, v: String) -> void:
	if _save == null:
		_save = Singleton.get_instance(_SaveSystem)
	_save.set_kv(StringName(k), v)
	_refresh_label()

func get_kv(k: String) -> String:
	if _save == null:
		return "(no instance)"
	var v: Variant = _save.get_kv(StringName(k))
	return "(null)" if v == null else String(v)

func destroy_singleton() -> void:
	Singleton.destroy_instance(_SaveSystem)
	_save = null
	_refresh_label()

func _refresh_label() -> void:
	if _label == null or not is_instance_valid(_label):
		return
	if _save == null:
		_label.text = "Singleton: <destroyed>"
		return
	_label.text = "Singleton snapshot: %s" % str(_save.snapshot())
