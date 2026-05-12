# 单例基类。用法：业务子类继承本类，通过 get_instance(MyClass) 获取唯一实例。
# 与 Godot autoload 的区别：autoload 必须是 Node 且写死在 project.godot；
# 本单例是 RefCounted，按需创建、可参与 SingletonRegistry 的统一 tick。
# 注意：方法名不能用 _get —— 与 Object._get(StringName) 虚函数签名冲突。
class_name Singleton
extends RefCounted

# 降级缓存：无 SceneTree（纯逻辑测试）时本地保存实例，保证 get_instance 始终返回同一份
static var _local_cache: Dictionary = {}

var _alive: bool = true     # 标记是否存活；销毁后 registry 跳过 tick
var paused: bool = false    # 暂停标志：true 时 registry 跳过本实例的 tick

# 取得（或创建）单例。优先走 SingletonRegistry，否则降级为本地单实例。
# 降级路径用于纯逻辑测试：无 SceneTree 时仍可独立使用。
static func get_instance(script: GDScript) -> Singleton:
	var reg: Node = _resolve_registry()
	if reg == null:
		# 无注册中心：本地缓存里取或建，触发 _on_init，但不参与统一 tick
		var cached: Singleton = _local_cache.get(script)
		if cached != null:
			return cached
		var inst: Singleton = script.new()
		_local_cache[script] = inst
		inst._on_init()
		return inst
	return reg.get_or_create(script) as Singleton

# 通过 autoload 名字定位 SingletonRegistry。autoload 节点挂在 SceneTree.root 下
static func _resolve_registry() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop
		if tree.root.has_node("SingletonRegistry"):
			return tree.root.get_node("SingletonRegistry")
	return null

# 销毁指定单例。优先走 Registry，否则清理本地缓存。
static func destroy_instance(script: GDScript) -> void:
	var reg: Node = _resolve_registry()
	if reg != null:
		var inst: Singleton = reg._instances.get(script)
		if inst != null:
			reg._unregister(inst)
		return
	var cached: Singleton = _local_cache.get(script)
	if cached != null:
		cached._alive = false
		cached._on_destroy()
		_local_cache.erase(script)

# 清除本地降级缓存（供测试 teardown 使用，避免用例间状态污染）
static func _clear_local_cache() -> void:
	for s: Singleton in _local_cache.values():
		s._alive = false
		s._on_destroy()
	_local_cache.clear()

# --- 生命周期钩子：子类按需 override ---
func _on_init() -> void: pass                          # 创建后立即调用一次
func _on_update(_delta: float) -> void: pass           # 每帧（_process）
func _on_late_update(_delta: float) -> void: pass      # 每帧后置（用于依赖 update 结果的逻辑）
func _on_physics_update(_delta: float) -> void: pass   # 物理帧（_physics_process）
func _on_destroy() -> void: pass                       # 销毁前调用一次
