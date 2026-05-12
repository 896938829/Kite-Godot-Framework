# KiteDebug 持久化读写。
#
# 落盘文件：user://kite_debug.cfg（ConfigFile，跨平台一致 INI 风格）。
#
# 存放分组：
#   [gate]    fails / locked_until         —— 错误计数与锁定截止时间
#   [overlay] position / size / collapsed  —— 叠层位置/尺寸/收起态
#   [console] history (Array[String])      —— 命令历史，上限 100 条
#
# 全部使用 static 方法：避免持有 ConfigFile 实例的状态污染；每次调用都 load+save，
# 写入频次极低（关闭 overlay 时 / 命令执行后），磁盘 IO 不是瓶颈。
extends RefCounted

const _PATH := "user://kite_debug.cfg"

# 命令历史上限：FIFO，超出从头丢弃。
const HISTORY_LIMIT := 100

# 打开（或新建空）ConfigFile。
# 不存在文件不视为错误（首次启动场景）；其他错误打印 warning 但仍返回空 ConfigFile，
# 让上层流程继续运行（debug 工具不应因为持久化失败而崩业务）。
static func _open_read() -> ConfigFile:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND and err != ERR_FILE_CANT_OPEN:
		push_warning("kite_debug.cfg load err=%d" % err)
	return cfg

static func _save(cfg: ConfigFile) -> void:
	var err: int = cfg.save(_PATH)
	if err != OK:
		push_warning("kite_debug.cfg save err=%d" % err)

# --- gate 段 ---

static func load_gate() -> Dictionary:
	var cfg := _open_read()
	return {
		"fails": int(cfg.get_value("gate", "fails", 0)),
		"locked_until": float(cfg.get_value("gate", "locked_until", 0.0)),
	}

static func save_gate(d: Dictionary) -> void:
	var cfg := _open_read()
	cfg.set_value("gate", "fails", int(d.get("fails", 0)))
	cfg.set_value("gate", "locked_until", float(d.get("locked_until", 0.0)))
	_save(cfg)

# --- overlay 几何 ---

static func load_overlay() -> Dictionary:
	var cfg := _open_read()
	return {
		"position": cfg.get_value("overlay", "position", Vector2.ZERO),
		"size": cfg.get_value("overlay", "size", Vector2(360, 480)),
		"collapsed": bool(cfg.get_value("overlay", "collapsed", true)),
	}

static func save_overlay(d: Dictionary) -> void:
	var cfg := _open_read()
	cfg.set_value("overlay", "position", d.get("position", Vector2.ZERO))
	cfg.set_value("overlay", "size", d.get("size", Vector2(360, 480)))
	cfg.set_value("overlay", "collapsed", bool(d.get("collapsed", true)))
	_save(cfg)

# --- console 历史 ---

# 读历史。返回强类型 Array[String]，避免上层重复 cast。
static func load_history() -> Array[String]:
	var cfg := _open_read()
	var raw: Variant = cfg.get_value("console", "history", [])
	var out: Array[String] = []
	if raw is Array:
		for x in raw:
			out.append(String(x))
	return out

# 写历史。截取末尾 HISTORY_LIMIT 条（保留最近）。
static func save_history(history: Array) -> void:
	var trimmed: Array[String] = []
	var start: int = maxi(0, history.size() - HISTORY_LIMIT)
	for i in range(start, history.size()):
		trimmed.append(String(history[i]))
	var cfg := _open_read()
	cfg.set_value("console", "history", trimmed)
	_save(cfg)

# 删除整个 cfg（测试隔离用）。
static func wipe_for_test() -> void:
	if FileAccess.file_exists(_PATH):
		DirAccess.remove_absolute(_PATH)
