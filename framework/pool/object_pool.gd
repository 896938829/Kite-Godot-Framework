# 通用对象池：复用对象避免频繁 new/free，降低 GC 压力。
# 适用于子弹、特效、UI 弹窗等高频创建销毁的对象。
class_name ObjectPool extends RefCounted

var _factory: Callable        # 工厂回调：池空时调用以创建新对象
var _reset: Callable          # 重置回调（可选）：release 时调用，把对象状态归零
var _idle: Array = []         # 空闲列表：可被 acquire 复用
var _active: Dictionary = {}  # 活跃表：{ obj -> true }，O(1) 查询/删除
var max_size: int = -1        # 空闲池上限，-1 表示不限。超出时直接销毁不回收

# factory 必填；reset 可选；prewarm 预创建数量；p_max 空闲上限
func _init(factory: Callable, reset: Callable = Callable(),
		   prewarm: int = 0, p_max: int = -1) -> void:
	_factory = factory
	_reset = reset
	max_size = p_max
	# 预热：提前创建对象，避开运行时首次 acquire 的卡顿
	for i in prewarm:
		_idle.append(_factory.call())

# 取出一个对象。空闲池非空则复用，否则现造
func acquire() -> Object:
	var o: Object
	if _idle.is_empty():
		o = _factory.call()
	else:
		o = _idle.pop_back()   # 后进先出，缓存局部性更好
	_active[o] = true
	return o

# 归还对象。要求对象是本池发出的（防止外部乱归还）
func release(o: Object) -> void:
	if not _active.has(o):
		push_error("ObjectPool.release: unknown object %s" % o)
		return
	_active.erase(o)
	if _reset.is_valid():
		_reset.call(o)
	# 超过空闲上限：销毁不回收，避免池无限增长占用内存
	if max_size >= 0 and _idle.size() >= max_size:
		_free_obj(o)
	else:
		_idle.append(o)

# 销毁所有对象（活跃 + 空闲），通常在场景切换时调用
func clear() -> void:
	for o: Object in _idle:
		_free_obj(o)
	for o: Object in _active.keys():
		_free_obj(o)
	_idle.clear()
	_active.clear()

# Node 走 queue_free 由场景树释放；RefCounted 无需显式释放——
# clear() 末尾 _idle.clear() / _active.clear() 会移除最后引用，引用计数自然归零。
func _free_obj(o: Object) -> void:
	if o is Node:
		(o as Node).queue_free()
