extends "res://framework/core/layer.gd"

const _Subscriber := preload("res://demo/layers/eventbus_subscriber_layer.gd")
const _EV := &"demo.eventbus.hello"
const _EV_TICK := &"demo.eventbus.tick"

var _label_a: Label
var _label_b: Label
var _label_extra: Label
var _sub_a: RefCounted = null
var _sub_b: RefCounted = null
var _extra_subscribed: bool = false
var _extra_hits: int = 0

func _init(p_parent: RefCounted, label_a: Label, label_b: Label, label_extra: Label) -> void:
	super._init(p_parent)
	node.name = "EventbusDemoLayer"
	_label_a = label_a
	_label_b = label_b
	_label_extra = label_extra

func _on_init() -> void:
	_sub_a = _Subscriber.new(self, _label_a, "A")
	_sub_b = _Subscriber.new(self, _label_b, "B")
	EventBus.subscribe(_EV_TICK, _on_tick_inject)

func _on_destroy() -> void:
	EventBus.unsubscribe(_EV_TICK, _on_tick_inject)
	EventBus.clear(_EV)
	EventBus.clear(_EV_TICK)

func emit_hello() -> void:
	EventBus.emit(_EV, ["hello world"])

func emit_tick() -> void:
	EventBus.emit(_EV_TICK, [Time.get_ticks_msec()])

func free_subscriber_a() -> void:
	if _sub_a != null:
		_sub_a.remove()
		_sub_a = null
		if _label_a != null and is_instance_valid(_label_a):
			_label_a.text = "Subscriber A — (已 free)"

func reset() -> void:
	EventBus.clear(_EV)
	EventBus.clear(_EV_TICK)
	if _sub_a != null:
		_sub_a.remove()
		_sub_a = null
	if _sub_b != null:
		_sub_b.remove()
		_sub_b = null
	if _label_extra != null and is_instance_valid(_label_extra):
		_label_extra.text = "Extra subscriber — (未注入)"
	_extra_subscribed = false
	_extra_hits = 0
	_sub_a = _Subscriber.new(self, _label_a, "A")
	_sub_b = _Subscriber.new(self, _label_b, "B")
	EventBus.subscribe(_EV_TICK, _on_tick_inject)

func _on_tick_inject(_ts: int) -> void:
	if _extra_subscribed:
		return
	_extra_subscribed = true
	EventBus.subscribe(_EV_TICK, _on_extra)
	if _label_extra != null and is_instance_valid(_label_extra):
		_label_extra.text = "Extra subscriber — 注入完成；下一次 tick 才会接收"

func _on_extra(_ts: int) -> void:
	_extra_hits += 1
	if _label_extra != null and is_instance_valid(_label_extra):
		_label_extra.text = "Extra subscriber — hits=%d" % _extra_hits
