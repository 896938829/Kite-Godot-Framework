# LayerRoot：Layer 树的根，负责把 Godot 帧循环转发到 Layer 树和 SingletonRegistry。
# 每帧驱动顺序：Singleton.update → Layer.update → Singleton.late → Layer.late，物理帧同理。
# 这是整个框架与 Godot 引擎对接的唯一入口。
extends "res://framework/core/layer.gd"

# 内嵌 Node 类：作为 root 的配对节点挂入场景树，借 Godot 的 _process 触发 tick
class _RootNode extends Node:
	# 弱引用回 LayerRoot：避免 Node↔RefCounted 强引用循环
	var root_ref: WeakRef = null
	# 缓存 SingletonRegistry 节点指针，避免每帧 get_node_or_null
	var _registry: Node = null

	func _get_registry() -> Node:
		if _registry != null and is_instance_valid(_registry):
			return _registry
		var loop: MainLoop = Engine.get_main_loop()
		if loop is SceneTree:
			_registry = (loop as SceneTree).root.get_node_or_null("SingletonRegistry")
		return _registry

	# 普通帧：先 Singleton update，再 Layer update；之后 Singleton late，再 Layer late
	# 顺序逻辑：单例提供全局服务，应早于业务逻辑刷新；late 阶段反过来依赖完整 update 结果
	func _process(d: float) -> void:
		var root: RefCounted = null
		if root_ref != null:
			root = root_ref.get_ref()
		if root == null:
			return
		var reg: Node = _get_registry()
		if reg != null:
			reg.tick_update(d)
		root._tick_update(d)
		if reg != null:
			reg.tick_late(d)
		root._tick_late(d)

	# 物理帧：固定步长，物理相关逻辑专用
	func _physics_process(d: float) -> void:
		var root: RefCounted = null
		if root_ref != null:
			root = root_ref.get_ref()
		if root == null:
			return
		var reg: Node = _get_registry()
		if reg != null:
			reg.tick_physics(d)
		root._tick_physics(d)

# host 是承载本框架的外部节点（通常是 main.gd 的 Node）。
# 创建一个内部 _RootNode 挂在 host 下，再用 super._init(null, _node) 把自己作为 Layer 根
func _init(host: Node) -> void:
	var n := _RootNode.new()
	n.root_ref = weakref(self)
	host.add_child(n)
	super._init(null, n)
