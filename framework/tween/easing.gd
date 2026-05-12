# KiteEasing：Penner 标准缓动函数集（无引擎依赖）。
# apply(curve, t) 接收 [0,1] 进度，返回缓动后进度（端点恒为 0/1）。
# 设计：所有曲线均为静态 pure 函数；端点必须严格命中 0/1（KiteTween 依赖此性质保证段终值精确）。
# 不含 BACK / ELASTIC / BOUNCE：本曲线集承诺单调非降，便于 yoyo / repeat 推理。
class_name KiteEasing extends RefCounted

# 16 条曲线编号：LINEAR + SINE/QUAD/CUBIC/QUART/EXPO × IN/OUT/IN_OUT
# 命名 Ease（不用 Curve，避免与 Godot 内建 Curve 类冲突）
enum Ease {
	LINEAR,
	SINE_IN, SINE_OUT, SINE_IN_OUT,
	QUAD_IN, QUAD_OUT, QUAD_IN_OUT,
	CUBIC_IN, CUBIC_OUT, CUBIC_IN_OUT,
	QUART_IN, QUART_OUT, QUART_IN_OUT,
	EXPO_IN, EXPO_OUT, EXPO_IN_OUT,
}

# 单点求值。t 期望 ∈ [0,1]；调用方负责裁剪（KiteTween._tick 已 clamp）。
# 返回值 ∈ [0,1]（理论上）；EXPO 系列在端点用 is_equal_approx 保零保一，避免 pow 数值漂移。
static func apply(curve: int, t: float) -> float:
	match curve:
		Ease.LINEAR:
			return t
		# SINE：基于半个余弦/正弦周期；曲率柔和，常用于 UI 入场
		Ease.SINE_IN:
			return 1.0 - cos(t * PI * 0.5)
		Ease.SINE_OUT:
			return sin(t * PI * 0.5)
		Ease.SINE_IN_OUT:
			return -(cos(PI * t) - 1.0) * 0.5
		# QUAD：t² 系列；中等曲率
		Ease.QUAD_IN:
			return t * t
		Ease.QUAD_OUT:
			return 1.0 - (1.0 - t) * (1.0 - t)
		Ease.QUAD_IN_OUT:
			return 2.0 * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 2.0) * 0.5
		# CUBIC：t³ 系列；曲率比 QUAD 更尖
		Ease.CUBIC_IN:
			return t * t * t
		Ease.CUBIC_OUT:
			return 1.0 - pow(1.0 - t, 3.0)
		Ease.CUBIC_IN_OUT:
			return 4.0 * t * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 3.0) * 0.5
		# QUART：t⁴ 系列；明显的"缓后猛冲"或"猛冲后缓停"
		Ease.QUART_IN:
			return t * t * t * t
		Ease.QUART_OUT:
			return 1.0 - pow(1.0 - t, 4.0)
		Ease.QUART_IN_OUT:
			return 8.0 * t * t * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 4.0) * 0.5
		# EXPO：指数曲线；端点用 is_equal_approx 锚定 0/1，避免 2^(-∞ 近似) 漂移
		Ease.EXPO_IN:
			return 0.0 if is_equal_approx(t, 0.0) else pow(2.0, 10.0 * t - 10.0)
		Ease.EXPO_OUT:
			return 1.0 if is_equal_approx(t, 1.0) else 1.0 - pow(2.0, -10.0 * t)
		Ease.EXPO_IN_OUT:
			if is_equal_approx(t, 0.0): return 0.0
			if is_equal_approx(t, 1.0): return 1.0
			return pow(2.0, 20.0 * t - 10.0) * 0.5 if t < 0.5 \
				else (2.0 - pow(2.0, -20.0 * t + 10.0)) * 0.5
		_:
			# 未知 curve 值：降级 LINEAR 而非 push_error，保证调用安全
			return t
