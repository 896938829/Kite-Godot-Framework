# 测试运行器：扫描 res://tests/ 下所有 test_*.gd（排除 helpers/runner/util/self-tests），
# 实例化为 RefCounted，反射出 ftest_*/test_*/xtest_* 方法，逐个执行。
# 支持 CLI: --filter=<sub> --file=<prefix> --suite=<name> --out=<dir> --no-write
# 生命周期钩子（可选 per file）: before_all/after_all/before_each(t)/after_each(t)
# 退出码 = 失败数（含 file 加载失败 + before_all 错）
extends Node

const HELPERS := preload("res://tests/test_helpers.gd")
const RunnerUtil := preload("res://tests/_runner_util.gd")

const TESTS_DIR := "res://tests/"
const SKIP_FILES := ["test_helpers.gd", "test_runner.gd", "_runner_util.gd"]
const TAG := &"test"

func _ready() -> void:
	var args: Dictionary = RunnerUtil.parse_args(OS.get_cmdline_user_args())
	for err in args["errors"]:
		KiteLog.warn(TAG, "unknown CLI flag: " + String(err))

	var start_usec := Time.get_ticks_usec()
	var lines: Array[String] = []
	var failures_msgs: Array[String] = []
	var summary := {
		"files": 0, "cases": 0,
		"passed": 0, "failed": 0, "skipped": 0,
	}

	_log_and_buffer(TAG, "=== test runner start ===", lines)
	var filter_str := _describe_filter(args)
	if not filter_str.is_empty():
		_log_and_buffer(TAG, "filter: " + filter_str, lines)

	var all_files := _list_test_files()

	# Two-pass: detect any ftest_* across selected files
	var focused := false
	var per_file_methods: Dictionary = {}
	for file_name in all_files:
		if not RunnerUtil.match_file(file_name, args["files"]):
			continue
		var script_scan: GDScript = load(TESTS_DIR + file_name)
		if script_scan == null:
			continue
		var inst: Object = script_scan.new()
		var methods: Array = []
		for m in inst.get_method_list():
			var n: String = m.name
			var cls: int = RunnerUtil.classify_method(n)
			if cls == RunnerUtil.METHOD_NONE:
				continue
			if not RunnerUtil.match_method(n, args["filters"]):
				continue
			if cls == RunnerUtil.METHOD_FOCUS:
				focused = true
			methods.append({"name": n, "cls": cls})
		methods.sort_custom(func(a, b): return String(a["name"]) < String(b["name"]))
		per_file_methods[file_name] = methods

	# Execute
	for file_name in all_files:
		if not per_file_methods.has(file_name):
			continue
		var methods: Array = per_file_methods[file_name]
		if methods.is_empty():
			continue
		var script_exec: GDScript = load(TESTS_DIR + file_name)
		if script_exec == null:
			failures_msgs.append("[%s] load failed" % file_name)
			summary["failed"] += 1
			continue
		var instance: Object = script_exec.new()
		summary["files"] += 1
		_log_and_buffer(TAG, "-- %s (%d cases) --" % [file_name, methods.size()], lines)

		if instance.has_method("before_all"):
			instance.call("before_all")

		for m in methods:
			var method_name: String = m["name"]
			var method_class: int = m["cls"]
			summary["cases"] += 1

			var should_skip := method_class == RunnerUtil.METHOD_SKIP
			if focused and method_class != RunnerUtil.METHOD_FOCUS:
				should_skip = true

			if should_skip:
				summary["skipped"] += 1
				_log_and_buffer(TAG, RunnerUtil.format_test_line(
					RunnerUtil.METHOD_SKIP, method_name, 0, 0, 0.0, false
				), lines)
				continue

			if instance.has_method("before_each"):
				instance.call("before_each", HELPERS.new())
			var t: TestHelpers = HELPERS.new()
			t.current_test = "%s::%s" % [file_name, method_name]
			var t0 := Time.get_ticks_usec()
			instance.call(method_name, t)
			var elapsed_ms := (Time.get_ticks_usec() - t0) / 1000.0

			summary["passed"] += t.passes
			summary["failed"] += t.failures
			for fm in t.messages:
				failures_msgs.append(fm)

			var has_fail := t.failures > 0
			_log_and_buffer(TAG, RunnerUtil.format_test_line(
				method_class, method_name, t.passes, t.passes + t.failures, elapsed_ms, has_fail
			), lines)

			if instance.has_method("after_each"):
				instance.call("after_each", HELPERS.new())

		if instance.has_method("after_all"):
			instance.call("after_all")

	if not failures_msgs.is_empty():
		_log_and_buffer(TAG, "--- failures ---", lines)
		for fm in failures_msgs:
			_log_and_buffer(TAG, fm, lines, true)

	if focused:
		_log_and_buffer(TAG, "WARN: focused tests detected (ftest_*). Did you mean to commit this?", lines, true)

	var total_ms := (Time.get_ticks_usec() - start_usec) / 1000.0
	var summary_line := "=== %d passed, %d failed, %d skipped in %.1fms (%d files, %d cases) ===" % [
		summary["passed"], summary["failed"], summary["skipped"], total_ms,
		summary["files"], summary["cases"]
	]
	_log_and_buffer(TAG, summary_line, lines)

	if not args["no_write"]:
		_write_result_file(args["out"], lines, args, total_ms)

	get_tree().quit(summary["failed"])

