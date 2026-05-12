# TimerService：全局定时器单例。三时基桶（update/physics/realtime）由内嵌 _Bucket 调度。
# 由 SingletonRegistry 通过 _on_update / _on_physics_update 自动驱动；REALTIME 桶在 _on_update
# 同帧用 Time.get_ticks_usec 算 delta 推进。
class_name TimerService extends Singleton

const KiteTimer := preload("res://framework/timer/timer.gd")

# --- 内嵌调度桶：list 持有 + tick + dead sweep ---
class _Bucket:
	var _active: Array = []

	func add(t: KiteTimer) -> void:
		_active.append(t)

	func tick(d: float) -> void:
		# 快照迭代：cb 内 add/cancel 安全（与 EventBus emit 同套路）
		var snapshot: Array = _active.duplicate()
		for t: KiteTimer in snapshot:
			if t._dead or t._is_paused():
				continue
			t._remaining -= d
			while t._remaining <= 0.0 and not t._dead:
				if not t._cb.is_valid():
					t._dead = true
					break
				var obj: Object = t._cb.get_object()
				if obj is Node and (obj as Node).is_queued_for_deletion():
					t._dead = true
					break
				t._cb.call()
				if not t._repeat:
					t._dead = true
					break
				if t._count > 0:
					t._count -= 1
					if t._count == 0:
						t._dead = true
						break
				t._remaining = t._interval     # 丢弃 overshoot 重新计时

		if _any_dead():
			_sweep()

	func _any_dead() -> bool:
		for t: KiteTimer in _active:
			if t._dead:
				return true
		return false

	func _sweep() -> void:
		var keep: Array = []
		for t: KiteTimer in _active:
			if t._dead:
				if t._owner != null:
					var owner: Object = t._owner.get_ref()
					if owner != null and owner.has_method("_remove_timer_internal"):
						owner._remove_timer_internal(t)
			else:
				keep.append(t)
		_active = keep

# --- TimerService 状态 ---
var _bucket_update: _Bucket
var _bucket_physics: _Bucket
var _bucket_realtime: _Bucket
var _last_realtime_usec: int = 0

func _on_init() -> void:
	_bucket_update = _Bucket.new()
	_bucket_physics = _Bucket.new()
	_bucket_realtime = _Bucket.new()
	_last_realtime_usec = Time.get_ticks_usec()

func _on_update(d: float) -> void:
	_bucket_update.tick(d)
	# REALTIME 桶：用真实 wall clock delta 推进；不受 Engine.time_scale 影响
	var now: int = Time.get_ticks_usec()
	var rt: float = float(now - _last_realtime_usec) / 1_000_000.0
	_last_realtime_usec = now
	_bucket_realtime.tick(rt)

func _on_physics_update(d: float) -> void:
	_bucket_physics.tick(d)

func _on_destroy() -> void:
	# 退出期不调用 cb：直接置全部 dead 并清空
	for b: _Bucket in [_bucket_update, _bucket_physics, _bucket_realtime]:
		for t: KiteTimer in b._active:
			t._dead = true
		b._active.clear()

# --- 全局 API ---
func delay(time: float, cb: Callable, time_base: int = KiteTimer.TimeBase.UPDATE) -> KiteTimer:
	return _make(time, cb, false, -1, time_base, null)

func every(time: float, cb: Callable, count: int = -1,
		time_base: int = KiteTimer.TimeBase.UPDATE) -> KiteTimer:
	return _make(time, cb, true, count, time_base, null)

# --- Layer-owned API（Layer 内部转发用，bind owner 弱引用） ---
func _delay_owned(owner: Object, time: float, cb: Callable, time_base: int) -> KiteTimer:
	return _make(time, cb, false, -1, time_base, owner)

func _every_owned(owner: Object, time: float, cb: Callable, count: int,
		time_base: int) -> KiteTimer:
	return _make(time, cb, true, count, time_base, owner)

# --- 工厂 + 校验 ---
func _make(time: float, cb: Callable, repeat: bool, count: int,
		time_base: int, owner: Object) -> KiteTimer:
	if repeat and time <= 0.0:
		push_error("TimerService.every: interval must > 0, got %s" % time)
		return _make_dead()
	if repeat and count != -1 and count <= 0:
		push_error("TimerService.every: count must be -1 or > 0, got %d" % count)
		return _make_dead()
	if not repeat and time < 0.0:
		time = 0.0
	var t := KiteTimer.new(time, cb, repeat, count, time_base, owner)
	_bucket_for(time_base).add(t)
	return t

func _make_dead() -> KiteTimer:
	# 校验失败时返回 dead Timer，调用方 if not t._dead 检查可绕过
	var t := KiteTimer.new(0.0, Callable(), false, -1, KiteTimer.TimeBase.UPDATE, null)
	t._dead = true
	return t

func _bucket_for(time_base: int) -> _Bucket:
	match time_base:
		KiteTimer.TimeBase.PHYSICS:
			return _bucket_physics
		KiteTimer.TimeBase.REALTIME:
			return _bucket_realtime
		_:
			return _bucket_update
