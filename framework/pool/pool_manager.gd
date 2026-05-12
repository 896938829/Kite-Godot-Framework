# 多池注册中心：用 StringName 索引多个 ObjectPool。注册为 autoload `PoolManager`。
# 例如：register(&"bullet", ...)、register(&"enemy", ...)，业务侧只用 id 取用。
extends Node

const ObjectPoolScript := preload("res://framework/pool/object_pool.gd")

# 池表：{ id(StringName) -> ObjectPool }
var _pools: Dictionary = {}

# 注册一个池。重复 id 不会覆盖（避免误清空已有对象），返回原池并报错
func register(id: StringName, factory: Callable, reset: Callable = Callable(),
			  prewarm: int = 0, max_size: int = -1) -> RefCounted:
	if _pools.has(id):
		push_error("PoolManager: pool [%s] already registered" % id)
		return _pools[id]
	var p := ObjectPoolScript.new(factory, reset, prewarm, max_size)
	_pools[id] = p
	return p

# 按 id 取池本身（用于精细操作，如 clear、查看 _idle/_active）
func get_pool(id: StringName) -> RefCounted:
	return _pools.get(id)

# 便捷转发：等价于 get_pool(id).acquire()
func acquire(id: StringName) -> Object:
	var p: RefCounted = _pools.get(id)
	if p == null:
		push_error("PoolManager: pool [%s] not registered" % id)
		return null
	return p.acquire()

# 便捷转发：等价于 get_pool(id).release(o)
func release(id: StringName, o: Object) -> void:
	var p: RefCounted = _pools.get(id)
	if p == null:
		push_error("PoolManager: pool [%s] not registered" % id)
		return
	p.release(o)

# 注销指定池：清空池内所有对象并从注册表移除
func unregister(id: StringName) -> void:
	var p: RefCounted = _pools.get(id)
	if p == null:
		push_error("PoolManager: pool [%s] not registered" % id)
		return
	p.clear()
	_pools.erase(id)

# 清空所有池并重置注册表，通常在场景切换时调用
func clear_all() -> void:
	for p: RefCounted in _pools.values():
		p.clear()
	_pools.clear()
