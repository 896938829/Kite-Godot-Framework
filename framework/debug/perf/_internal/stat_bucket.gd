# KiteProfile 单 key 累加器（_KiteProfileBucket）。
# 每个 tag 一个 bucket，FramePump 周期到点调 snapshot_and_reset() 拉走数据并清零。
#
# 设计要点：
# - PackedInt64Array 存周期内每次调用 us（P95 计算用），周期末原地 sort 取 95% 位置。
#   选 sort 而非 t-digest：周期内 N 一般不超过万级，sort 简单且无浮点误差；t-digest
#   实现复杂度收益不抵。
# - count/total/max 直接累加，O(1) per record；P95 才需 sort（仅周期末一次 O(N log N)）。
# - 不存 min：profile 场景里"最快一次"通常无意义（多数为 0us 量级或纯抖动）。
extends RefCounted

var count: int = 0
var total_us: int = 0
var max_us: int = 0
var samples: PackedInt64Array = PackedInt64Array()

# 记一次调用耗时。仅 KiteProfile.end 调用；不做线程同步（框架全主线程）。
func record(elapsed_us: int) -> void:
	count += 1
	total_us += elapsed_us
	if elapsed_us > max_us:
		max_us = elapsed_us
	samples.push_back(elapsed_us)

# 拍快照并清零，返回 {count, total_us, avg_us, max_us, p95_us}。
# 周期到点 FramePump._flush 调用；调用后 bucket 进入新周期空状态。
# avg_us 用 max(count, 1) 避免 count=0 除零；count=0 时 snap 字段全 0。
func snapshot_and_reset() -> Dictionary:
	var avg: int = total_us / max(count, 1)
	var p95: int = _p95(samples)
	var snap: Dictionary = {
		"count": count,
		"total_us": total_us,
		"avg_us": avg if count > 0 else 0,
		"max_us": max_us,
		"p95_us": p95,
	}
	count = 0
	total_us = 0
	max_us = 0
	samples.clear()
	return snap

# P95：原地 sort + 取 95% 位置元素。空数组返回 0。
# idx 用 floor(N * 0.95)；min 兜底防越界（虽然理论上不会发生）。
static func _p95(arr: PackedInt64Array) -> int:
	if arr.is_empty():
		return 0
	arr.sort()
	# 线性最近 rank：idx = floor((N-1) * 0.95)。100 个 [1..100] 样本 → idx=94 → 值 95。
	var idx: int = int(float(arr.size() - 1) * 0.95)
	return arr[idx]
