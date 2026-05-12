# 代码生成器：读 manifest + CSV header/types → 写出强类型 Row 类 + bootstrap autoload。
# 入口：godot --headless --script res://framework/datatable/codegen.gd
# (extends SceneTree 让它能作为 --script 启动入口；编辑器内同样跑这条命令)
#
# 工作流：
#   1. 读 res://data/datatables.json
#   2. 对每张表：读 CSV 头 2 行（列名 + 类型）
#   3. 生成 <gen_dir>/<id>_row.gd  ：class_name <RowClass> + typed vars + from_dict
#   4. 生成 <gen_dir>/_bootstrap.gd：autoload，_ready 内 register_row_factory(...)
#
# 幂等：每次全量覆盖。生成产物入 git。
extends SceneTree

const _CsvParser := preload("res://framework/datatable/csv_parser.gd")
const _MANIFEST_PATH := "res://data/datatables.json"

func _init() -> void:
	var ok := generate(_MANIFEST_PATH)
	# --script 跑完直接退出；非零退出码留给 CI 失败
	quit(0 if ok else 1)

# 主入口；返回是否成功。可被测试直接调（不依赖 SceneTree 行为）。
static func generate(manifest_path: String) -> bool:
	if not FileAccess.file_exists(manifest_path):
		push_error("codegen: manifest not found: " + manifest_path)
		return false
	var f: FileAccess = FileAccess.open(manifest_path, FileAccess.READ)
	if f == null:
		push_error("codegen: open manifest failed: " + manifest_path)
		return false
	var manifest: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(manifest) != TYPE_DICTIONARY:
		push_error("codegen: manifest is not a JSON object")
		return false
	var gen_dir: String = String(manifest.get("gen_dir", "res://generated/datatable"))
	var tables: Array = manifest.get("tables", [])
	# 确保输出目录存在
	if not DirAccess.dir_exists_absolute(gen_dir):
		var err: int = DirAccess.make_dir_recursive_absolute(gen_dir)
		if err != OK:
			push_error("codegen: cannot create gen_dir %s err=%d" % [gen_dir, err])
			return false
	var bootstrap_lines: Array = []
	bootstrap_lines.append("# AUTO-GENERATED. Do not edit.")
	bootstrap_lines.append("# autoload: DataTableBootstrap. 必须在 DataTableManager 之后加载。")
	bootstrap_lines.append("extends Node")
	bootstrap_lines.append("")
	# 注入路径前置声明：每个 RowClass 通过 class_name 注册，from_dict 是 static func
	for entry: Dictionary in tables:
		var rc: String = String(entry.get("row_class", ""))
		if rc.is_empty():
			continue
		# 不加 const 引用，class_name 全局可见
	bootstrap_lines.append("func _ready() -> void:")
	var any := false
	for entry: Dictionary in tables:
		var ok := _emit_row_class(entry, gen_dir)
		if not ok:
			continue
		any = true
		var id_str: String = String(entry.get("id", ""))
		var rc: String = String(entry.get("row_class", ""))
		bootstrap_lines.append("\tDataTableManager.register_row_factory(&\"%s\", %s.from_dict)" % [id_str, rc])
	if not any:
		bootstrap_lines.append("\tpass")
	var bootstrap_path := gen_dir.path_join("_bootstrap.gd")
	var bf: FileAccess = FileAccess.open(bootstrap_path, FileAccess.WRITE)
	if bf == null:
		push_error("codegen: write bootstrap failed: " + bootstrap_path)
		return false
	bf.store_string("\n".join(bootstrap_lines) + "\n")
	bf.close()
	print("codegen: wrote %s" % bootstrap_path)
	return true

