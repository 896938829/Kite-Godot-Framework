# AUTO-GENERATED from res://data/equipment.csv. Do not edit.
class_name EquipmentRow extends RefCounted

var id: int = 0
var name: String = ""
var hp: int = 0
var tags: Array[StringName] = ([] as Array[StringName])

static func from_dict(d: Dictionary) -> EquipmentRow:
	var r := EquipmentRow.new()
	r.id = int(d.get(&"id", 0))
	r.name = String(d.get(&"name", ""))
	r.hp = int(d.get(&"hp", 0))
	r.tags = (d.get(&"tags", ([] as Array[StringName]))) as Array[StringName]
	return r
