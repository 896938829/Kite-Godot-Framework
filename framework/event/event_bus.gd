# 全局事件总线：基于 StringName 标识的发布/订阅。注册为 autoload `EventBus`。
# 解耦模块：发布方不需要知道谁监听，订阅方不需要知道谁发布。
extends Node

# 订阅表：{ id(StringName) -> Array[Callable] }
var _subs: Dictionary = {}

# 订阅事件。同一个回调重复订阅会被去重，保证只触发一次。
func subscribe(id: StringName, cb: Callable) -> void:
	var arr: Array = _subs.get(id, [])
	if arr.has(cb):
		return
	arr.append(cb)
	_subs[id] = arr

# 取消订阅。列表清空后顺手把 id 项也删除，避免字典膨胀。
func unsubscribe(id: StringName, cb: Callable) -> void:
	if not _subs.has(id):
		return
	var arr: Array = _subs[id]
	arr.erase(cb)
	if arr.is_empty():
		_subs.erase(id)

# 发布事件。args 数组按位置传给每个回调。
func emit(id: StringName, args: Array = []) -> void:
	if not _subs.has(id):
		return
	# 关键：先复制订阅列表再迭代。回调内可能 subscribe/unsubscribe，
	# 直接迭代原数组会破坏迭代器或漏掉/重复触发。
	var snapshot: Array = (_subs[id] as Array).duplicate()
	for cb: Callable in snapshot:
		# 回调对应的对象已释放（如 Node queue_free），自动清理悬挂回调
		if not cb.is_valid():
			if _subs.has(id):
				(_subs[id] as Array).erase(cb)
			continue
		# 对象仍存活但已排队销毁（queue_free 后同帧内 is_valid 仍为 true），
		# 此时调用方法可能触发无效状态，跳过并清理。
		var obj: Object = cb.get_object()
		if obj is Node and (obj as Node).is_queued_for_deletion():
			if _subs.has(id):
				(_subs[id] as Array).erase(cb)
			continue
		# 仅在 debug 构建时检查参数数量，发布版避免反射开销
		if OS.is_debug_build():
			var expected: int = cb.get_argument_count()
			if expected != args.size():
				push_error("EventBus[%s]: arg count %d vs %d expected (%s)" % [
					id, args.size(), expected, cb,
				])
				continue
		cb.callv(args)

# 清除某个事件的所有订阅
func clear(id: StringName) -> void:
	_subs.erase(id)

# 清空整个总线（场景切换/测试隔离时常用）
func clear_all() -> void:
	_subs.clear()
