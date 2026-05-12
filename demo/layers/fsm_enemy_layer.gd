extends "res://framework/core/layer.gd"

const _KiteStateScript := preload("res://framework/fsm/state.gd")

class ChaseState extends _KiteStateScript:
	var sprite: Node2D = null
	var speed: float = 80.0
	func _on_update(d: float) -> void:
		if sprite == null or not is_instance_valid(sprite):
			return
		sprite.position.x += speed * d
		if sprite.position.x > 600:
			sprite.position.x = 40

class AttackState extends _KiteStateScript:
	var enemy_ref: WeakRef = null
	var sprite: Node2D = null
	func _on_enter(_prev, _args) -> void:
		var enemy: RefCounted = enemy_ref.get_ref() if enemy_ref != null else null
		if enemy == null:
			return
		if sprite == null or not is_instance_valid(sprite):
			return
		enemy.tween()\
			.to_vec2(sprite.set_scale, Vector2(1.2, 1.2), Vector2(1.0, 1.0), 0.2)\
			.then(func(): pass)\
			.play()

class PauseMenuState extends _KiteStateScript:
	pass

class HudOverlayState extends _KiteStateScript:
	func _init() -> void:
		transparent_update = true

var _sprite: Node2D = null
var _stack_label: Label = null
var _fsm: RefCounted = null

func _init(p_parent: RefCounted, sprite: Node2D, stack_label: Label) -> void:
	super._init(p_parent)
	node.name = "FsmEnemyLayer"
	_sprite = sprite
	_stack_label = stack_label

func _on_init() -> void:
	_fsm = fsm()
	_fsm.add_state_callable(&"idle",
		func(_prev, _args): KiteLog.info(&"demo_fsm", "enter idle"),
		func(_d): pass,
		func(_next): pass)
	var chase := ChaseState.new()
	chase.sprite = _sprite
	_fsm.add_state(&"chase", chase)
	var atk := AttackState.new()
	atk.enemy_ref = weakref(self)
	atk.sprite = _sprite
	_fsm.add_state(&"attack", atk)
	_fsm.add_state(&"pause_menu", PauseMenuState.new())
	_fsm.add_state(&"hud_overlay", HudOverlayState.new())
	_fsm.start(&"idle")
	EventBus.subscribe(&"demo.spawn_enemy", _on_spawn_request)
	_refresh_stack()

func _on_destroy() -> void:
	EventBus.unsubscribe(&"demo.spawn_enemy", _on_spawn_request)

func go(state_id: StringName) -> void:
	_fsm.change_state(state_id)
	_refresh_stack()

func push(state_id: StringName) -> void:
	_fsm.push_state(state_id)
	_refresh_stack()

func pop() -> void:
	_fsm.pop_state()
	_refresh_stack()

func _on_spawn_request(_payload: Dictionary) -> void:
	KiteLog.info(&"demo_fsm", "spawn_enemy via DebugConsole")
	var clone := Sprite2D.new()
	clone.texture = preload("res://icon.svg")
	clone.scale = Vector2(0.1, 0.1)
	clone.position = Vector2(40, randf_range(40, 480))
	self.node.add_child(clone)

func _refresh_stack() -> void:
	if _stack_label == null or not is_instance_valid(_stack_label):
		return
	var depth: int = _fsm.stack_depth()
	var top: StringName = _fsm.current_state_id()
	_stack_label.text = "FSM stack depth=%d top=%s" % [depth, String(top)]
