# 层（Layer）：业务侧的逻辑节点，与 Godot 的 Node 配对。
# 形成与场景树并行的"逻辑树"，统一管理生命周期、tick、暂停。
# 设计动机：Godot Node 的 _process 顺序难控；用纯 RefCounted 树自驱动，遍历顺序明确（前序/后序）。
extends RefCounted

const _TAG := &"layer"

var node: Node                  # 配对的 Godot 节点（承载渲染/物理）
var _parent_ref: WeakRef = null # 弱引用父 Layer：避免父子 RefCounted 强引用循环导致泄漏
# 公开只读访问父 Layer：兼容旧 API 直接读 layer.parent
var parent: RefCounted:
	get:
		return get_parent_layer()
var children: Array = []        # 子 Layer 列表
var _alive: bool = true         # 存活标记，remove 后置 false
var _initialized: bool = false  # 防止 _on_init 被重复触发
var paused: bool = false        # 暂停：true 时跳过本节点及整棵子树的 tick

# Timer 集成：本 Layer 持有的所有 Timer；remove 时统一 cancel，sweep 时自动剔除
const _KiteTimer := preload("res://framework/timer/timer.gd")
const _TimerServiceScript := preload("res://framework/timer/timer_service.gd")
var _timers: Array = []

# FSM 集成：本 Layer 持有的所有状态机；remove 时统一 _destroy，pause 联动
const _KiteStateMachineScript := preload("res://framework/fsm/state_machine.gd")
var _fsms: Array = []

# Tween 集成：本 Layer 持有的所有 KiteTween；remove 时统一 cancel，sweep 时自动剔除
const _KiteTweenScript := preload("res://framework/tween/tween.gd")
const _TweenServiceScript := preload("res://framework/tween/tween_service.gd")
var _tweens: Array = []

# Profile 集成：自动采三 tick 耗时；需 KiteProfile.LAYER_TRACKING=true 才生效
const _KiteProfile := preload("res://framework/debug/perf/kite_profile.gd")

# Profile cached keys：避免每帧重算 class name；_init 末构造一次
var _perf_key_update: StringName = &""
var _perf_key_late: StringName = &""
var _perf_key_physics: StringName = &""

# 构造时即挂入父层，并把 Godot 节点 add_child 到父节点下，保持双树同步。
# p_node 省略时自动创建空 Node，确保每个 Layer 必有配对节点；命名取自 _default_node_name。
# _on_init 延迟到首次 tick 时触发（而非构造期），确保子类字段已全部就绪。
func _init(p_parent: RefCounted, p_node: Node = null) -> void:
	if p_node == null:
		p_node = Node.new()
		p_node.name = _default_node_name()
	node = p_node
	if p_parent != null:
		_parent_ref = weakref(p_parent)
		p_parent.children.append(self)
		if p_parent.node != null and is_instance_valid(p_parent.node):
			p_parent.node.add_child(p_node)
		else:
			push_warning("Layer: parent node invalid, skipping add_child")
	KiteLog.debug(_TAG, "created: %s" % String(node.name))
	# Profile keys 一次性构造：优先 class_name，回退到 script 文件名，再回退到 "Layer"
	var script: Script = get_script()
	var n: String = ""
	if script != null:
		n = String(script.get_global_name())
		if n.is_empty():
			n = script.resource_path.get_file().get_basename()
	if n.is_empty():
		n = "Layer"
	_perf_key_update = StringName(n + ".update")
	_perf_key_late = StringName(n + ".late")
	_perf_key_physics = StringName(n + ".physics")

# 子类可 override 给自动创建的 Node 起更易读的名字（用于调试 / 编辑器树查看）
func _default_node_name() -> StringName:
	return &"Layer"

# 取父 Layer，可能已被回收返回 null
func get_parent_layer() -> RefCounted:
	if _parent_ref == null:
		return null
	return _parent_ref.get_ref()

# 幂等的初始化：首次 tick 前自动触发一次
func _ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_on_init()

# 前序遍历：父先于子。常规更新逻辑（如输入、AI 决策）
# children.duplicate() 快照：子在 _on_update 中调 remove 不破坏当前迭代
func _tick_update(d: float) -> void:
	if not _alive or paused:
		return
	_ensure_init()
	if _KiteProfile.ENABLED and _KiteProfile.LAYER_TRACKING:
		_KiteProfile.begin(_perf_key_update)
		_on_update(d)
		_KiteProfile.end(_perf_key_update)
	else:
		_on_update(d)
	# FSM tick 在 _on_update 之后、children 之前：用户可在 _on_update 内 push/pop
	# 后再让 FSM 跑当前帧；FSM 状态变化能在子层 tick 前生效
	for f: _KiteStateMachineScript in _fsms.duplicate():
		if f._alive:
			f._tick_update(d)
	for c: RefCounted in children.duplicate():
		c._tick_update(d)

# 后序遍历：子先于父。后置更新逻辑（如父需要汇总子的结果）
func _tick_late(d: float) -> void:
	if not _alive or paused:
		return
	_ensure_init()
	for c: RefCounted in children.duplicate():
		c._tick_late(d)
	if _KiteProfile.ENABLED and _KiteProfile.LAYER_TRACKING:
		_KiteProfile.begin(_perf_key_late)
		_on_late_update(d)
		_KiteProfile.end(_perf_key_late)
	else:
		_on_late_update(d)

