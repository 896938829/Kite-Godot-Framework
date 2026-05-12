extends "res://framework/core/layer.gd"

const _RELOAD_EV := &"datatable.reloaded"

var _list_equip: ItemList
var _list_monster: ItemList
var _list_demo: ItemList
var _status_label: Label

func _init(p_parent: RefCounted,
		list_equip: ItemList, list_monster: ItemList, list_demo: ItemList,
		status_label: Label) -> void:
	super._init(p_parent)
	node.name = "DatatableDemoLayer"
	_list_equip = list_equip
	_list_monster = list_monster
	_list_demo = list_demo
	_status_label = status_label

func _on_init() -> void:
	EventBus.subscribe(_RELOAD_EV, _on_reloaded)
	_refill_all()

func _on_destroy() -> void:
	EventBus.unsubscribe(_RELOAD_EV, _on_reloaded)

func reload_demo_item() -> void:
	DataTableManager.reload(&"demo_item")

func filter_demo_rare_enabled() -> void:
	var t: RefCounted = DataTableManager.get_table(&"demo_item")
	if t == null:
		return
	var rows: Array = t.filter(func(r):
		var tags: Array = r.tags as Array
		return (r.enabled as bool) and tags.has(&"rare"))
	_list_demo.clear()
	for r in rows:
		_list_demo.add_item(_fmt_demo_item(r))
	_status_label.text = "filter: enabled && tags has rare → %d 行" % rows.size()

func _on_reloaded(id: StringName) -> void:
	_status_label.text = "reloaded: %s @ %s" % [String(id), Time.get_time_string_from_system()]
	_refill_all()

func _refill_all() -> void:
	_fill_list(_list_equip, &"equipment", func(r): return "%d  %s  hp=%d  tags=%s" % [r.id, r.name, r.hp, str(r.tags)])
	_fill_list(_list_monster, &"monster", func(r): return "%d  %s  hp=%d  speed=%.2f" % [r.id, r.name, r.hp, r.speed])
	_fill_list(_list_demo, &"demo_item", Callable(self, "_fmt_demo_item"))

func _fill_list(list: ItemList, id: StringName, fmt: Callable) -> void:
	if list == null or not is_instance_valid(list):
		return
	var t: RefCounted = DataTableManager.get_table(id)
	if t == null:
		list.clear()
		list.add_item("(table %s 未加载)" % id)
		return
	list.clear()
	for r in t.all():
		list.add_item(fmt.call(r))

func _fmt_demo_item(r: RefCounted) -> String:
	return "%d %s kind=%s price=%.2f enabled=%s size=%s pos=%s color=%s tags=%s slots=%s" % [
		r.id, r.name, String(r.kind), r.price, str(r.enabled),
		str(r.size), str(r.pos), str(r.color), str(r.tags), str(r.slots)]
