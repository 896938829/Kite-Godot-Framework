# 测试 runner 的纯函数 helper 集合。提取出来便于用 test_runner_util.gd 自测，
# 不依赖 SceneTree / Node。
extends RefCounted

# CLI 解析结果结构（Dictionary）：
# {
#   "filters": Array[String],     # --filter=<sub> 多次叠加
#   "files":   Array[String],     # --file=<prefix> + --suite=<name> 展开
#   "out":     String,            # --out=<dir>，默认 "user://test_results/"
#   "no_write": bool,             # --no-write
#   "errors":  Array[String],     # 未识别 flag
# }
static func parse_args(args: PackedStringArray) -> Dictionary:
	var result := {
		"filters": [],
		"files": [],
		"out": "user://test_results/",
		"no_write": false,
		"errors": [],
	}
	for raw in args:
		var arg := String(raw)
		if arg == "--no-write":
			result["no_write"] = true
		elif arg.begins_with("--filter="):
			result["filters"].append(arg.substr(len("--filter=")))
		elif arg.begins_with("--file="):
			result["files"].append(arg.substr(len("--file=")))
		elif arg.begins_with("--suite="):
			var suite := arg.substr(len("--suite="))
			result["files"].append(suite + "/")
		elif arg.begins_with("--out="):
			result["out"] = arg.substr(len("--out="))
		else:
			result["errors"].append(arg)
	return result

# method 分类常量
const METHOD_NONE := 0
const METHOD_NORMAL := 1
const METHOD_FOCUS := 2
const METHOD_SKIP := 3

# 路径前缀匹配。patterns 空 = 接受所有。OR 逻辑。
static func match_file(rel_path: String, patterns: Array) -> bool:
	if patterns.is_empty():
		return true
	for p in patterns:
		if rel_path.begins_with(String(p)):
			return true
	return false

# method 名子串匹配。filters 空 = 接受所有。OR 逻辑。
static func match_method(method_name: String, filters: Array) -> bool:
	if filters.is_empty():
		return true
	for f in filters:
		if method_name.find(String(f)) >= 0:
			return true
	return false

# 按方法名前缀分类。
static func classify_method(name: String) -> int:
	if name.begins_with("ftest_"):
		return METHOD_FOCUS
	if name.begins_with("xtest_"):
		return METHOD_SKIP
	if name.begins_with("test_"):
		return METHOD_NORMAL
	return METHOD_NONE

# 文件名安全格式：YYYY-MM-DD_HHMMSS。避 ":" 跨平台问题。
# dt 形如 Time.get_datetime_dict_from_system() 返回。
static func format_timestamp_filename(dt: Dictionary) -> String:
	return "%04d-%02d-%02d_%02d%02d%02d" % [
		dt["year"], dt["month"], dt["day"],
		dt["hour"], dt["minute"], dt["second"],
	]

# ISO 8601 风格（含 ":"），用于文件 header 可读。
static func format_timestamp_iso(dt: Dictionary) -> String:
	return "%04d-%02d-%02dT%02d:%02d:%02d" % [
		dt["year"], dt["month"], dt["day"],
		dt["hour"], dt["minute"], dt["second"],
	]

# 行内 verdict 标签
const _VERDICT_OK := "OK"
const _VERDICT_FAIL := "FAIL"
const _VERDICT_SKIP := "xSKIP"

# 一行 per-test 输出。method_class ∈ METHOD_NORMAL/FOCUS/SKIP；
# focused 时加 'f' 前缀；failed 标 FAIL。
static func format_test_line(method_class: int, method_name: String, pass_count: int, total: int, elapsed_ms: float, has_fail: bool) -> String:
	var verdict: String
	if method_class == METHOD_SKIP:
		return "  %-5s %-40s -" % [_VERDICT_SKIP, method_name]
	verdict = _VERDICT_FAIL if has_fail else _VERDICT_OK
	if method_class == METHOD_FOCUS:
		verdict = "f" + verdict
	return "  %-5s %-40s %6.2fms (%d/%d)" % [
		verdict, method_name, elapsed_ms, pass_count, total
	]
