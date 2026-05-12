# KiteDebug Layer 树查看器（只读）。
#
# 数据模型：纯 static API，业务通过 `DebugLayerView.set_root(layer_root)` 注入根 Layer
# （通常在 main.gd 创建 LayerRoot 之后调一次）。
#
# 因为 Layer 继承 RefCounted、不发信号，"实时高亮" 用 snapshot 间帧 diff 实现：
#   - snapshot() 返回当前快照 Array[Dictionary]（含 instance_id 作稳定 key）
#   - diff(prev, curr) 返回 {added, removed}（按 instance_id 比对）
#   - UI 拿 diff 结果给对应行加临时高亮色，过几秒消退
#
# 不修改 Layer 源码、零侵入；缺点是新增/销毁有最大一帧 + refresh_hz 周期的延迟。
class_name DebugLayerView
extends RefCounted

# 当前注册的根 Layer（弱引用避免持有 RefCounted 导致回收延迟）
static var _root_ref: WeakRef = null

# --- 公共 API ---

# 注入根 Layer（业务在 main.gd 创建 LayerRoot 后调用）。
# 传 null 解除注册（如切场景时）。
static func set_root(root: RefCounted) -> void:
	if root == null:
		_root_ref = null
		return
	_root_ref = weakref(root)

static func get_root() -> RefCounted:
	if _root_ref == null:
		return null
	return _root_ref.get_ref()

static func has_root() -> bool:
	return get_root() != null

# 走根 → 叶前序遍历，返回扁平 Array[Dictionary]。
# 每行：{ id, name, depth, paused, alive, child_count, timer_count, fsm_count, tween_count }
# 未注册根返回空数组。
static func snapshot() -> Array:
	var out: Array = []
	var root: RefCounted = get_root()
	if root == null:
		return out
	_walk(root, 0, out)
	return out

# 递归收集
static func _walk(layer: RefCounted, depth: int, out: Array) -> void:
	# 每个字段都尝试读，缺失就给默认；Layer 自带 _timers/_fsms/_tweens 但 LayerRoot 也是 Layer 实例
	out.append({
		"id": layer.get_instance_id(),
		"name": _node_name(layer),
		"depth": depth,
		"paused": _read_bool(layer, "paused", false),
		"alive": _read_bool(layer, "_alive", true),
		"child_count": _safe_arr_size(layer, "children"),
		"timer_count": _safe_arr_size(layer, "_timers"),
		"fsm_count": _safe_arr_size(layer, "_fsms"),
		"tween_count": _safe_arr_size(layer, "_tweens"),
	})
	# children 字段：Layer.children 是 Array
	var kids: Array = layer.get("children") if "children" in layer else []
	# 拷贝防迭代期变化（虽然 viewer 是只读，但被调线程也可能改）
	for c in kids.duplicate():
		_walk(c, depth + 1, out)

static func _node_name(layer: RefCounted) -> String:
	if not "node" in layer:
		return "<no-node>"
	var n: Node = layer.node
	if n == null or not is_instance_valid(n):
		return "<dead>"
	return String(n.name)

static func _read_bool(o: Object, prop: String, default_val: bool) -> bool:
	if prop in o:
		return bool(o.get(prop))
	return default_val

static func _safe_arr_size(o: Object, prop: String) -> int:
	if not prop in o:
		return 0
	var v: Variant = o.get(prop)
	if v is Array:
		return (v as Array).size()
	return 0

# 比对前后两个 snapshot，返回 {added, removed, kept}（id 列表）。
# UI 据此为 added 行打高亮、removed 行（最近一帧）淡出。
static func diff(prev: Array, curr: Array) -> Dictionary:
	var prev_ids: Dictionary = {}
	var curr_ids: Dictionary = {}
	for e: Dictionary in prev:
		prev_ids[e["id"]] = true
	for e: Dictionary in curr:
		curr_ids[e["id"]] = true
	var added: Array = []
	var removed: Array = []
	var kept: Array = []
	for id in curr_ids.keys():
		if prev_ids.has(id):
			kept.append(id)
		else:
			added.append(id)
	for id in prev_ids.keys():
		if not curr_ids.has(id):
			removed.append(id)
	return {"added": added, "removed": removed, "kept": kept}

# 详情面板：按 id 取一行扩展信息（同 snapshot 字段，但只一条；未来可加 metadata）
static func detail(id: int) -> Dictionary:
	for e: Dictionary in snapshot():
		if e["id"] == id:
			return e
	return {}

# 测试隔离
static func _reset_for_test() -> void:
	_root_ref = null
