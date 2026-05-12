# KiteTween：逻辑动画句柄（RefCounted），不依赖 Godot Tween Node。
#
# 设计：
#   - 句柄持「段队列 _steps」，每段由内嵌 _Step 表达；段类型 TO/DELAY/CALL/SET。
#   - 链式 API：to_xxx / delay / call_cb / set_v / then 追加段；repeat / loop / yoyo / base 是修饰器；
#     play() 才把 self 注册进 TweenService（与 Godot Tween 立即跑不同；显式 play 更可控）。
#   - 主循环 _tick(d)：由 TweenService._Bucket 调；推进当前段进度 → 完成 → 推 _idx；
#     段队列耗尽时按 _loop_count / _yoyo 决定是否复位重跑或 dead。
#   - pause 双标志 _user_paused / _owner_paused 与 KiteTimer 完全同套路：
#     用户主动 pause 与 Layer 联动 pause 互不污染（resume 不会清掉对方的暂停主张）。
#   - setter 失效保护：_check_setter_valid 在每帧 TO 段调 setter 前检测 Callable.is_valid
#     与 bound Node.is_queued_for_deletion；任一失败则静默 cancel（设 _dead=true）。
class_name KiteTween extends RefCounted

const _TAG := &"tween"

# KiteEasing 显式 preload：避免依赖 class_name 解析顺序（与 layer.gd 用 _KiteTimer 同套路）
const _Easing := preload("res://framework/tween/easing.gd")

# 时基：与 KiteTimer.TimeBase 一一对应（值不必相同，调用方各自传枚举不混用）
enum TimeBase { UPDATE, PHYSICS, REALTIME }

# 段类型：
#   TO    动画段，dur 期间内通过 lerp_fn(from,to,eased) 调 setter
#   DELAY 纯等待段，无 setter，elapsed >= dur 即完成
#   CALL  立即段，进入即调 cb 一次（yoyo 反向阶段跳过）
#   SET   立即段，进入即 setter(to_v) 一次（yoyo 反向阶段跳过）
enum _StepKind { TO, DELAY, CALL, SET }

# 单段数据。所有字段都用得到与否取决于 kind；_Step 是纯数据容器，不含逻辑
class _Step:
	var kind: int = _StepKind.TO
	var dur: float = 0.0                # 段时长（秒）；DELAY/TO 用；CALL/SET 不用
	var ease: int = 0
	var setter: Callable                # TO/SET 用：把当前帧值喂回业务对象
	var getter: Callable                # to_xxx_from 用：段开始时调一次取 from
	var from_v: Variant                 # 段开始时 from 缓存到 _from_cached（避免反复调 getter）
	var to_v: Variant
	var lerp_fn: Callable               # float/vec2/vec3/color 派发；构造段时绑死
	var cb: Callable                    # CALL 用
	var repeat: int = 1                 # 单段重播次数；-1=无限；>=1=总播次数

# --- 状态 ---
var _steps: Array = []
var _idx: int = 0                       # 当前段索引；== _steps.size() 表示段队列耗尽
var _step_elapsed: float = 0.0          # 当前段已走时长
var _step_repeat_left: int = 0          # 单段 repeat 剩余次数
var _step_started: bool = false         # 当前段是否已执行 _step_enter（仅一次性副作用）
var _from_cached: Variant               # 当前 TO 段段开始时缓存的 from（来自 getter 或 from_v）
var _loop_count: int = 1                # 整序列循环总次数；-1=无限；>=1
var _loop_left: int = 0                 # play() 时由 _loop_count 初始化；耗尽 → dead
var _yoyo: bool = false                 # 整序列循环时正反交替；仅 TO/DELAY 真实反向，CALL/SET 仅正向触发
var _yoyo_reverse: bool = false         # 当前是否处于反向轮
var _time_base: int = TimeBase.UPDATE   # 决定注册到 TweenService 哪个桶
var _owner: WeakRef = null              # Layer 弱引用；null = 全局
var _dead: bool = false                 # 终态：true 后 _tick 立即返回；sweep 后从桶中清出
var _user_paused: bool = false          # 用户主动 pause()
var _owner_paused: bool = false         # Layer.pause 联动设置（不污染 user_paused）
var _started: bool = false              # play() 是否已调（防 double play）

