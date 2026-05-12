# 单例注册中心。注册为 autoload `SingletonRegistry`。
# 维护所有 Singleton 子类的实例，并由 LayerRoot 每帧驱动统一 tick。
extends Node

# 显式 preload 避免依赖 class_name 全局索引（避免循环/解析顺序问题）
const Singleton = preload("res://framework/singleton/singleton.gd")

# 实例索引：{ Script -> 实例 }，保证每个子类只有一份
var _instances: Dictionary = {}
# 活跃列表：tick 遍历用，比 Dictionary.values() 更快、顺序稳定
var _live: Array[Singleton] = []

# 取或创建。Singleton.get_instance() 内部会走这里
func get_or_create(script: GDScript) -> Singleton:
	var inst: Singleton = _instances.get(script)
	if inst == null:
		inst = script.new()
		_instances[script] = inst
		_register(inst)
	return inst

# 加入活跃列表并触发 _on_init（创建即初始化）
func _register(s: Singleton) -> void:
	_live.append(s)
	s._on_init()

# 销毁单例：先标记死亡阻止后续 tick，再触发 _on_destroy，最后从两个表里清除
func _unregister(s: Singleton) -> void:
	s._alive = false
	s._on_destroy()
	_live.erase(s)
	for k: GDScript in _instances.keys():
		if _instances[k] == s:
			_instances.erase(k)
			break

# --- 三个 tick 入口：由 LayerRoot 在 _process / _physics_process 中调用 ---

func tick_update(d: float) -> void:
	for s: Singleton in _live.duplicate():
		if s._alive and not s.paused:
			s._on_update(d)

func tick_late(d: float) -> void:
	for s: Singleton in _live.duplicate():
		if s._alive and not s.paused:
			s._on_late_update(d)

func tick_physics(d: float) -> void:
	for s: Singleton in _live.duplicate():
		if s._alive and not s.paused:
			s._on_physics_update(d)

# 退出场景树时统一销毁所有单例，倒序遍历避免依赖问题
func _exit_tree() -> void:
	for i in range(_live.size() - 1, -1, -1):
		var s: Singleton = _live[i]
		s._alive = false
		s._on_destroy()
	_live.clear()
	_instances.clear()
