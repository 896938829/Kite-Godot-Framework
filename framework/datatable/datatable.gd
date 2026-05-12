# 单表内存视图：一份 CSV 解析后的 Row 集合 + 主键索引 + 顺序保持。
# 由 DataTableManager 拥有；业务侧只通过 manager 拿到 DataTable 实例。
extends RefCounted

const _CsvParser := preload("res://framework/datatable/csv_parser.gd")
const TAG := &"datatable"

var id: StringName
var key_column: StringName

# 主键索引：{ key_value -> RowInstance }。RowInstance 由 row_factory 生成（强类型 RefCounted）。
var _rows: Dictionary = {}
# CSV 顺序保持：RowInstance 数组
var _all: Array = []

func _init(p_id: StringName, p_key: StringName) -> void:
	id = p_id
	key_column = p_key

# 取单行。不存在 → push_error + null。业务侧需自己判 null 或先 has()。
func row(key: Variant) -> RefCounted:
	var v: Variant = _rows.get(key)
	if v == null:
		push_error("DataTable[%s]: row not found for key '%s'" % [id, key])
		return null
	return v

func has(key: Variant) -> bool:
	return _rows.has(key)

func all() -> Array:
	return _all.duplicate()

func size() -> int:
	return _all.size()

# 弱类型过滤。predicate(row) -> bool。返回新数组（不变更内部）。
func filter(predicate: Callable) -> Array:
	var out: Array = []
	for r in _all:
		if predicate.call(r):
			out.append(r)
	return out

# 由 manager 调用：清空 + 重新解析 CSV + 用 factory 转 RowInstance + 重建索引。
# row_factory: Callable(Dictionary) -> RowInstance。来自 generated/<id>_row.gd 注入。
func _load_from_csv(csv_path: String, row_factory: Callable) -> void:
	_rows.clear()
	_all.clear()
	if not row_factory.is_valid():
		push_error("DataTable[%s]: row_factory not registered" % id)
		return
	var dicts: Array = _CsvParser.parse_file(csv_path)
	for d: Dictionary in dicts:
		if not d.has(key_column):
			push_error("DataTable[%s]: row missing key column '%s'" % [id, key_column])
			continue
		var key_val: Variant = d[key_column]
		var inst: RefCounted = row_factory.call(d)
		if inst == null:
			push_error("DataTable[%s]: row_factory returned null for key '%s'" % [id, key_val])
			continue
		if _rows.has(key_val):
			push_warning("DataTable[%s]: duplicate key '%s', overwriting" % [id, key_val])
		_rows[key_val] = inst
		_all.append(inst)
	KiteLog.info(TAG, "%s: loaded %d rows from %s" % [id, _all.size(), csv_path])
