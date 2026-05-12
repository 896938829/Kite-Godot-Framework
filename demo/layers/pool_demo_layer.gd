extends "res://framework/core/layer.gd"

const _POOL_ID := &"demo_bullet"

var _stats_label: Label = null
var _world: Node2D = null
var _viewport_size: Vector2 = Vector2(1280, 720)
var _active: Dictionary = {}
var _prewarm: int = 20
var _max_size: int = 100

func _init(p_parent: RefCounted, world: Node2D, stats_label: Label, viewport: Vector2) -> void:
	super._init(p_parent)
	node.name = "PoolDemoLayer"
	_world = world
	_stats_label = stats_label
	_viewport_size = viewport

func _on_init() -> void:
	PoolManager.register(_POOL_ID,
		Callable(self, "_factory"),
		Callable(self, "_reset"),
		_prewarm, _max_size)
	_refresh_label()

func _on_update(_d: float) -> void:
	var to_release: Array = []
	for n in _active.keys():
		var node2d: Node2D = n
		if not is_instance_valid(node2d):
			to_release.append(n)
			continue
		var v: Vector2 = _active[n]
		node2d.position += v * _d * 60.0
		if node2d.position.x < -32 or node2d.position.x > _viewport_size.x + 32 \
				or node2d.position.y < -32 or node2d.position.y > _viewport_size.y + 32:
			to_release.append(n)
	for n in to_release:
		_release_one(n)
	_refresh_label()

func _on_destroy() -> void:
	for n in _active.keys():
		if is_instance_valid(n):
			PoolManager.release(_POOL_ID, n)
	_active.clear()
	PoolManager.unregister(_POOL_ID)

func acquire(n: int) -> void:
	for i in n:
		var bullet: Node = PoolManager.acquire(_POOL_ID)
		if bullet == null:
			continue
		var sprite: Node2D = bullet
		sprite.position = Vector2(40, 80 + (i * 12) % 480)
		var angle: float = randf_range(-0.3, 0.3)
		_active[bullet] = Vector2(cos(angle), sin(angle)) * 4.0
		_world.add_child(bullet)
	_refresh_label()

func release_all() -> void:
	for n in _active.keys():
		PoolManager.release(_POOL_ID, n)
	_active.clear()
	_refresh_label()

func set_max_size(m: int) -> void:
	_max_size = m
	release_all()
	PoolManager.unregister(_POOL_ID)
	PoolManager.register(_POOL_ID,
		Callable(self, "_factory"),
		Callable(self, "_reset"),
		_prewarm, _max_size)
	_refresh_label()

func _factory() -> Node:
	var s := Sprite2D.new()
	s.texture = preload("res://icon.svg")
	s.scale = Vector2(0.1, 0.1)
	return s

func _reset(o: Node) -> void:
	if not (o is Node2D):
		return
	var s: Node2D = o
	s.position = Vector2.ZERO
	s.modulate = Color.WHITE
	if s.get_parent() != null:
		s.get_parent().remove_child(s)

func _release_one(n: Node) -> void:
	_active.erase(n)
	PoolManager.release(_POOL_ID, n)

func _refresh_label() -> void:
	if _stats_label == null or not is_instance_valid(_stats_label):
		return
	var pool: RefCounted = PoolManager.get_pool(_POOL_ID)
	if pool == null:
		_stats_label.text = "(pool not registered)"
		return
	var idle_arr: Variant = pool.get("_idle")
	var idle: int = (idle_arr as Array).size() if idle_arr is Array else 0
	_stats_label.text = "Idle=%d Active=%d max_size=%d" % [idle, _active.size(), _max_size]
