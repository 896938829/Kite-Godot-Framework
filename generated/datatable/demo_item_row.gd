# AUTO-GENERATED from res://data/demo_item.csv. Do not edit.
class_name DemoItemRow extends RefCounted

var id: int = 0
var name: String = ""
var kind: StringName = &""
var price: float = 0.0
var enabled: bool = false
var size: Vector2 = Vector2.ZERO
var pos: Vector3 = Vector3.ZERO
var color: Color = Color.BLACK
var tags: Array[StringName] = ([] as Array[StringName])
var slots: Array[int] = ([] as Array[int])

static func from_dict(d: Dictionary) -> DemoItemRow:
	var r := DemoItemRow.new()
	r.id = int(d.get(&"id", 0))
	r.name = String(d.get(&"name", ""))
	r.kind = StringName(d.get(&"kind", &""))
	r.price = float(d.get(&"price", 0.0))
	r.enabled = bool(d.get(&"enabled", false))
	r.size = (d.get(&"size", Vector2.ZERO)) as Vector2
	r.pos = (d.get(&"pos", Vector3.ZERO)) as Vector3
	r.color = (d.get(&"color", Color.BLACK)) as Color
	r.tags = (d.get(&"tags", ([] as Array[StringName]))) as Array[StringName]
	r.slots = (d.get(&"slots", ([] as Array[int]))) as Array[int]
	return r
