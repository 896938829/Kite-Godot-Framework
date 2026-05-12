extends "res://framework/core/layer.gd"

const _EV := &"demo.eventbus.hello"
const _EV_TICK := &"demo.eventbus.tick"

var label: Label = null
var hits: int = 0
var tag_name: String = ""

func _init(p_parent: RefCounted, p_label: Label, p_tag: String) -> void:
	super._init(p_parent)
	label = p_label
	tag_name = p_tag
	node.name = "Subscriber_%s" % p_tag

func _on_init() -> void:
	EventBus.subscribe(_EV, _on_hello)
	EventBus.subscribe(_EV_TICK, _on_tick)
	_refresh()

func _on_destroy() -> void:
	EventBus.unsubscribe(_EV, _on_hello)
	EventBus.unsubscribe(_EV_TICK, _on_tick)

func _on_hello(payload: String) -> void:
	hits += 1
	_refresh()
	KiteLog.info(&"demo_eb", "[%s] got hello: %s" % [tag_name, payload])

func _on_tick(_payload: int) -> void:
	hits += 1
	_refresh()

func _refresh() -> void:
	if label != null and is_instance_valid(label):
		label.text = "Subscriber %s — hits=%d" % [tag_name, hits]
