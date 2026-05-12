# KiteDebug 指令配置 codegen。
#
# 入口：`godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd`
#
# 输入：`framework/debug/overlay/debug_commands.csv`
# 输出：`generated/debug/debug_commands.gd`（产物入 git，与 datatable 同套路）
#
# CSV 列（首行 = header，后续行 = 数据；# 起首行 = 注释）：
#   id            标识符 → 转大写为 `DebugCmds.<ID>` 常量名
#   event_name    EventBus 事件名（StringName）
#   arg_names     参数名，多个用 `|` 分隔（无参可空）
#   arg_types     与 arg_names 一一对应的类型名（String/int/float/bool）
#   arg_required  与 arg_names 一一对应的 1/0（必填/选填）
#   help          帮助文本
#
# 产物 schema（DebugCmds 类）：
#   class_name DebugCmds extends RefCounted
#   const SPAWN := &"debug.cmd.spawn"
#   const META := { &"spawn": { event, args, help }, ... }
#   args 元素 = { name: String, type: int(TYPE_*), required: bool }
#
# 不复用 datatable codegen：那条流水线假设 CSV 第 2 行是类型注解，与本表 schema 不兼容。
extends SceneTree

const _CSV_PATH := "res://framework/debug/overlay/debug_commands.csv"
const _OUT_PATH := "res://generated/debug/debug_commands.gd"

func _init() -> void:
	var ok: bool = generate(_CSV_PATH, _OUT_PATH)
	quit(0 if ok else 1)

# 主入口。可被测试直接调（不依赖 SceneTree 行为）。
static func generate(csv_path: String, out_path: String) -> bool:
	var rows: Array = _read_csv(csv_path)
	if rows.is_empty():
		push_error("cmd_codegen: no rows in " + csv_path)
		return false
	var header: PackedStringArray = rows[0]
	var data: Array = rows.slice(1)

	# header 列定位
	var col: Dictionary = {}
	for i in header.size():
		col[String(header[i]).strip_edges()] = i
	var required_cols := ["id", "event_name", "arg_names", "arg_types", "arg_required", "help"]
	for c in required_cols:
		if not col.has(c):
			push_error("cmd_codegen: header missing column '%s' in %s" % [c, csv_path])
			return false

	# 输出目录
	var out_dir: String = out_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(out_dir):
		var err: int = DirAccess.make_dir_recursive_absolute(out_dir)
		if err != OK:
			push_error("cmd_codegen: cannot create dir %s err=%d" % [out_dir, err])
			return false

	var lines: Array = []
	lines.append("# AUTO-GENERATED from %s. Do not edit." % csv_path)
	lines.append("# 重新生成：godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd")
	lines.append("class_name DebugCmds extends RefCounted")
	lines.append("")

	# 第 1 段：常量族（id 大写 → event_name StringName）
	for row: PackedStringArray in data:
		var id_str: String = String(row[col["id"]]).strip_edges()
		var event: String = String(row[col["event_name"]]).strip_edges()
		if id_str.is_empty() or event.is_empty():
			continue
		var const_name: String = id_str.to_upper()
		lines.append("const %s := &\"%s\"" % [const_name, event])
	lines.append("")

	# 第 2 段：META 字典
	lines.append("const META := {")
	for row: PackedStringArray in data:
		var id_str: String = String(row[col["id"]]).strip_edges()
		var event: String = String(row[col["event_name"]]).strip_edges()
		if id_str.is_empty() or event.is_empty():
			continue
		var arg_names_raw: String = String(row[col["arg_names"]]).strip_edges()
		var arg_types_raw: String = String(row[col["arg_types"]]).strip_edges()
		var arg_required_raw: String = String(row[col["arg_required"]]).strip_edges()
		var help: String = String(row[col["help"]]).strip_edges()

		var arg_entries: Array = _build_args(arg_names_raw, arg_types_raw, arg_required_raw, id_str)

		lines.append("\t&\"%s\": {" % id_str)
		lines.append("\t\t\"event\": &\"%s\"," % event)
		lines.append("\t\t\"args\": [")
		for a: Dictionary in arg_entries:
			lines.append("\t\t\t{\"name\": \"%s\", \"type\": %s, \"required\": %s},"
					% [a["name"], _type_const_name(a["type"]), str(a["required"]).to_lower()])
		lines.append("\t\t],")
		lines.append("\t\t\"help\": \"%s\"," % help.replace("\"", "\\\""))
		lines.append("\t},")
	lines.append("}")

	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("cmd_codegen: write failed: " + out_path)
		return false
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("cmd_codegen: wrote %s (%d commands)" % [out_path, data.size()])
	return true

# 读 CSV → Array[PackedStringArray]，跳过空行/注释行。
static func _read_csv(path: String) -> Array:
	if not FileAccess.file_exists(path):
		push_error("cmd_codegen: csv not found: " + path)
		return []
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("cmd_codegen: csv open failed: " + path)
		return []
	var out: Array = []
	while not f.eof_reached():
		var raw: PackedStringArray = f.get_csv_line()
		if raw.size() == 0:
			continue
		if raw.size() == 1 and raw[0].strip_edges().is_empty():
			continue
		if raw[0].begins_with("#"):
			continue
		out.append(raw)
	f.close()
	return out

# 拆三列（names/types/required）→ args 数组。空字符串视为无参。
# 长度对齐校验失败时记 push_error 但保留已对齐的部分。
static func _build_args(names_raw: String, types_raw: String, required_raw: String, id_for_log: String) -> Array:
	if names_raw.is_empty():
		return []
	var names: PackedStringArray = names_raw.split("|", false)
	var types: PackedStringArray = types_raw.split("|", false)
	var requireds: PackedStringArray = required_raw.split("|", false)
	if names.size() != types.size():
		push_error("cmd_codegen[%s]: arg_names(%d) vs arg_types(%d) length mismatch"
				% [id_for_log, names.size(), types.size()])
	var out: Array = []
	for i in names.size():
		if i >= types.size():
			break
		var ty: String = types[i].strip_edges()
		# required 列可短于 names；缺失视为 0（选填）
		var req_str: String = requireds[i].strip_edges() if i < requireds.size() else "0"
		out.append({
			"name": names[i].strip_edges(),
			"type": ty,
			"required": req_str == "1" or req_str.to_lower() == "true",
		})
	return out

# 把类型字符串映射为代码里的 TYPE_* 常量字面量。
static func _type_const_name(type_str: String) -> String:
	match type_str:
		"String": return "TYPE_STRING"
		"StringName": return "TYPE_STRING_NAME"
		"int": return "TYPE_INT"
		"float": return "TYPE_FLOAT"
		"bool": return "TYPE_BOOL"
		_:
			push_warning("cmd_codegen: unsupported type '%s', falling back to TYPE_STRING" % type_str)
			return "TYPE_STRING"