# --- helpers ---

func _log_and_buffer(tag: StringName, line: String, lines: Array[String], as_warn: bool = false) -> void:
	if as_warn:
		KiteLog.warn(tag, line)
	else:
		KiteLog.info(tag, line)
	lines.append(line)

func _describe_filter(args: Dictionary) -> String:
	var parts: Array[String] = []
	for f in args["filters"]:
		parts.append("--filter=" + String(f))
	for f in args["files"]:
		parts.append("--file=" + String(f))
	return " ".join(parts)

func _write_result_file(out_dir: String, lines: Array[String], args: Dictionary, total_ms: float) -> void:
	# 确保目录存在
	var dir_check := DirAccess.open(out_dir)
	if dir_check == null:
		var make_err: int
		if out_dir.begins_with("user://") or out_dir.begins_with("res://"):
			make_err = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
		else:
			make_err = DirAccess.make_dir_recursive_absolute(out_dir)
		if make_err != OK:
			KiteLog.warn(TAG, "cannot create out dir: %s (err %d)" % [out_dir, make_err])
			return
	var dt := Time.get_datetime_dict_from_system()
	var fname := RunnerUtil.format_timestamp_filename(dt) + ".txt"
	var path := out_dir.path_join(fname)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		KiteLog.warn(TAG, "cannot open result file: " + path)
		return
	f.store_line("# kite test results")
	f.store_line("# generated: " + RunnerUtil.format_timestamp_iso(dt))
	f.store_line("# godot: " + Engine.get_version_info().get("string", "?"))
	f.store_line("# args: " + _describe_filter(args))
	f.store_line("# duration: %.1fms" % total_ms)
	f.store_line("---")
	for line in lines:
		f.store_line(line)
	f.close()
	KiteLog.info(TAG, "result written: " + path)

func _list_test_files() -> Array:
	var out: Array = []
	_scan_dir(TESTS_DIR, "", out)
	out.sort()
	return out

func _scan_dir(base: String, rel: String, out: Array) -> void:
	var path: String = base + rel
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var f: String = dir.get_next()
	while f != "":
		if dir.current_is_dir():
			if not f.begins_with(".") and not f.begins_with("_"):
				_scan_dir(base, rel + f + "/", out)
		else:
			if f.begins_with("test_") and f.ends_with(".gd") and not SKIP_FILES.has(f):
				out.append(rel + f)
		f = dir.get_next()
	dir.list_dir_end()
