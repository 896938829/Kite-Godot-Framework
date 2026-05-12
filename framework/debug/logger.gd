# 带标签和级别过滤的日志器。注册为 autoload `KiteLog`。
# 命名 `KiteLog` 是为了避免与 Godot 4.x 内置的 `Logger` 类冲突。
extends Node

# 日志级别：值越大越严重。NONE 用于完全静默。
enum Level { DEBUG, INFO, WARN, ERROR, NONE }

var min_level: int = Level.DEBUG                          # 低于此级别的日志被丢弃
var to_file: bool = false                                 # 是否同时写入文件
var file_path: String = "user://log.txt"                  # 文件路径（user:// 跨平台用户目录）
var tag_filter: PackedStringArray = PackedStringArray()   # 白名单：非空时只放行列表内的 tag
var tag_block: PackedStringArray = PackedStringArray()    # 黑名单：列表内的 tag 一律屏蔽（优先级高于白名单）

# --- DebugLogPanel 接入 ---
# 最近 N 条已输出日志的环形缓冲；DebugLogPanel 在 panel 打开时通过 get_recent() 拉历史，
# 并 connect(log_emitted) 订阅新增。仅当 _should_log 放行的日志才入 buffer，与终端/文件输出一致。
const RECENT_LIMIT := 500
var _recent: Array = []  # Array[Dictionary{level, tag, msg, ts_ms}]
signal log_emitted(entry: Dictionary)

var _file: FileAccess = null

func _ready() -> void:
	if to_file:
		_file = FileAccess.open(file_path, FileAccess.WRITE)
		if _file == null:
			push_error("KiteLog: 无法打开日志文件 %s (error %d)" % [file_path, FileAccess.get_open_error()])
			to_file = false

func _exit_tree() -> void:
	# 退出时关闭文件句柄，避免日志丢尾
	if _file != null:
		_file.close()
		_file = null

# --- 公共 API：四个级别的快捷方法 ---

func debug(tag: StringName, msg: String) -> void:
	_log(Level.DEBUG, tag, msg)

func info(tag: StringName, msg: String) -> void:
	_log(Level.INFO, tag, msg)

func warn(tag: StringName, msg: String) -> void:
	_log(Level.WARN, tag, msg)

func error(tag: StringName, msg: String) -> void:
	_log(Level.ERROR, tag, msg)

# 判断一条日志是否应输出。级别 + 白/黑名单组合过滤。
func _should_log(level: int, tag: StringName) -> bool:
	if level < min_level or level == Level.NONE:
		return false
	# 白名单非空时，只允许列表内的 tag
	if not tag_filter.is_empty() and not tag_filter.has(String(tag)):
		return false
	# 黑名单永远生效，覆盖白名单
	if tag_block.has(String(tag)):
		return false
	return true

# 实际写日志：拼接行，按级别选择输出通道，可选写文件。
# 文件写入依赖 OS 缓冲；ERROR 级别强制 flush 确保关键日志不丢。
func _log(level: int, tag: StringName, msg: String) -> void:
	# DebugLogPanel tap：buffer 独立于 _should_log。
	# 设计动机：dev panel 想看的可能比 KiteLog 控制台输出更多（例如生产 KiteLog.min_level=ERROR
	# 时仍想 panel 里看 DEBUG）。Panel 自己有二级过滤，所以这里全收。
	# DEBUG/INFO 仍受 KiteLog 自身过滤约束 → 不会刷屏 console。
	var entry: Dictionary = {
		"level": level,
		"tag": tag,
		"msg": msg,
		"ts_ms": Time.get_ticks_msec(),
	}
	_recent.append(entry)
	if _recent.size() > RECENT_LIMIT:
		_recent.pop_front()
	log_emitted.emit(entry)
	# 输出通道：受 _should_log 把关
	if not _should_log(level, tag):
		return
	var ms := int(fmod(Time.get_unix_time_from_system(), 1.0) * 1000)
	var line := "[%s.%03d][%s][%s] %s" % [
		Time.get_time_string_from_system(),
		ms,
		_level_str(level),
		tag,
		msg,
	]
	# WARN/ERROR 走 Godot 内建通道，编辑器会高亮和定位
	match level:
		Level.WARN:
			push_warning(line)
		Level.ERROR:
			push_error(line)
		_:
			print(line)
	if _file != null:
		_file.store_line(line)
		if level >= Level.ERROR:
			_file.flush()

# DebugLogPanel 拉历史：返回最近 N 条已输出日志的快照
func get_recent() -> Array:
	return _recent.duplicate()

# 测试 / 切场景清缓冲
func clear_recent() -> void:
	_recent.clear()

func _level_str(level: int) -> String:
	match level:
		Level.DEBUG: return "DEBUG"
		Level.INFO: return "INFO"
		Level.WARN: return "WARN"
		Level.ERROR: return "ERROR"
		_: return "?"
