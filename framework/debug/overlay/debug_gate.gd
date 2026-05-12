# KiteDebug 激活与密码门。
#
# 职责：
#   1. allow_direct_open()：编辑器或 debug build 跳门（开发体验）
#   2. release 版：弹密码框（pw_dialog）→ 校验 → 错误锁
#   3. 错误锁：连续 3 次错 → 锁 5 分钟，KiteLog.warn 记 device_id+ts
#   4. 持久化：fails 与 locked_until 写 user://kite_debug.cfg，跨会话保持
#
# 设计要点：
#   - 不入 SingletonRegistry，由 KiteDebug autoload 持有；未激活时唯一开销是 fails 字段
#   - try_password() 为测试入口（不依赖 UI）；request_unlock() 走完整 dialog 流程
#   - 锁定中即使输对密码也拒绝（防爆破窗口）
class_name DebugGate
extends RefCounted

const _PwHash := preload("res://framework/debug/overlay/_internal/pw_hash.gd")
const _Persistence := preload("res://framework/debug/overlay/_internal/persistence.gd")
const _PwDialog := preload("res://framework/debug/overlay/_internal/pw_dialog.gd")

# 错误阈值与锁定时长
const _MAX_TRIES := 3
const _LOCK_SEC := 300.0  # 5 分钟

# 日志 tag
const _LOG_TAG := &"debug_gate"

# 当前累计错误次数
var _fails: int = 0
# 锁定截止 unix 时间（0 = 未锁）
var _locked_until: float = 0.0

func _init() -> void:
	# 启动时还原持久化状态：上次已锁则继续锁，已错过的次数也保留
	var p: Dictionary = _Persistence.load_gate()
	_fails = int(p.get("fails", 0))
	_locked_until = float(p.get("locked_until", 0.0))

# 编辑器打开 / OS.is_debug_build() 跳门。
func allow_direct_open() -> bool:
	if Engine.is_editor_hint():
		return true
	return OS.is_debug_build()

# 当前是否处于锁定窗口
func is_locked() -> bool:
	return _now() < _locked_until

# 剩余锁定秒数（用于 UI 提示）
func remaining_lock_sec() -> float:
	return maxf(0.0, _locked_until - _now())

# release 版调用：弹密码框；密码对则调 cb_success（无参 Callable）
# host：把 dialog 挂上去的 Node（通常是 KiteDebug autoload 或 overlay 容器）
func request_unlock(host: Node, cb_success: Callable) -> void:
	if is_locked():
		# 锁定中：不弹框，发警告
		KiteLog.warn(_LOG_TAG, "locked, %ds remaining" % int(remaining_lock_sec()))
		return
	var dlg: AcceptDialog = _PwDialog.new()
	host.add_child(dlg)
	# Lambda 捕获 dlg 与 cb_success 一并交给 _handle_submit
	dlg.submitted.connect(func(input: String) -> void:
		_handle_submit(input, dlg, cb_success)
	)
	dlg.popup_centered()

# 内部：dialog 提交回调
func _handle_submit(input: String, dlg: AcceptDialog, cb_success: Callable) -> void:
	if _PwHash.verify(input):
		_fails = 0
		_persist()
		dlg.queue_free()
		if cb_success.is_valid():
			cb_success.call()
		return
	# 失败：累加，达阈值则锁
	_fails += 1
	if _fails >= _MAX_TRIES:
		_locked_until = _now() + _LOCK_SEC
		_fails = 0
		KiteLog.warn(_LOG_TAG, "lock device=%s ts=%s" % [
			OS.get_unique_id(),
			Time.get_datetime_string_from_system(),
		])
		_persist()
		dlg.queue_free()
	else:
		dlg.show_error("密码错误（剩余 %d 次）" % (_MAX_TRIES - _fails))
		_persist()

# 测试入口：跳过 UI，直接喂密码。返回是否通过。
# 行为与 _handle_submit 一致：失败累加，达阈值锁定，正确则清零。
func try_password(input: String) -> bool:
	if is_locked():
		return false
	if _PwHash.verify(input):
		_fails = 0
		_persist()
		return true
	_fails += 1
	if _fails >= _MAX_TRIES:
		_locked_until = _now() + _LOCK_SEC
		_fails = 0
	_persist()
	return false

# 测试隔离：清零状态并落盘（避免 cfg 残留污染下条 case）
func reset_for_test() -> void:
	_fails = 0
	_locked_until = 0.0
	_persist()

func _persist() -> void:
	_Persistence.save_gate({"fails": _fails, "locked_until": _locked_until})

func _now() -> float:
	return Time.get_unix_time_from_system()
