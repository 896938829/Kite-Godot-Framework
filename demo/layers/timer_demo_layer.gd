extends "res://framework/core/layer.gd"

const _TimerScript := preload("res://framework/timer/timer.gd")

var _log_list: ItemList = null
var _time_base: int = _TimerScript.TimeBase.UPDATE
var _t0_ms: int = 0
var _seq: int = 0

func _init(p_parent: RefCounted, log_list: ItemList) -> void:
	super._init(p_parent)
	node.name = "TimerDemoLayer"
	_log_list = log_list

func _on_init() -> void:
	_t0_ms = Time.get_ticks_msec()

func set_time_base(base: int) -> void:
	_time_base = base

func delay_once(seconds: float) -> void:
	_seq += 1
	var n: int = _seq
	delay(seconds, func(): _record("delay#%d %.2fs" % [n, seconds]), _time_base)

func every_n(seconds: float, count: int) -> void:
	_seq += 1
	var n: int = _seq
	every(seconds, func(): _record("every#%d step %.2fs" % [n, seconds]), count, _time_base)

func _record(s: String) -> void:
	if _log_list == null or not is_instance_valid(_log_list):
		return
	var elapsed: float = (Time.get_ticks_msec() - _t0_ms) / 1000.0
	var base_str: String = ["UPDATE", "PHYSICS", "REALTIME"][_time_base]
	_log_list.add_item("[t=%6.2fs base=%s] %s" % [elapsed, base_str, s])
	if _log_list.item_count > 200:
		_log_list.remove_item(0)