# 构造：owner 可空。RefCounted 句柄不会被 SceneTree 持有，必须由调用方持引用
func _init(owner: RefCounted = null) -> void:
	if owner != null:
		_owner = weakref(owner)

# --- 控制态 API ---

# 切时基。play 前可改；play 后改报警告并忽略（已注册到具体桶，再换桶不一致）
func base(time_base: int) -> KiteTween:
	if _started:
		push_warning("KiteTween.base: 已 play，忽略 base 修改")
		return self
	_time_base = time_base
	return self

# 取消：幂等。setter / cb 失败保护也走这里
func cancel() -> void:
	_dead = true

# 用户主动暂停。与 _owner_paused 是 OR 关系
func pause() -> void:
	_user_paused = true

func resume() -> void:
	_user_paused = false

func is_alive() -> bool:
	return not _dead

# 是否已 play 且仍在跑（dead 后返回 false）
func is_playing() -> bool:
	return _started and not _dead

# Layer 内部调：联动暂停子树时调 _set_owner_paused(true)
func _set_owner_paused(b: bool) -> void:
	_owner_paused = b

# user 或 owner 任一暂停 → 整体暂停
func _is_paused() -> bool:
	return _user_paused or _owner_paused

# --- 段构造（TO 段，单段 float）---
# setter: 接收当前帧值（lerp 结果）的回调；from/to 为段端点；dur 段时长（>=0）；
# ease 缓动曲线；返回 self 以支持链式
func to_float(setter: Callable, from: float, to: float, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.from_v = from
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_float
	_steps.append(s)
	return self

# --- play() 启动 + 注册到 TweenService ---
# 二次 play 静默 push_warning + 返回 self；不重置进度（避免误用导致段重新跑）
func play() -> KiteTween:
	if _started:
		push_warning("KiteTween.play: 已启动，忽略二次调用")
		return self
	_started = true
	_loop_left = _loop_count
	# 取 TweenService 单例并注册自身。SingletonRegistry 不存在时走本地缓存降级（用于测试）
	var svc: Object = Singleton.get_instance(load("res://framework/tween/tween_service.gd"))
	if svc != null and svc.has_method("_register"):
		svc._register(self)
	return self

# --- 主 tick 循环（TweenService._Bucket 调）---
# d 由桶按时基传：UPDATE=帧 delta；PHYSICS=物理帧 delta；REALTIME=wall clock delta。
# dead / paused / 未 play 时直接返回（双重保险，桶外层已 skip 但单元测试也直接调）。
#
# 内部用 while 循环按段消化 d：单帧大 delta 可跨多段；CALL/SET 不消耗时间，
# DELAY/TO 完成后把 overshoot 喂给下一段。loop / yoyo / dead / 失效保护检查在循环顶部。
# 守护：单帧最多迭代 _MAX_STEPS_PER_TICK 段，避免 dur=0 段队列死循环
func _tick(d: float) -> void:
	if _dead or _is_paused() or not _started:
		return
	var remaining: float = d
	var iters: int = 0
	while iters < _MAX_STEPS_PER_TICK:
		iters += 1
		# 段队列耗尽 → 处理 loop / yoyo
		if _idx >= _steps.size():
			if _loop_count != -1:
				_loop_left -= 1
				if _loop_left <= 0:
					_dead = true
					return
			# yoyo：每跑完一遍翻转方向；TO 段走反向，CALL/SET 仅正向触发
			if _yoyo:
				_yoyo_reverse = not _yoyo_reverse
			_idx = 0
			_step_elapsed = 0.0
			_step_started = false
			if _steps.is_empty():
				_dead = true
				return
		var cur: _Step = _steps[_idx]
		# 段进入：仅在第一次见到本段时执行（设 from_cached / 触发 cb 等一次性副作用）
		if not _step_started:
			_step_started = true
			_step_enter(cur)
			# CALL/SET 段：enter 时已"消耗"（赋值/调 cb），不消耗时间，立即推下段（同帧）
			if cur.kind == _StepKind.CALL or cur.kind == _StepKind.SET:
				_idx += 1
				_step_elapsed = 0.0
				_step_started = false
				continue
		# TO/DELAY 段：累加 elapsed（用本段剩余可吃量，避免一次跨多段时间错计）
		var time_left: float = max(cur.dur - _step_elapsed, 0.0)
		var consume: float = min(remaining, time_left)
		_step_elapsed += consume
		remaining -= consume
		# FP 残差对齐：elapsed 与 dur 差距 < _DUR_EPSILON 时强制贴齐 dur，
		# 防止 setter 用 0.999... 进度采到接近端点但非端点的中间值（业务侧"端点检测"会失准）
		if cur.dur > 0.0 and _step_elapsed > cur.dur - _DUR_EPSILON:
			_step_elapsed = cur.dur
		if cur.kind == _StepKind.TO:
			# setter 失效（绑定 Object 已释放 / 绑定 Node queued_for_deletion）：静默 cancel
			if not _check_setter_valid(cur.setter):
				_dead = true
				return
			# dur=0 视为瞬时段；clamp 防越界
			var t_progress: float = 1.0 if cur.dur <= 0.0 else clamp(_step_elapsed / cur.dur, 0.0, 1.0)
			var eased: float = _Easing.apply(cur.ease, t_progress)
			var from_v: Variant = _from_cached
			var to_v: Variant = cur.to_v
			# yoyo 反向轮：from/to 互换；progress 仍 0→1，业务上看到"由 to 反向走回 from"
			if _yoyo_reverse:
				var swap: Variant = from_v
				from_v = to_v
				to_v = swap
			var v: Variant = cur.lerp_fn.call(from_v, to_v, eased)
			cur.setter.call(v)
		# 段完成（elapsed 触顶）→ 推进；剩余 remaining 喂下段。否则本帧消化完毕退出
		if _step_elapsed >= cur.dur:
			_step_advance(cur)
			if remaining <= 0.0 and (cur.kind == _StepKind.TO and cur.repeat != -1 and _step_repeat_left > 0):
				# 单段 repeat 但本帧已无 d 可吃 → 等下帧
				return
			continue
		else:
			return

# 单帧迭代上限：守护 dur=0 段链 + repeat(-1) 等可能死循环的极端配置
const _MAX_STEPS_PER_TICK: int = 64
# FP 对齐阈值：elapsed 与 dur 差距小于此值视为完成（消除 0.1+0.1+... 残差）
const _DUR_EPSILON: float = 0.0001

# 段进入：仅做"第一次见到本段"的初始化；_idx 推进由 _tick 决定（避免双重推进）
func _step_enter(cur: _Step) -> void:
	if cur.kind == _StepKind.TO:
		# from 缓存：getter 优先（to_xxx_from 段开始时取实时值），否则用静态 from_v
		if cur.getter.is_valid():
			_from_cached = cur.getter.call()
		else:
			_from_cached = cur.from_v
		_step_repeat_left = cur.repeat
	elif cur.kind == _StepKind.CALL:
		# yoyo 反向轮跳过 cb（避免重复副作用）；正向轮 cb.is_valid() 检查后调一次
		if not _yoyo_reverse and cur.cb.is_valid():
			cur.cb.call()
	elif cur.kind == _StepKind.SET:
		if not _yoyo_reverse and cur.setter.is_valid():
			cur.setter.call(cur.to_v)

# 段完成推进：TO 段处理 single-step repeat；DELAY/到达完成的 TO 推 _idx
func _step_advance(cur: _Step) -> void:
	if cur.kind == _StepKind.TO:
		if cur.repeat == -1:
			# 无限 repeat：进度归零原地重跑；_idx 不变；外层 loop 永不到达
			_step_elapsed = 0.0
			return
		_step_repeat_left -= 1
		if _step_repeat_left > 0:
			# 同段重播：归零进度，from_cached 不变（保证每轮起点一致）
			_step_elapsed = 0.0
			return
	# 其他情况：推进到下一段；_step_started 复位让下段执行 enter
	_idx += 1
	_step_elapsed = 0.0
	_step_started = false

# setter 失效检测（双检）：
#   1. Callable.is_valid()：bound Object 已释放 → false
#   2. bound 是 Node 且 is_queued_for_deletion → 视为失效（避免对垂死 Node 继续推值）
func _check_setter_valid(cb: Callable) -> bool:
	if not cb.is_valid():
		return false
	var obj: Object = cb.get_object()
	if obj is Node and (obj as Node).is_queued_for_deletion():
		return false
	return true

# --- TO 段 - 向量/颜色（Task 5）---

func to_vec2(setter: Callable, from: Vector2, to: Vector2, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.from_v = from
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_vec2
	_steps.append(s)
	return self

func to_vec3(setter: Callable, from: Vector3, to: Vector3, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.from_v = from
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_vec3
	_steps.append(s)
	return self

func to_color(setter: Callable, from: Color, to: Color, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.from_v = from
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_color
	_steps.append(s)
	return self

# --- TO 段 - getter 段启动时取 from（Task 6）---
# 适用场景：动画起点要等到该段实际开始时的实时值（如"从当前位置滑出"），
# 而不是 tween 创建时的快照。getter 在 _step_enter 调一次缓存到 _from_cached。

func to_float_from(getter: Callable, setter: Callable, to: float, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.getter = getter
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_float
	_steps.append(s)
	return self

func to_vec2_from(getter: Callable, setter: Callable, to: Vector2, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.getter = getter
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_vec2
	_steps.append(s)
	return self

func to_vec3_from(getter: Callable, setter: Callable, to: Vector3, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.getter = getter
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_vec3
	_steps.append(s)
	return self

func to_color_from(getter: Callable, setter: Callable, to: Color, dur: float,
		ease: int = 0) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.TO
	s.setter = setter
	s.getter = getter
	s.to_v = to
	s.dur = max(dur, 0.0)
	s.ease = ease
	s.lerp_fn = _lerp_color
	_steps.append(s)
	return self

# --- 控制段（Task 7）---

# 纯延时段：不持 setter；elapsed >= dur 即推进
func delay(time: float) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.DELAY
	s.dur = max(time, 0.0)
	_steps.append(s)
	return self

# 立即回调段：进入即调一次（yoyo 反向阶段跳过避免重复副作用）
func call_cb(cb: Callable) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.CALL
	s.cb = cb
	_steps.append(s)
	return self

# 立即赋值段：进入即 setter(value) 一次
func set_v(setter: Callable, value: Variant) -> KiteTween:
	var s := _Step.new()
	s.kind = _StepKind.SET
	s.setter = setter
	s.to_v = value
	_steps.append(s)
	return self

# then = 队尾 call_cb 的语义别名（链式收尾时更可读：tw.to_xxx().then(func(): ...)）
func then(cb: Callable) -> KiteTween:
	return call_cb(cb)

# --- 单段 repeat 修饰器（Task 8）---
# 找最近一段 TO 设其 repeat 字段。无 TO 段时 push_warning 并忽略
func repeat(n: int) -> KiteTween:
	if _steps.is_empty():
		push_warning("KiteTween.repeat: 段队列空，忽略")
		return self
	# 倒序找最近一段 TO（DELAY 不可 repeat）
	for i in range(_steps.size() - 1, -1, -1):
		var s: _Step = _steps[i]
		if s.kind == _StepKind.TO:
			s.repeat = n
			return self
	push_warning("KiteTween.repeat: 无 TO 段可修饰，忽略")
	return self

# --- 整序列循环 + yoyo（Task 9）---
# loop(-1) 无限；loop(n>=1) 总播 n 次（含首播）
func loop(n: int = -1) -> KiteTween:
	_loop_count = n
	return self

# 启用反向回放：每跑完一遍翻转方向；TO 段端点互换；CALL/SET 仅正向触发
func yoyo() -> KiteTween:
	_yoyo = true
	return self

# --- 类型 lerp 函数 ---
func _lerp_float(a: Variant, b: Variant, t: float) -> Variant:
	return lerp(a as float, b as float, t)

func _lerp_vec2(a: Variant, b: Variant, t: float) -> Variant:
	return (a as Vector2).lerp(b as Vector2, t)

func _lerp_vec3(a: Variant, b: Variant, t: float) -> Variant:
	return (a as Vector3).lerp(b as Vector3, t)

func _lerp_color(a: Variant, b: Variant, t: float) -> Variant:
	return (a as Color).lerp(b as Color, t)
