# 极简测试断言库。每个 test_* 函数从 runner 接收一个 TestHelpers 实例，
# 调 assert_* 累计 pass/fail。runner 读 passes/failures/messages 汇总。
class_name TestHelpers
extends RefCounted

var passes: int = 0
var failures: int = 0
var messages: Array = []     # 失败明细，runner 汇总输出
var current_test: String = ""

func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	if _deep_eq(actual, expected):
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s, got %s%s" % [
			current_test, _repr(expected), _repr(actual),
			"" if msg.is_empty() else " — " + msg
		])

func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected true%s" % [
			current_test, "" if msg.is_empty() else " — " + msg
		])

func assert_false(cond: bool, msg: String = "") -> void:
	assert_true(not cond, msg)

func assert_null(v: Variant, msg: String = "") -> void:
	assert_true(v == null, msg)

func assert_not_null(v: Variant, msg: String = "") -> void:
	assert_true(v != null, msg)

# 数组深比较：避免 Godot 默认引用相等导致误判
func _deep_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _deep_eq(a[i], b[i]):
				return false
		return true
	if a is Dictionary:
		if a.size() != b.size():
			return false
		for k in a.keys():
			if not b.has(k):
				return false
			if not _deep_eq(a[k], b[k]):
				return false
		return true
	return a == b

func _repr(v: Variant) -> String:
	return str(v)

# --- 新增基础断言（B-tier formalization） ---

func fail(msg: String = "") -> void:
	failures += 1
	messages.append("[%s] explicit fail%s" % [
		current_test, "" if msg.is_empty() else " — " + msg
	])

func pass_(_msg: String = "") -> void:
	passes += 1

func assert_ne(actual: Variant, expected: Variant, msg: String = "") -> void:
	if not _deep_eq(actual, expected):
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected != %s, got equal%s" % [
			current_test, _repr(expected),
			"" if msg.is_empty() else " — " + msg
		])

func assert_gt(a: Variant, b: Variant, msg: String = "") -> void:
	if a > b:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s > %s%s" % [
			current_test, _repr(a), _repr(b),
			"" if msg.is_empty() else " — " + msg
		])

func assert_lt(a: Variant, b: Variant, msg: String = "") -> void:
	if a < b:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s < %s%s" % [
			current_test, _repr(a), _repr(b),
			"" if msg.is_empty() else " — " + msg
		])

func assert_ge(a: Variant, b: Variant, msg: String = "") -> void:
	if a >= b:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s >= %s%s" % [
			current_test, _repr(a), _repr(b),
			"" if msg.is_empty() else " — " + msg
		])

func assert_le(a: Variant, b: Variant, msg: String = "") -> void:
	if a <= b:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s <= %s%s" % [
			current_test, _repr(a), _repr(b),
			"" if msg.is_empty() else " — " + msg
		])

func assert_almost_eq(a: float, b: float, eps: float = 1e-6, msg: String = "") -> void:
	if absf(a - b) <= eps:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %f ≈ %f (eps=%f), diff=%f%s" % [
			current_test, a, b, eps, absf(a - b),
			"" if msg.is_empty() else " — " + msg
		])

# container: Array / Dictionary / String / PackedXxxArray — 全用 .has() 接口
func assert_in(item: Variant, container: Variant, msg: String = "") -> void:
	if _container_has(container, item):
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s in %s%s" % [
			current_test, _repr(item), _repr(container),
			"" if msg.is_empty() else " — " + msg
		])

func assert_not_in(item: Variant, container: Variant, msg: String = "") -> void:
	if not _container_has(container, item):
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s NOT in %s%s" % [
			current_test, _repr(item), _repr(container),
			"" if msg.is_empty() else " — " + msg
		])

func assert_size(c: Variant, n: int, msg: String = "") -> void:
	var s: int = c.size()
	if s == n:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected size %d, got %d%s" % [
			current_test, n, s,
			"" if msg.is_empty() else " — " + msg
		])

func assert_empty(c: Variant, msg: String = "") -> void:
	if c.is_empty():
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected empty, got size %d%s" % [
			current_test, int(c.size()),
			"" if msg.is_empty() else " — " + msg
		])

func assert_not_empty(c: Variant, msg: String = "") -> void:
	if not c.is_empty():
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected non-empty%s" % [
			current_test,
			"" if msg.is_empty() else " — " + msg
		])

# obj `is` script_or_class。优先 `is` 操作符；fallback get_script() 比较。
func assert_is(obj: Variant, script_or_class: Variant, msg: String = "") -> void:
	var ok: bool = false
	if obj is Object:
		if script_or_class is GDScript:
			ok = obj.get_script() == script_or_class or _is_script_chain(obj.get_script(), script_or_class)
		else:
			ok = is_instance_of(obj, script_or_class)
	if ok:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected is %s%s" % [
			current_test, _repr(script_or_class),
			"" if msg.is_empty() else " — " + msg
		])

func assert_contains(s: String, sub: String, msg: String = "") -> void:
	if s.find(sub) >= 0:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s contains %s%s" % [
			current_test, _repr(s), _repr(sub),
			"" if msg.is_empty() else " — " + msg
		])

func assert_match(s: String, regex: String, msg: String = "") -> void:
	var re := RegEx.new()
	var err := re.compile(regex)
	if err != OK:
		failures += 1
		messages.append("[%s] invalid regex: %s" % [current_test, regex])
		return
	if re.search(s) != null:
		passes += 1
	else:
		failures += 1
		messages.append("[%s] expected %s matches /%s/%s" % [
			current_test, _repr(s), regex,
			"" if msg.is_empty() else " — " + msg
		])

# --- 私有 helpers ---

func _container_has(c: Variant, item: Variant) -> bool:
	if c is Dictionary:
		return c.has(item)
	if c is String:
		return String(c).find(String(item)) >= 0
	return c.has(item)

# 沿 base script 链向上找
func _is_script_chain(script: Variant, target: Variant) -> bool:
	var s = script
	while s is GDScript:
		if s == target:
			return true
		s = s.get_base_script()
	return false

# 推广版：按 level + tag + substr 校验 KiteLog 最近一条匹配项。
func assert_log(level: int, tag: StringName, substr: String, msg: String = "") -> void:
	var entries: Array = KiteLog.get_recent()
	for e in entries:
		if int(e["level"]) == level and StringName(e["tag"]) == tag and String(e["msg"]).contains(substr):
			passes += 1
			return
	failures += 1
	messages.append("[%s] no log level=%d tag=%s substr=%s%s" % [
		current_test, level, tag, substr,
		"" if msg.is_empty() else " — " + msg
	])

# 向后兼容 alias
func assert_log_warn(tag: StringName, substr: String, msg: String = "") -> void:
	assert_log(KiteLog.Level.WARN, tag, substr, msg)

# 调 c 后扫 KiteLog 寻 ERROR 项。clear_recent 前置。
func assert_logged_error(c: Callable, tag: StringName, substr: String = "", msg: String = "") -> void:
	KiteLog.clear_recent()
	c.call()
	assert_log(KiteLog.Level.ERROR, tag, substr, msg)