# 单表 RowClass 生成。返回是否成功。
static func _emit_row_class(entry: Dictionary, gen_dir: String) -> bool:
	var id_str: String = String(entry.get("id", ""))
	var csv_path: String = String(entry.get("csv", ""))
	var row_class: String = String(entry.get("row_class", ""))
	var key_col: String = String(entry.get("key", "id"))
	if id_str.is_empty() or csv_path.is_empty() or row_class.is_empty():
		push_error("codegen: table entry incomplete: " + str(entry))
		return false
	# 读 header + types（第 1、2 个有效行）
	var pair: Dictionary = _read_csv_header(csv_path)
	if pair.is_empty():
		return false
	var headers: PackedStringArray = pair["headers"]
	var types: PackedStringArray = pair["types"]
	# 生成
	var lines: Array = []
	lines.append("# AUTO-GENERATED from %s. Do not edit." % csv_path)
	lines.append("class_name %s extends RefCounted" % row_class)
	lines.append("")
	for i in headers.size():
		var col: String = headers[i].strip_edges()
		var ty: String = types[i].strip_edges()
		var gd_type: String = _gd_type_for(ty)
		var default: String = _gd_default_for(ty)
		lines.append("var %s: %s = %s" % [col, gd_type, default])
	lines.append("")
	lines.append("static func from_dict(d: Dictionary) -> %s:" % row_class)
	lines.append("\tvar r := %s.new()" % row_class)
	for i in headers.size():
		var col: String = headers[i].strip_edges()
		var ty: String = types[i].strip_edges()
		var default: String = _gd_default_for(ty)
		# d.get 可能是任意 Variant；用类型 cast 强制
		var cast: String = _cast_expr(ty, "d.get(&\"%s\", %s)" % [col, default])
		lines.append("\tr.%s = %s" % [col, cast])
	lines.append("\treturn r")
	# id 列若没在 header 里，警告
	if not _array_has(headers, key_col):
		push_warning("codegen: %s: key column '%s' not in CSV headers" % [id_str, key_col])
	var out_path := gen_dir.path_join(id_str + "_row.gd")
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("codegen: write row class failed: " + out_path)
		return false
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("codegen: wrote %s" % out_path)
	return true

# 只读取 CSV 前 2 个有效行（列名 + 类型）。失败返回空字典。
static func _read_csv_header(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("codegen: csv not found: " + path)
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("codegen: csv open failed: " + path)
		return {}
	var found: Array = []
	while not f.eof_reached() and found.size() < 2:
		var raw: PackedStringArray = f.get_csv_line()
		if raw.size() == 0:
			continue
		if raw.size() == 1 and raw[0].strip_edges() == "":
			continue
		if raw[0].begins_with("#"):
			continue
		found.append(raw)
	f.close()
	if found.size() < 2:
		push_error("codegen: %s missing header/types row" % path)
		return {}
	return { "headers": found[0], "types": found[1] }

static func _gd_type_for(ty: String) -> String:
	if ty.begins_with("Array["):
		return ty   # GDScript 接受 Array[StringName] 等
	match ty:
		"int", "float", "String", "StringName", "bool", "Vector2", "Vector3", "Color":
			return ty
		_:
			return "Variant"

static func _gd_default_for(ty: String) -> String:
	if ty.begins_with("Array["):
		var inner: String = ty.substr(6, ty.length() - 7)
		# 类型化空数组字面量
		return "([] as Array[%s])" % inner
	match ty:
		"int": return "0"
		"float": return "0.0"
		"String": return "\"\""
		"StringName": return "&\"\""
		"bool": return "false"
		"Vector2": return "Vector2.ZERO"
		"Vector3": return "Vector3.ZERO"
		"Color": return "Color.BLACK"
		_: return "null"

# 生成 from_dict 中的强转表达式。csv_parser 已经返回正确类型，这里再加一层 cast 防御。
static func _cast_expr(ty: String, expr: String) -> String:
	if ty.begins_with("Array["):
		return "(%s) as %s" % [expr, ty]
	match ty:
		"int": return "int(%s)" % expr
		"float": return "float(%s)" % expr
		"String": return "String(%s)" % expr
		"StringName": return "StringName(%s)" % expr
		"bool": return "bool(%s)" % expr
		"Vector2": return "(%s) as Vector2" % expr
		"Vector3": return "(%s) as Vector3" % expr
		"Color": return "(%s) as Color" % expr
		_: return expr

static func _array_has(arr: PackedStringArray, s: String) -> bool:
	for x in arr:
		if x.strip_edges() == s:
			return true
	return false
