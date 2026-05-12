# 通用环形缓冲（HUD FPS 平均、未来其他滑动窗指标用）。
#
# 容量固定，push 满了覆盖最旧值。avg() 只对已写入的位置求平均，
# 第一次未写满前不会被默认值（0）拉低。
extends RefCounted

var _buf: Array = []
var _capacity: int = 0
# 下次写入位置；当 _full=false 时也代表“已写入元素数”
var _head: int = 0
var _full: bool = false

func _init(capacity: int) -> void:
	_capacity = maxi(1, capacity)
	_buf.resize(_capacity)

func push(v: float) -> void:
	_buf[_head] = v
	_head = (_head + 1) % _capacity
	if _head == 0:
		_full = true

# 已写入元素数（满后恒为 capacity）
func size() -> int:
	return _capacity if _full else _head

func is_empty() -> bool:
	return not _full and _head == 0

# 当前所有有效元素的平均值；空时返回 0.0
func avg() -> float:
	var n: int = size()
	if n == 0:
		return 0.0
	var s: float = 0.0
	for i in n:
		s += float(_buf[i])
	return s / float(n)

func clear() -> void:
	_head = 0
	_full = false
	for i in _capacity:
		_buf[i] = 0.0
