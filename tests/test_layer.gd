extends RefCounted

const TestHelpers := preload("res://tests/test_helpers.gd")
const LayerScript := preload("res://framework/core/layer.gd")

class _TestLayer extends LayerScript:
	var trace: Array

	func _on_init() -> void:
		if trace != null:
			trace.append(["init", String(node.name)])

	func _on_update(_d: float) -> void:
		trace.append(["update", String(node.name)])

	func _on_late_update(_d: float) -> void:
		trace.append(["late", String(node.name)])

	func _on_physics_update(_d: float) -> void:
		trace.append(["physics", String(node.name)])

	func _on_destroy() -> void:
		trace.append(["destroy", String(node.name)])

func _make_node(n: String) -> Node:
	var x := Node.new()
	x.name = n
	return x

func test_attach_adds_node_as_child(t: TestHelpers) -> void:
	var root: Object = _TestLayer.new(null, _make_node("root"))
	var child: Object = _TestLayer.new(root, _make_node("child"))
	t.assert_eq(root.children.size(), 1)
	t.assert_eq(root.children[0], child)
	t.assert_eq(child.parent, root)
	t.assert_eq(child.node.get_parent(), root.node)

func test_update_top_down(t: TestHelpers) -> void:
	var trace: Array = []
	var root: Object = _TestLayer.new(null, _make_node("root"))
	root.trace = trace
	var child: Object = _TestLayer.new(root, _make_node("child"))
	child.trace = trace
	# 首次 tick 触发 _on_init（延迟初始化），消耗掉 init 事件
	root._tick_update(0.0)
	trace.clear()
	root._tick_update(0.1)
	t.assert_eq(trace, [["update", "root"], ["update", "child"]])

func test_late_update_bottom_up(t: TestHelpers) -> void:
	var trace: Array = []
	var root: Object = _TestLayer.new(null, _make_node("root"))
	root.trace = trace
	var child: Object = _TestLayer.new(root, _make_node("child"))
	child.trace = trace
	# 首次 tick 触发 _on_init（延迟初始化），消耗掉 init 事件
	root._tick_late(0.0)
	trace.clear()
	root._tick_late(0.1)
	t.assert_eq(trace, [["late", "child"], ["late", "root"]])

func test_physics_top_down(t: TestHelpers) -> void:
	var trace: Array = []
	var root: Object = _TestLayer.new(null, _make_node("root"))
	root.trace = trace
	var child: Object = _TestLayer.new(root, _make_node("child"))
	child.trace = trace
	# 首次 tick 触发 _on_init（延迟初始化），消耗掉 init 事件
	root._tick_physics(0.0)
	trace.clear()
	root._tick_physics(0.1)
	t.assert_eq(trace, [["physics", "root"], ["physics", "child"]])

func test_paused_skips_subtree(t: TestHelpers) -> void:
	var trace: Array = []
	var root: Object = _TestLayer.new(null, _make_node("root"))
	root.trace = trace
	var child: Object = _TestLayer.new(root, _make_node("child"))
	child.trace = trace
	trace.clear()
	root.paused = true
	root._tick_update(0.1)
	t.assert_eq(trace.size(), 0)

func test_remove_walks_leaf_first(t: TestHelpers) -> void:
	var trace: Array = []
	var root_node := _make_node("root")
	var root: Object = _TestLayer.new(null, root_node)
	root.trace = trace
	var child_node := _make_node("child")
	var child: Object = _TestLayer.new(root, child_node)
	child.trace = trace
	trace.clear()
	root.remove()
	t.assert_eq(trace, [["destroy", "child"], ["destroy", "root"]])
	t.assert_false(root._alive)
	t.assert_false(child._alive)

func test_remove_is_idempotent(t: TestHelpers) -> void:
	var trace: Array = []
	var root: Object = _TestLayer.new(null, _make_node("root"))
	root.trace = trace
	trace.clear()
	root.remove()
	root.remove()
	t.assert_eq(trace, [["destroy", "root"]])
