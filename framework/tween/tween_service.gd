# TweenService：全局动画调度器（Singleton）。
#
# 设计：
#   - 三时基桶（update / physics / realtime）由 SingletonRegistry 通过 _on_update /
#     _on_physics_update 自动驱动；REALTIME 桶在 _on_update 同帧用 Time.get_ticks_usec
#     算 wall clock delta，不受 Engine.time_scale 影响（用于 UI / 加载动画与游戏倍速解耦）。
#   - 内嵌 _Bucket 类持 _active 数组 + tick + dead sweep；模式与 TimerService._Bucket 完全平行。
#   - tick 内对 _active 做 duplicate 快照迭代：cb / setter 内 cancel 或起新 tween 安全。
#   - sweep 时若 dead tween 有 owner（通常是 Layer），调用 owner._remove_tween_internal
#     摘除 Layer._tweens 引用，避免悬挂引用导致 Layer 长期不释放。
#
# 注：Task 3 仅实现 UPDATE 桶 tick；PHYSICS / REALTIME 桶在 Task 11 接通。
class_name TweenService extends Singleton

const KiteTween := preload("res://framework/tween/tween.gd")

# --- 内嵌调度桶 ---
class _Bucket:
	var _active: Array = []

	func add(tw: KiteTween) -> void:
		_active.append(tw)

	# 推进本桶。d 由调用方按时基传入：UPDATE/PHYSICS 用对应帧 delta，
	# REALTIME 用 wall clock delta（在 TweenService._on_update 内算好）
	func tick(d: float) -> void:
		# 快照迭代：cb / setter 内 cancel 当前 tween 或 起新 tween 加入 _active 都安全
		var snapshot: Array = _active.duplicate()
		for tw: KiteTween in snapshot:
			if tw._dead or tw._is_paused():
				continue
			tw._tick(d)
		if _any_dead():
			_sweep()

	func _any_dead() -> bool:
		for tw: KiteTween in _active:
			if tw._dead:
				return true
		return false

	# 清出 dead tween；若 dead tween 有 owner（Layer），通过 has_method 探测后回调
	# _remove_tween_internal 让 owner 同步摘除引用
	func _sweep() -> void:
		var keep: Array = []
		for tw: KiteTween in _active:
			if tw._dead:
				if tw._owner != null:
					var owner: Object = tw._owner.get_ref()
					if owner != null and owner.has_method("_remove_tween_internal"):
						owner._remove_tween_internal(tw)
			else:
				keep.append(tw)
		_active = keep

# --- 三 bucket（Task 11 接通 PHYSICS / REALTIME tick）---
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
	# REALTIME 桶：用真实 wall clock delta 推进，不受 Engine.time_scale 影响
	var now: int = Time.get_ticks_usec()
	var rt: float = float(now - _last_realtime_usec) / 1_000_000.0
	_last_realtime_usec = now
	_bucket_realtime.tick(rt)

func _on_physics_update(d: float) -> void:
	_bucket_physics.tick(d)

# 退出期清理：直接置 dead 不调 cb，避免业务回调访问已释放对象
func _on_destroy() -> void:
	for b: _Bucket in [_bucket_update, _bucket_physics, _bucket_realtime]:
		for tw: KiteTween in b._active:
			tw._dead = true
		b._active.clear()

# --- 全局 API ---
# 创建一个未注册的 KiteTween；调用方继续链式 to_xxx().play() 才注册
func tween(time_base: int = KiteTween.TimeBase.UPDATE) -> KiteTween:
	var tw := KiteTween.new(null)
	tw._time_base = time_base
	return tw

# KiteTween.play 内部调；按 time_base 路由到对应桶
func _register(tw: KiteTween) -> void:
	_bucket_for(tw._time_base).add(tw)

func _bucket_for(time_base: int) -> _Bucket:
	match time_base:
		KiteTween.TimeBase.PHYSICS:
			return _bucket_physics
		KiteTween.TimeBase.REALTIME:
			return _bucket_realtime
		_:
			return _bucket_update
