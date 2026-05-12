# KiteTimer：轻量定时器句柄。由 TimerService 创建，调用方持引用以 cancel/pause/resume。
# 设计：纯数据 + 控制 API，不知道 scheduler / Layer 存在。
# _user_paused / _owner_paused 正交分离：用户主动 pause 与 Layer 暂停联动互不污染。
class_name KiteTimer extends RefCounted

enum TimeBase { UPDATE, PHYSICS, REALTIME }

var _interval: float
var _remaining: float
var _cb: Callable
var _repeat: bool = false
var _count: int = -1                   # -1 = 无限；>0 = 剩余触发次数
var _time_base: int = TimeBase.UPDATE
var _owner: WeakRef = null             # Layer 弱引用；null = 全局
var _dead: bool = false
var _user_paused: bool = false
var _owner_paused: bool = false

# 内部构造，外部走 TimerService.delay/every（包括 Layer 的 delay/every 转发）
func _init(interval: float, cb: Callable, repeat: bool, count: int,
		time_base: int, owner: Object) -> void:
	_interval = interval
	_remaining = interval
	_cb = cb
	_repeat = repeat
	_count = count
	_time_base = time_base
	if owner != null:
		_owner = weakref(owner)

func cancel() -> void:                 # 幂等：重复调用无副作用
	_dead = true

func pause() -> void:                  # 用户主动暂停
	_user_paused = true

func resume() -> void:                 # 用户主动恢复
	_user_paused = false

func is_alive() -> bool:
	return not _dead

func get_remaining() -> float:
	return _remaining

# 内部：scheduler / Layer 调用
func _set_owner_paused(b: bool) -> void:
	_owner_paused = b

func _is_paused() -> bool:
	return _user_paused or _owner_paused
