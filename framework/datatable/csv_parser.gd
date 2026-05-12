# CSV 解析 + 类型转换。无状态静态工具脚本。
# 约定（详见 AGENTS.md datatable 段）：
#   - 第 1 行：列名
#   - 第 2 行：类型注解（int/float/String/StringName/bool/Vector2/Vector3/Color/Array[<T>]）
#   - 第 3 行起：数据；空值 → 类型默认值（0/""/false/Vector2.ZERO 等）
#   - `#` 起首的整行 = 注释，跳过
#   - Array / Vector / Color 的多分量值用 `|` 分隔（避免与 CSV `,` 冲突）
#   - 编码 UTF-8，FileAccess.get_csv_line 自动处理 BOM 和引号转义
extends RefCounted

const TAG := &"datatable"

# 解析 CSV 文件 → Array[Dictionary]。每个 dict 是 { 列名(StringName) -> 已转换值 }。
# 失败行用 push_error 报告 + 跳过；文件缺失返回空数组。
static func parse_file(path: String) -> Array:
	if not FileAccess.file_exists(path):
		push_error("csv_parser: file not found: " + path)
		return []
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("csv_parser: open failed: " + path + " err=" + str(FileAccess.get_open_error()))
		return []
	var rows: Array = []
	var lineno := 0
	while not f.eof_reached():
		var raw: PackedStringArray = f.get_csv_line()
		# get_csv_line 在 EOF 后会返回 [""], 跳过这种空尾行
		if raw.size() == 1 and raw[0] == "" and f.eof_reached():
			break
		rows.append(raw)
		lineno += 1
	f.close()
	return _process_rows(rows, path)

# 解析字符串内容 → Array[Dictionary]，便于测试不依赖文件。
static func parse_text(text: String, source: String = "<text>") -> Array:
	var rows: Array = []
	# Godot 没有 String.parse_csv_line()，写入临时文件再 get_csv_line 太重。
	# 简化版：自行按行 split，调用 _split_csv_line 处理引号转义。
	var lines: PackedStringArray = text.split("\n", false)
	for ln: String in lines:
		if ln.ends_with("\r"):
			ln = ln.substr(0, ln.length() - 1)
		rows.append(_split_csv_line(ln))
	return _process_rows(rows, source)

# --- 内部：按列名/类型注解头转换数据行 ---

static func _process_rows(rows: Array, source: String) -> Array:
	# 过滤空行 + 注释行
	var meaningful: Array = []
	for r: PackedStringArray in rows:
		if r.size() == 0:
			continue
		if r.size() == 1 and r[0].strip_edges() == "":
			continue
		# 注释：第 1 列以 # 起首
		if r[0].begins_with("#"):
			continue
		meaningful.append(r)
	if meaningful.size() < 2:
		push_error("csv_parser: %s: need at least header + type rows" % source)
		return []
	var header: PackedStringArray = meaningful[0]
	var types: PackedStringArray = meaningful[1]
	if header.size() != types.size():
		push_error("csv_parser: %s: header columns (%d) != type columns (%d)" % [
			source, header.size(), types.size()
		])
		return []
	var out: Array = []
	for i in range(2, meaningful.size()):
		var row: PackedStringArray = meaningful[i]
		if row.size() != header.size():
			push_error("csv_parser: %s row %d: column count %d != header %d" % [
				source, i + 1, row.size(), header.size()
			])
			continue
		var dict: Dictionary = {}
		for c in header.size():
			var col_name: StringName = StringName(header[c].strip_edges())
			var type_str: String = types[c].strip_edges()
			var raw_val: String = row[c]
			dict[col_name] = _convert(raw_val, type_str, source, i + 1, col_name)
		out.append(dict)
	return out

