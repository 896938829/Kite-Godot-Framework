extends Node

const _LayerRoot := preload("res://framework/core/layer_root.gd")

const _SUB_PATHS := {
	&"eventbus":  "res://demo/subs/demo_eventbus.tscn",
	&"singleton": "res://demo/subs/demo_singleton.tscn",
	&"pool":      "res://demo/subs/demo_pool.tscn",
	&"timer":     "res://demo/subs/demo_timer.tscn",
	&"fsm":       "res://demo/subs/demo_fsm.tscn",
	&"tween":     "res://demo/subs/demo_tween.tscn",
	&"datatable": "res://demo/subs/demo_datatable.tscn",
	&"log":       "res://demo/subs/demo_log.tscn",
}

var root: RefCounted = null

func _ready() -> void:
	root = _LayerRoot.new(self)
	DebugLayerView.set_root(root)
	_enable_profile()
	_register_hud_metrics()
	_register_runtime_commands()

func _exit_tree() -> void:
	DebugLayerView.set_root(null)
	_unregister_hud_metrics()
	_unregister_runtime_commands()
	if root != null:
		root.remove()
		root = null

func _enable_profile() -> void:
	KiteProfile.enable()
	KiteProfile.set_layer_tracking(true)
	KiteProfile.set_period(KiteProfile.Period.PER_60S)

func _register_hud_metrics() -> void:
	DebugHUD.register_metric(&"demo_layer_count",
		Callable(self, "_metric_layer_count"),
		{"format": "LAYERS %d", "group": &"demo", "refresh_hz": 2.0})
	DebugHUD.register_metric(&"demo_singleton_count",
		Callable(self, "_metric_singleton_count"),
		{"format": "SINGLETONS %d", "group": &"demo", "refresh_hz": 2.0})
	DebugHUD.register_metric(&"demo_pool_active",
		Callable(self, "_metric_pool_active"),
		{"format": "POOL_ACTIVE %d", "group": &"demo", "refresh_hz": 4.0})

func _unregister_hud_metrics() -> void:
	DebugHUD.unregister_metric(&"demo_layer_count")
	DebugHUD.unregister_metric(&"demo_singleton_count")
	DebugHUD.unregister_metric(&"demo_pool_active")

func _register_runtime_commands() -> void:
	DebugConsole.unregister_runtime(&"demo_spawn_enemy")
	DebugConsole.register_runtime(&"demo_spawn_enemy", &"demo.spawn_enemy",
		[], "FSM 子 demo 内多 spawn 一个敌人")

func _unregister_runtime_commands() -> void:
	DebugConsole.unregister_runtime(&"demo_spawn_enemy")

func _metric_layer_count() -> int:
	return DebugLayerView.snapshot().size()

func _metric_singleton_count() -> int:
	var tree: SceneTree = get_tree()
	if tree == null:
		return 0
	var reg: Node = tree.root.get_node_or_null("SingletonRegistry")
	if reg == null:
		return 0
	var live: Variant = reg.get("_live")
	if live is Array:
		return (live as Array).size()
	return 0

func _metric_pool_active() -> int:
	var tree: SceneTree = get_tree()
	if tree == null:
		return 0
	var pm: Node = tree.root.get_node_or_null("PoolManager")
	if pm == null:
		return 0
	var pools: Variant = pm.get("_pools")
	if not pools is Dictionary:
		return 0
	var total: int = 0
	for p in (pools as Dictionary).values():
		var active: Variant = p.get("_active")
		if active is Dictionary:
			total += (active as Dictionary).size()
	return total

func _on_btn_eventbus_pressed() -> void:  _go(&"eventbus")
func _on_btn_singleton_pressed() -> void: _go(&"singleton")
func _on_btn_pool_pressed() -> void:      _go(&"pool")
func _on_btn_timer_pressed() -> void:     _go(&"timer")
func _on_btn_fsm_pressed() -> void:       _go(&"fsm")
func _on_btn_tween_pressed() -> void:     _go(&"tween")
func _on_btn_datatable_pressed() -> void: _go(&"datatable")
func _on_btn_log_pressed() -> void:       _go(&"log")

func _go(key: StringName) -> void:
	var path: String = _SUB_PATHS.get(key, "")
	if path.is_empty():
		KiteLog.error(&"demo", "unknown sub: %s" % key)
		return
	get_tree().change_scene_to_file(path)
