extends "res://framework/core/layer.gd"

func _init(p_parent: RefCounted) -> void:
	super._init(p_parent)
	node.name = "LogDemoLayer"

func log_at(level: int, tag_str: String, msg: String) -> void:
	var tag: StringName = StringName(tag_str)
	match level:
		KiteLog.Level.DEBUG: KiteLog.debug(tag, msg)
		KiteLog.Level.INFO:  KiteLog.info(tag, msg)
		KiteLog.Level.WARN:  KiteLog.warn(tag, msg)
		KiteLog.Level.ERROR: KiteLog.error(tag, msg)

func apply_filter(allow_csv: String, block_csv: String) -> void:
	var allow: PackedStringArray = PackedStringArray()
	for s in allow_csv.split(",", false):
		var trimmed: String = s.strip_edges()
		if not trimmed.is_empty():
			allow.append(trimmed)
	var block: PackedStringArray = PackedStringArray()
	for s in block_csv.split(",", false):
		var trimmed2: String = s.strip_edges()
		if not trimmed2.is_empty():
			block.append(trimmed2)
	KiteLog.tag_filter = allow
	KiteLog.tag_block = block

func apply_min_level(level: int) -> void:
	KiteLog.min_level = level

func apply_file(to_file: bool, file_path: String) -> void:
	KiteLog.to_file = to_file
	if not file_path.is_empty():
		KiteLog.file_path = file_path
