# AUTO-GENERATED from res://data/monster.csv. Do not edit.
class_name MonsterRow extends RefCounted

var id: int = 0
var name: String = ""
var hp: int = 0
var speed: float = 0.0

static func from_dict(d: Dictionary) -> MonsterRow:
	var r := MonsterRow.new()
	r.id = int(d.get(&"id", 0))
	r.name = String(d.get(&"name", ""))
	r.hp = int(d.get(&"hp", 0))
	r.speed = float(d.get(&"speed", 0.0))
	return r