# 物理帧：同样前序，与 Godot _physics_process 节奏一致
func _tick_physics(d: float) -> void:
	if not _alive or paused:
		return
	_ensure_init()
	if _KiteProfile.ENABLED and _KiteProfile.LAYER_TRACKING:
		_KiteProfile.begin(_perf_key_physics)
		_on_physics_update(d)
		_KiteProfile.end(_perf_key_physics)
	else:
		_on_physics_update(d)
	for c: RefCounted in children.duplicate():
		c._tick_physics(d)

# 移除自身及整棵子树。叶子优先销毁，确保父能在 _on_destroy 中访问子的状态
func remove() -> void:
	if not _alive:    # 幂等：重复调用 remove 无副作用
		return
	# Timer 双保险 cancel：标 dead 由 sweep 清出 scheduler；_timers 立即清空避免悬挂引用
	for tm: _KiteTimer in _timers.duplicate():
		tm.cancel()
	_timers.clear()
	# FSM 销毁：clear_stack 触发各 state.exit；_alive=false 后续 tick 跳过
	for f: _KiteStateMachineScript in _fsms.duplicate():
		f._destroy()
	_fsms.clear()
	# Tween cancel：标 dead 由 sweep 清出 service；_tweens 立即清空避免悬挂引用
	for tw: _KiteTweenScript in _tweens.duplicate():
		tw.cancel()
	_tweens.clear()
	# 倒序遍历：children[i].remove() 内部会改 children，倒序避免索引错位
	for i in range(children.size() - 1, -1, -1):
		children[i].remove()
	children.clear()
	KiteLog.debug(_TAG, "destroy: %s" % String(node.name))
	_on_destroy()
	_alive = false
	# 解除 Godot 节点链接，交给场景树释放
	if node != null:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()
		node = null
	# 从父层 children 中摘除，断开引用让 RefCounted 回收
	var p: RefCounted = get_parent_layer()
	if p != null:
		p.children.erase(self)
	_parent_ref = null

# 暂停/恢复：递归子树同步绑定 Timer 的 owner_paused 状态
func pause() -> void:
	if paused:
		return
	paused = true
	_propagate_pause(true)

func resume() -> void:
	if not paused:
		return
	paused = false
	_propagate_pause(false)

# 递归向下设 owner_paused：
# - pause（b=true）一律向下传，整子树停
# - resume（b=false）跳过自身 paused=true 的子层（保留子的暂停主张）
func _propagate_pause(b: bool) -> void:
	for tm: _KiteTimer in _timers:
		tm._set_owner_paused(b)
	for f: _KiteStateMachineScript in _fsms:
		f._set_owner_paused(b)
	for tw: _KiteTweenScript in _tweens:
		tw._set_owner_paused(b)
	for c: RefCounted in children:
		if b:
			c._propagate_pause(true)
		else:
			if not c.paused:
				c._propagate_pause(false)

# --- Timer 语法糖：转发到 TimerService 并绑定 owner = self ---

# 单次延时；time<=0 则下一帧触发；返回 KiteTimer 句柄供 cancel/pause
func delay(time: float, cb: Callable,
		time_base: int = _KiteTimer.TimeBase.UPDATE) -> _KiteTimer:
	var svc: _TimerServiceScript = Singleton.get_instance(_TimerServiceScript)
	var t: _KiteTimer = svc._delay_owned(self, time, cb, time_base)
	if not t._dead:
		_timers.append(t)
	return t

# 重复触发；count=-1 无限，>0 触发指定次数后 dead；time 必须 >0
func every(time: float, cb: Callable, count: int = -1,
		time_base: int = _KiteTimer.TimeBase.UPDATE) -> _KiteTimer:
	var svc: _TimerServiceScript = Singleton.get_instance(_TimerServiceScript)
	var t: _KiteTimer = svc._every_owned(self, time, cb, count, time_base)
	if not t._dead:
		_timers.append(t)
	return t

# Scheduler sweep 时回调（_Bucket._sweep 通过 has_method 检测后调用）
func _remove_timer_internal(t: _KiteTimer) -> void:
	_timers.erase(t)

# --- FSM 工厂：创建一个绑定本 Layer 的 KiteStateMachine ---
# 返回的 FSM 自动接入 Layer 的 _tick_update / pause / remove 联动；
# 一个 Layer 可挂多个 FSM（移动机 + AI 机分离的常见模式）
func fsm() -> _KiteStateMachineScript:
	var f: _KiteStateMachineScript = _KiteStateMachineScript.new(self)
	_fsms.append(f)
	return f

# --- Tween 工厂：创建一个绑定本 Layer 的 KiteTween ---
# 返回的 tween 自动接入 Layer 的 pause / remove 联动；
# 调用方继续链式 to_xxx().play() 即可。一个 Layer 可挂多个 tween 并行
func tween(time_base: int = _KiteTweenScript.TimeBase.UPDATE) -> _KiteTweenScript:
	var svc: _TweenServiceScript = Singleton.get_instance(_TweenServiceScript)
	var tw: _KiteTweenScript = svc.tween(time_base)
	tw._owner = weakref(self)  # 弱引用：Layer 释放后 sweep 不会复活 Layer
	_tweens.append(tw)
	return tw

# Scheduler sweep 时回调（_Bucket._sweep 通过 has_method 检测后调用）
func _remove_tween_internal(tw: _KiteTweenScript) -> void:
	_tweens.erase(tw)

# --- 生命周期钩子：子类按需 override ---
func _on_init() -> void: pass
func _on_update(_delta: float) -> void: pass
func _on_late_update(_delta: float) -> void: pass
func _on_physics_update(_delta: float) -> void: pass
func _on_destroy() -> void: pass