# 单元格 → 已转换 Variant。空字符串 → 类型默认值。
static func _convert(raw: String, type_str: String, source: String, lineno: int, col: StringName) -> Variant:
	var s: String = raw.strip_edges()
	# Array[<T>] 特例
	if type_str.begins_with("Array["):
		var inner: String = type_str.substr(6, type_str.length() - 7)  # 去掉 "Array[" 和 "]"
		return _convert_array(s, inner)
	match type_str:
		"int":
			return s.to_int() if not s.is_empty() else 0
		"float":
			return s.to_float() if not s.is_empty() else 0.0
		"String":
			return s
		"StringName":
			return StringName(s)
		"bool":
			return _to_bool(s)
		"Vector2":
			return _to_vec2(s)
		"Vector3":
			return _to_vec3(s)
		"Color":
			return _to_color(s)
		_:
			push_error("csv_parser: %s line %d col %s: unsupported type '%s'" % [
				source, lineno, col, type_str
			])
			return null

static func _convert_array(s: String, inner: String) -> Array:
	if s.is_empty():
		return _empty_typed_array(inner)
	var parts: PackedStringArray = s.split("|", false)
	var out: Array = _empty_typed_array(inner)
	for p: String in parts:
		var v: Variant = _convert(p, inner, "<array>", 0, &"<elem>")
		if v != null:
			out.append(v)
	return out

# 给定内层类型字符串，返回对应类型化空数组。Godot 4 typed arrays 强类型，必须显式构造。
static func _empty_typed_array(inner: String) -> Array:
	match inner:
		"int":
			return [] as Array[int]
		"float":
			return [] as Array[float]
		"String":
			return [] as Array[String]
		"StringName":
			return [] as Array[StringName]
		"bool":
			return [] as Array[bool]
		"Vector2":
			return [] as Array[Vector2]
		"Vector3":
			return [] as Array[Vector3]
		"Color":
			return [] as Array[Color]
		_:
			return []

static func _to_bool(s: String) -> bool:
	if s.is_empty():
		return false
	var low: String = s.to_lower()
	if low == "true" or low == "1" or low == "yes":
		return true
	if low == "false" or low == "0" or low == "no":
		return false
	push_warning("csv_parser: unrecognized bool '%s', treating as false" % s)
	return false

static func _to_vec2(s: String) -> Vector2:
	if s.is_empty():
		return Vector2.ZERO
	var parts: PackedStringArray = s.split("|", false)
	if parts.size() != 2:
		push_error("csv_parser: Vector2 expects 2 components separated by '|', got '%s'" % s)
		return Vector2.ZERO
	return Vector2(parts[0].to_float(), parts[1].to_float())

static func _to_vec3(s: String) -> Vector3:
	if s.is_empty():
		return Vector3.ZERO
	var parts: PackedStringArray = s.split("|", false)
	if parts.size() != 3:
		push_error("csv_parser: Vector3 expects 3 components separated by '|', got '%s'" % s)
		return Vector3.ZERO
	return Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())

static func _to_color(s: String) -> Color:
	if s.is_empty():
		return Color.BLACK
	if s.begins_with("#"):
		return Color.html(s)
	var parts: PackedStringArray = s.split("|", false)
	if parts.size() == 3:
		return Color(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())
	if parts.size() == 4:
		return Color(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
	push_error("csv_parser: Color expects '#RRGGBB' or 'r|g|b' or 'r|g|b|a', got '%s'" % s)
	return Color.BLACK

# 极简 CSV 行解析：处理双引号包裹 + `""` 转义。仅给 parse_text 用。
static func _split_csv_line(line: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var cur: String = ""
	var in_quote := false
	var i := 0
	while i < line.length():
		var ch: String = line[i]
		if in_quote:
			if ch == "\"":
				# 双引号转义 → 单个引号
				if i + 1 < line.length() and line[i + 1] == "\"":
					cur += "\""
					i += 2
					continue
				in_quote = false
				i += 1
				continue
			cur += ch
			i += 1
			continue
		if ch == "\"":
			in_quote = true
			i += 1
			continue
		if ch == ",":
			out.append(cur)
			cur = ""
			i += 1
			continue
		cur += ch
		i += 1
	out.append(cur)
	return out
