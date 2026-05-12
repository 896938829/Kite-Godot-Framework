# KiteDebug Console：指令解析 + EventBus 派发 + 运行时临时指令注册。
#
# 数据来源：
#   1. 静态 META（codegen 产物 DebugCmds.META）—— CSV 配置
#   2. _runtime 字典（register_runtime 注入）—— 仅 session 内有效
#
# 派发模型：
#   - 输入 `<id> [arg1] [arg2] ...`（空格分隔；带空格参数用 "..."）
#   - 解析 → 按 META 类型 cast → 校验必填 → EventBus.emit(event, [Dictionary{name:value}])
#   - 业务方 `EventBus.subscribe(DebugCmds.SPAWN, _on_spawn)`，回调收到一个 Dictionary 参数
#   - 未订阅指令：EventBus.emit 内部判定 _subs 不存在该 id，自动静默（符合计划“未订阅静默”）
#
# 公开 API 全是 static func：调用方无须实例化，直接 `DebugConsole.parse_and_dispatch(...)`。
class_name DebugConsole
extends RefCounted

const _Cmds := preload("res://generated/debug/debug_commands.gd")

# 运行时临时指令表：{ id(StringName) -> meta }
# meta 结构与 DebugCmds.META 项完全一致：{event, args: Array[Dictionary], help}
static var _runtime: Dictionary = {}

# --- 运行时注册 ---

# 注册临时指令。参数：
#   id          指令名（StringName）
#   event_name  EventBus 事件名
#   arg_schema  Array[Dictionary]，每项 {name: String, type: int(TYPE_*), required: bool}
#   help        帮助文本
# 与 CSV 同 id 冲突时覆盖（runtime 优先），让业务能临时改派发目标。
static func register_runtime(
	id: StringName,
	event_name: StringName,
	arg_schema: Array,
	help: String = ""
) -> void:
	_runtime[id] = {
		"event": event_name,
		"args": arg_schema,
		"help": help,
	}

static func unregister_runtime(id: StringName) -> void:
	_runtime.erase(id)

# 测试隔离用：清空 runtime 注册表
static func _clear_runtime_for_test() -> void:
	_runtime.clear()

# --- 查询 ---

# 查找 meta：runtime 优先（允许覆盖 CSV 默认值）
# 注意命名：不能叫 `get_meta` —— 与 Object.get_meta(StringName, Variant) 重名会被引擎警告/拦截。
static func lookup_meta(id: StringName) -> Dictionary:
	if _runtime.has(id):
		return _runtime[id]
	if _Cmds.META.has(id):
		return _Cmds.META[id]
	return {}

static func is_known(id: StringName) -> bool:
	return _runtime.has(id) or _Cmds.META.has(id)

# 全部已知 id（含 runtime + CSV），用于 Tab 补全
# 排序：StringName 默认 sort 按内部 hash 排序（不是字典序），所以转 String 比较。
static func known_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for k in _Cmds.META.keys():
		ids.append(k)
	for k in _runtime.keys():
		if not ids.has(k):
			ids.append(k)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	return ids

# --- 解析 ---

# 解析输入字符串，不派发。
# 返回 {ok, id?, event?, args?, error?}
#   ok=true   → id, event, args(Dictionary{name:value})
#   ok=false  → error 描述
static func parse(input: String) -> Dictionary:
	var trimmed: String = input.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "error": "empty input"}
	var tokens: Array = _tokenize(trimmed)
	if tokens.is_empty():
		return {"ok": false, "error": "empty input"}
	var id: StringName = StringName(tokens[0])
	if not is_known(id):
		return {"ok": false, "error": "unknown command: %s" % id}
	var meta: Dictionary = lookup_meta(id)
	var arg_schema: Array = meta.get("args", [])
	var raw_args: Array = tokens.slice(1)
	var args: Dictionary = {}
	for i in arg_schema.size():
		var spec: Dictionary = arg_schema[i]
		var name: String = spec["name"]
		var ty: int = spec["type"]
		var required: bool = spec["required"]
		if i >= raw_args.size():
			if required:
				return {"ok": false, "error": "missing required arg: %s" % name}
			continue  # 选填省略
		var coerced: Variant = _coerce(raw_args[i], ty)
		if coerced == null and ty != TYPE_NIL:
			return {"ok": false, "error": "arg '%s' cannot cast to type %d (raw=%s)" % [name, ty, raw_args[i]]}
		args[name] = coerced
	# 多余参数：警告但不阻断
	if raw_args.size() > arg_schema.size():
		push_warning("DebugConsole[%s]: %d extra args ignored" % [id, raw_args.size() - arg_schema.size()])
	return {
		"ok": true,
		"id": id,
		"event": meta["event"],
		"args": args,
	}

# 解析 + 派发。返回与 parse 同结构（可加 dispatched 字段）。
# 派发载荷固定为单个 Dictionary（args 表）。
static func parse_and_dispatch(input: String) -> Dictionary:
	var result: Dictionary = parse(input)
	if not result.get("ok", false):
		return result
	EventBus.emit(result["event"], [result["args"]])
	result["dispatched"] = true
	return result

# --- 内部：tokenize + cast ---

# 简易 tokenizer：按空格切，支持双引号包裹保留空格。
static func _tokenize(s: String) -> Array:
	var out: Array = []
	var cur: String = ""
	var in_quote := false
	var i := 0
	while i < s.length():
		var ch: String = s[i]
		if in_quote:
			if ch == "\"":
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
		if ch == " " or ch == "\t":
			if not cur.is_empty():
				out.append(cur)
				cur = ""
			i += 1
			continue
		cur += ch
		i += 1
	if not cur.is_empty():
		out.append(cur)
	return out

# 把字符串按目标类型转为 Variant。失败返回 null（除 TYPE_STRING 永不失败）。
static func _coerce(s: String, ty: int) -> Variant:
	match ty:
		TYPE_STRING:
			return s
		TYPE_STRING_NAME:
			return StringName(s)
		TYPE_INT:
			# is_valid_int 拦掉 "abc" 之类
			if s.is_valid_int():
				return s.to_int()
			return null
		TYPE_FLOAT:
			if s.is_valid_float():
				return s.to_float()
			return null
		TYPE_BOOL:
			var low: String = s.to_lower()
			if low == "true" or low == "1" or low == "yes" or low == "on":
				return true
			if low == "false" or low == "0" or low == "no" or low == "off":
				return false
			return null
		_:
			return s
