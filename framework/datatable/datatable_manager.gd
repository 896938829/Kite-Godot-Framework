# 全局策划数据表管理器。注册为 autoload `DataTableManager`。
# 启动期：读 manifest，按需懒加载；codegen 生成的 _bootstrap autoload 注入 row_factory。
# 业务侧：DataTableManager.get_table(&"equipment").row(1) → 强类型 Row 实例。
#
# 重要：autoload 顺序必须 DataTableManager 在 DataTableBootstrap 前。
extends Node

const _DataTable := preload("res://framework/datatable/datatable.gd")
const TAG := &"datatable"
const _MANIFEST_PATH := "res://data/datatables.json"
const _RELOAD_EVENT := &"datatable.reloaded"

# 表加载完毕（首次或 reload）。业务方持有的 row 引用过期，需要重新 row(id) 取。
signal table_reloaded(id: StringName)

var _manifest: Dictionary = {}              # 全部 manifest 内容（含 tables/gen_dir）
var _table_specs: Dictionary = {}           # { id -> spec dict (csv/key/row_class) }
var _tables: Dictionary = {}                # { id -> DataTable }
var _row_factories: Dictionary = {}         # { id -> Callable }

func _ready() -> void:
	_load_manifest(_MANIFEST_PATH)

# 由 generated/_bootstrap.gd 调用：注入某表的 RowClass.from_dict 工厂。
# 已加载过的表会立刻补一次 row 解析（先到的工厂等不到表）。
func register_row_factory(id: StringName, factory: Callable) -> void:
	if _row_factories.has(id):
		push_warning("DataTableManager: row_factory for '%s' already registered, overwriting" % id)
	_row_factories[id] = factory
	# 已经被请求加载过 → 重做 _load 让 row_class 生效
	if _tables.has(id) and _table_specs.has(id):
		var spec: Dictionary = _table_specs[id]
		(_tables[id] as RefCounted)._load_from_csv(spec.get("csv", ""), factory)

# 一次性加载所有 manifest 中的表
func load_all() -> void:
	for id in _table_specs.keys():
		load_table(id)

# 加载或返回指定表。按需懒加载。
func load_table(id: StringName) -> RefCounted:
	if _tables.has(id):
		return _tables[id]
	if not _table_specs.has(id):
		push_error("DataTableManager: unknown table id '%s'" % id)
		return null
	var spec: Dictionary = _table_specs[id]
	var key_col: StringName = StringName(spec.get("key", "id"))
	var t: RefCounted = _DataTable.new(id, key_col)
	_tables[id] = t
	var fac: Callable = _row_factories.get(id, Callable())
	if not fac.is_valid():
		# factory 还没注入：表实例就绪但内容为空，等 register_row_factory 触发实际加载
		push_warning("DataTableManager: table '%s' loaded before factory registered; rows will populate on factory registration" % id)
		return t
	t._load_from_csv(spec.get("csv", ""), fac)
	emit_signal("table_reloaded", id)
	_emit_event_bus(id)
	return t

# 取已加载的表；未加载则触发 load_table。
func get_table(id: StringName) -> RefCounted:
	if _tables.has(id):
		return _tables[id]
	return load_table(id)

# 重读 CSV 替换内容；保持 DataTable 实例同一引用（业务订阅 table_reloaded 后重取 row）。
func reload(id: StringName) -> void:
	if not _tables.has(id):
		push_error("DataTableManager: cannot reload unloaded table '%s'" % id)
		return
	var spec: Dictionary = _table_specs.get(id, {})
	var fac: Callable = _row_factories.get(id, Callable())
	if not fac.is_valid():
		push_error("DataTableManager: cannot reload '%s', factory missing" % id)
		return
	(_tables[id] as RefCounted)._load_from_csv(spec.get("csv", ""), fac)
	emit_signal("table_reloaded", id)
	_emit_event_bus(id)
	KiteLog.info(TAG, "reloaded '%s'" % id)

func reload_all() -> void:
	for id in _tables.keys():
		reload(id)

# 测试用：清空一切，便于隔离
func clear() -> void:
	_tables.clear()
	_row_factories.clear()
	_manifest.clear()
	_table_specs.clear()

# 测试用：换一份 manifest（绝对/res 路径均可）
func _reload_manifest_for_test(path: String) -> void:
	clear()
	_load_manifest(path)

# --- 内部 ---

func _load_manifest(path: String) -> void:
	if not FileAccess.file_exists(path):
		# manifest 缺失不致命：策划尚未配置；保持空字典即可
		KiteLog.warn(TAG, "manifest not found: " + path)
		return
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("DataTableManager: open manifest failed: " + path)
		return
	var text: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DataTableManager: manifest is not a JSON object: " + path)
		return
	_manifest = parsed
	var tables: Variant = parsed.get("tables", [])
	if typeof(tables) != TYPE_ARRAY:
		push_error("DataTableManager: manifest.tables must be an array")
		return
	for entry: Variant in tables:
		if typeof(entry) != TYPE_DICTIONARY:
			push_error("DataTableManager: table entry not a dict, skipping")
			continue
		var id_raw: String = String(entry.get("id", ""))
		if id_raw.is_empty():
			push_error("DataTableManager: table entry missing id")
			continue
		_table_specs[StringName(id_raw)] = entry
	KiteLog.info(TAG, "manifest loaded: %d tables" % _table_specs.size())

func _emit_event_bus(id: StringName) -> void:
	# 转发到全局 EventBus（订阅方不需要直接依赖 DataTableManager）
	if EventBus != null:
		EventBus.emit(_RELOAD_EVENT, [id])
