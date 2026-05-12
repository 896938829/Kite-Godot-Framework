# KiteDebug Log 面板：tail KiteLog + 级别 / tag 过滤 + 暂停滚动。
#
# 数据模型：
#   - 启用 panel 时调 enable()：拉 KiteLog.get_recent() 当历史种子 + 订阅 log_emitted
#   - 新增日志 push 到 _live_buffer（独立的 ring buffer，与 KiteLog._recent 解耦
#     —— 这样即使 KiteLog 自己 clear_recent，panel 看到的历史仍保留）
#   - snapshot() 返回过滤后的 entries；UI 拿来渲染
#
# 过滤 = panel 自家的二级筛选：KiteLog 自己有 min_level/tag_filter/tag_block；
# 这里再加一层（仅影响显示，不影响输出/落盘/订阅）。
#
# 暂停滚动是纯 UI 行为（PanelView 自己管 scroll 位置）；数据层 snapshot 始终返回最新。
class_name DebugLogPanel
extends RefCounted

# UI 显示历史上限（独立于 KiteLog.RECENT_LIMIT）
const _BUF_LIMIT := 1000

# --- 静态状态 ---

static var _enabled: bool = false
static var _live_buffer: Array = []
# 过滤
static var _filter_min_level: int = 0  # 与 KiteLog.Level.DEBUG 同值；不直接引用避免 cycle
static var _filter_tag_whitelist: PackedStringArray = PackedStringArray()
static var _filter_tag_block: PackedStringArray = PackedStringArray()
# 已注册到 KiteLog.log_emitted 的 callable；disable 时取消
static var _subscribed_cb: Callable = Callable()

# --- 生命周期 ---

# 接入 KiteLog：拉历史 + 订阅新增。可重复调用（幂等）。
static func enable() -> void:
	if _enabled:
		return
	_enabled = true
	_live_buffer = KiteLog.get_recent()
	# Callable 绑回静态分发函数；存下来便于 disable
	_subscribed_cb = Callable(DebugLogPanel, "_on_log_emitted")
	KiteLog.log_emitted.connect(_subscribed_cb)

# 解除订阅；panel 关闭或场景切换调用。
static func disable() -> void:
	if not _enabled:
		return
	_enabled = false
	if _subscribed_cb.is_valid() and KiteLog.log_emitted.is_connected(_subscribed_cb):
		KiteLog.log_emitted.disconnect(_subscribed_cb)
	_subscribed_cb = Callable()

static func is_enabled() -> bool:
	return _enabled

# KiteLog 订阅回调
static func _on_log_emitted(entry: Dictionary) -> void:
	_live_buffer.append(entry)
	if _live_buffer.size() > _BUF_LIMIT:
		_live_buffer.pop_front()

# --- 过滤 ---

static func set_min_level(level: int) -> void:
	_filter_min_level = level

static func set_tag_whitelist(tags: PackedStringArray) -> void:
	_filter_tag_whitelist = tags

static func set_tag_block(tags: PackedStringArray) -> void:
	_filter_tag_block = tags

# 单元 + 整体测试用：完全重置（含订阅状态）
static func _reset_for_test() -> void:
	disable()
	_live_buffer.clear()
	_filter_min_level = 0
	_filter_tag_whitelist = PackedStringArray()
	_filter_tag_block = PackedStringArray()

# --- 查询 ---

# 过滤后的快照。UI 直接拿来渲染。
static func snapshot() -> Array:
	var out: Array = []
	for e: Dictionary in _live_buffer:
		if _passes(e):
			out.append(e)
	return out

# 全量缓冲（不过滤），便于诊断
static func raw() -> Array:
	return _live_buffer.duplicate()

static func _passes(e: Dictionary) -> bool:
	if int(e["level"]) < _filter_min_level:
		return false
	var tag_str: String = String(e["tag"])
	if not _filter_tag_whitelist.is_empty() and not _filter_tag_whitelist.has(tag_str):
		return false
	if _filter_tag_block.has(tag_str):
		return false
	return true
