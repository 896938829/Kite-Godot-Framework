# KiteProfileFramePump —— KiteProfile 的唯一 Node autoload。
#
# 职责：
#   1. 每帧 _process 检查 ENABLED；启用时做帧末 sweep（清未配对 begin）
#   2. 累积 delta 到 _accum_sec；按当前 KiteProfile._period 到点 flush
#   3. _ready 调一次 KiteProfile._bind_console 订阅 DebugConsole perf_* 指令
#
# 设计要点：
#   - 未启用：_process 一个 if 短路返回，近零开销
#   - PER_FRAME：should_flush=true 每帧执行；_accum_sec 仍归 0 保持周期切换语义干净
#   - autoload 名 KiteProfileFramePump（避撞 KiteDebug）
extends Node

const KiteProfile := preload("res://framework/debug/perf/kite_profile.gd")

var _accum_sec: float = 0.0

func _ready() -> void:
	# 启动期订阅 DebugConsole 5 条 perf 指令
	KiteProfile._bind_console()

# 每帧驱动：先 sweep 未配对 begin，再判周期到点 flush。
func _process(delta: float) -> void:
	if not KiteProfile.ENABLED:
		return
	KiteProfile._frame_end_sweep()

	_accum_sec += delta
	var period: KiteProfile.Period = KiteProfile.get_period()
	var should_flush: bool = false
	match period:
		KiteProfile.Period.PER_FRAME: should_flush = true
		KiteProfile.Period.PER_1S:    should_flush = _accum_sec >= 1.0
		KiteProfile.Period.PER_5S:    should_flush = _accum_sec >= 5.0
		KiteProfile.Period.PER_30S:   should_flush = _accum_sec >= 30.0
		KiteProfile.Period.PER_60S:   should_flush = _accum_sec >= 60.0

	if should_flush:
		KiteProfile._flush(period)
		_accum_sec = 0.0

# KiteProfile.disable() 调用以清周期累加器（防 enable 重启后立刻 flush 残留时间）
func _reset_accum() -> void:
	_accum_sec = 0.0
