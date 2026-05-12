extends Singleton

var _data: Dictionary = {}

func _on_init() -> void:
	KiteLog.info(&"demo_save", "save system created")

func _on_destroy() -> void:
	KiteLog.info(&"demo_save", "save system destroyed (data dropped)")

func set_kv(key: StringName, value: Variant) -> void:
	_data[key] = value

func get_kv(key: StringName) -> Variant:
	return _data.get(key)

func snapshot() -> Dictionary:
	return _data.duplicate()
