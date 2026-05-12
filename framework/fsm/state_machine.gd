# KiteStateMachine：状态机工具类。RefCounted；由 Layer 持有，亦可独立使用。
# 支持栈式 push/pop 叠加态：State.transparent_update=true 时下层继续 update。
# 设计：
#   - tick 由 owner 驱动（Layer._tick_update 路径），无独立 scheduler。
#   - pause 走 _owner_paused 单标志，与 Timer 的 user/owner 正交不同（FSM 暂停由
#     业务通过 push 暂停态实现，无需用户级 pause）。
#   - 钩子触发用 diff-based 活跃集：push/pop 前后各算一次活跃集合，差异即
#     pause/resume 触发对象，正确处理 transparent 场景。
# 类型标注用 _KiteStateScript 而非 class_name KiteState：与 Layer 引用 _KiteTimer
# 同一惯例，避免 LSP / 跨文件解析顺序问题。
class_name KiteStateMachine extends RefCounted

const _TAG := &"fsm"
const _KiteStateScript := preload("res://framework/fsm/state.gd")

# 弱引用宿主（一般是 Layer）；避免父子 RefCounted 强引用循环
var _owner: WeakRef = null
# id(StringName) -> KiteState 注册表
var _states: Dictionary = {}
# 状态栈：底→顶；活跃集 = 栈顶 + 上方为 transparent 的连续段
var _stack: Array = []
# 启动哨兵：start() 仅允许一次
var _started: bool = false
# 存活标记：_destroy 后置 false，tick 跳过
var _alive: bool = true
# Layer.pause 联动；true 则 _tick_update 整个 FSM 跳过
var _owner_paused: bool = false

func _init(owner: RefCounted = null) -> void:
	if owner != null:
		_owner = weakref(owner)

# 取宿主，可能已被回收返回 null
func get_owner_layer() -> RefCounted:
	if _owner == null:
		return null
	return _owner.get_ref()

# --- 状态注册 ---

# 注册预构造的 KiteState 子类实例。重复 id 报错跳过。
func add_state(id: StringName, state: _KiteStateScript) -> void:
	if _states.has(id):
		push_error("KiteStateMachine.add_state: id 已存在 %s" % String(id))
		return
	if state == null:
		push_error("KiteStateMachine.add_state: state 不能为 null")
		return
	state._fsm = weakref(self)
	_states[id] = state

# 用 Callable 钩子构造一个匿名 KiteState 包装。任一 Callable 省略则该钩子不调。
func add_state_callable(id: StringName,
		on_enter: Callable = Callable(),
		on_update: Callable = Callable(),
		on_exit: Callable = Callable(),
		transparent_update: bool = false) -> _KiteStateScript:
	var s: _KiteStateScript = _CallableState.new(on_enter, on_update, on_exit)
	s.transparent_update = transparent_update
	add_state(id, s)
	return s

# --- 启动 / 栈操作 ---

# 启动：仅一次；首次 push 初始状态。args 透传到 _on_enter。
func start(id: StringName, args: Array = []) -> void:
	if _started:
		push_error("KiteStateMachine.start: 已启动，请用 change_state/push_state")
		return
	if not _states.has(id):
		push_error("KiteStateMachine.start: 未注册的 id %s" % String(id))
		return
	_started = true
	var ns: _KiteStateScript = _states[id]
	_stack.append(ns)
	ns._on_enter(null, args)

# 压栈：触发新 state.enter + 旧活跃集中离开者 _on_pause(new_state)
func push_state(id: StringName, args: Array = []) -> void:
	if not _alive:
		return
	if not _states.has(id):
		push_error("KiteStateMachine.push_state: 未注册的 id %s" % String(id))
		return
	var ns: _KiteStateScript = _states[id]
	var prev_top: _KiteStateScript = _current_top()
	var prev_active: Array = _compute_active_set()
	_stack.append(ns)
	var next_active: Array = _compute_active_set()
	ns._on_enter(prev_top, args)
	for s: _KiteStateScript in prev_active:
		if not next_active.has(s):
			s._on_pause(ns)

