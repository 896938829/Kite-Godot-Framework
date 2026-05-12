# AUTO-GENERATED. Do not edit.
# autoload: DataTableBootstrap. 必须在 DataTableManager 之后加载。
extends Node

func _ready() -> void:
	DataTableManager.register_row_factory(&"equipment", EquipmentRow.from_dict)
	DataTableManager.register_row_factory(&"monster", MonsterRow.from_dict)
	DataTableManager.register_row_factory(&"demo_item", DemoItemRow.from_dict)