# 弹栈：触发 popped.exit(new_top) + 新进活跃集者 _on_resume(popped)
# 空栈调用是 no-op（返回 null）；拒绝弹光最后一个状态由调用方决定（v1 允许弹光）
func pop_state() -> _KiteStateScript:
	if not _alive:
		return null
	if _stack.is_empty():
		return null
	var prev_active: Array = _compute_active_set()
	var popped: _KiteStateScript = _stack.pop_back()
	var next_active: Array = _compute_active_set()
	var new_top: _KiteStateScript = _current_top()
	popped._on_exit(new_top)
	for s: _KiteStateScript in next_active:
		if not prev_active.has(s):
			s._on_resume(popped)
	return popped

# 替换栈顶：等价 pop + push 的复合（钩子各发一次，含中间态 resume/pause）。
# 简单实现优先正确性；如需"原子替换"可后续加专用路径。
func change_state(id: StringName, args: Array = []) -> void:
	if not _alive:
		return
	if not _states.has(id):
		push_error("KiteStateMachine.change_state: 未注册的 id %s" % String(id))
		return
	if _stack.is_empty():
		# 栈空时退化为 push（视作首次 start 之后的兜底）
		push_state(id, args)
		return
	pop_state()
	push_state(id, args)

# 自顶向下逐个弹出，触发各自 exit(下一栈顶)；不触发 resume（语义：整机停摆）
func clear_stack() -> void:
	while not _stack.is_empty():
		var s: _KiteStateScript = _stack.pop_back()
		s._on_exit(_current_top())  # 弹出后的新栈顶；最后一个传 null

# --- 查询 ---

func current_state() -> _KiteStateScript:
	return _current_top()

func current_state_id() -> StringName:
	var top: _KiteStateScript = _current_top()
	if top == null:
		return &""
	for k in _states.keys():
		if _states[k] == top:
			return k
	return &""

func stack_depth() -> int:
	return _stack.size()

# 仅检查栈顶
func is_in_state(id: StringName) -> bool:
	return current_state_id() == id

# 任意层
func stack_contains(id: StringName) -> bool:
	if not _states.has(id):
		return false
	var target: _KiteStateScript = _states[id]
	return _stack.has(target)

# --- 内部：tick / 销毁（Layer 调用）---

# 由 owner Layer 在 _tick_update 路径调用；按栈底→栈顶顺序 tick 活跃集
func _tick_update(delta: float) -> void:
	if not _alive or _owner_paused or _stack.is_empty():
		return
	var active: Array = _compute_active_set()
	# duplicate 防 _on_update 内 push/pop 改栈破坏迭代
	for s: _KiteStateScript in active.duplicate():
		s._on_update(delta)

func _set_owner_paused(b: bool) -> void:
	_owner_paused = b

func _is_paused() -> bool:
	return _owner_paused

# Layer.remove 时调；clear_stack 后标 _alive=false
func _destroy() -> void:
	if not _alive:
		return
	clear_stack()
	_alive = false

# --- 内部 helpers ---

func _current_top() -> _KiteStateScript:
	if _stack.is_empty():
		return null
	return _stack[_stack.size() - 1]

# 活跃集：栈顶向下扩展，直到（含）首个 transparent_update=false 的状态
func _compute_active_set() -> Array:
	var result: Array = []
	for i in range(_stack.size() - 1, -1, -1):
		var s: _KiteStateScript = _stack[i]
		result.push_front(s)
		if not s.transparent_update:
			break
	return result

# --- Callable 包装 State（add_state_callable 用）---
class _CallableState extends _KiteStateScript:
	var _enter_cb: Callable
	var _update_cb: Callable
	var _exit_cb: Callable

	func _init(enter_cb: Callable, update_cb: Callable, exit_cb: Callable) -> void:
		_enter_cb = enter_cb
		_update_cb = update_cb
		_exit_cb = exit_cb

	func _on_enter(prev: _KiteStateScript, args: Array) -> void:
		if _enter_cb.is_valid():
			# 兼容 0/1/2 参 Callable
			var argc: int = _enter_cb.get_argument_count()
			if argc == 0:
				_enter_cb.call()
			elif argc == 1:
				_enter_cb.call(prev)
			else:
				_enter_cb.call(prev, args)

	func _on_update(delta: float) -> void:
		if _update_cb.is_valid():
			var argc: int = _update_cb.get_argument_count()
			if argc == 0:
				_update_cb.call()
			else:
				_update_cb.call(delta)

	func _on_exit(next: _KiteStateScript) -> void:
		if _exit_cb.is_valid():
			var argc: int = _exit_cb.get_argument_count()
			if argc == 0:
				_exit_cb.call()
			else:
				_exit_cb.call(next)
