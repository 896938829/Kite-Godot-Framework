# 测试 _runner_util.gd 的纯函数。用旧 runner 跑。
extends RefCounted

const TestHelpers := preload("res://tests/test_helpers.gd")
const RunnerUtil := preload("res://tests/_runner_util.gd")

func test_parse_args_empty_returns_defaults(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray())
	t.assert_eq(r["filters"], [])
	t.assert_eq(r["files"], [])
	t.assert_eq(r["out"], "user://test_results/")
	t.assert_eq(r["no_write"], false)
	t.assert_eq(r["errors"], [])

func test_parse_args_filter_single(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray(["--filter=acquire"]))
	t.assert_eq(r["filters"], ["acquire"])

func test_parse_args_filter_multiple(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray(["--filter=a", "--filter=b"]))
	t.assert_eq(r["filters"], ["a", "b"])

func test_parse_args_file_prefix(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray(["--file=pool/", "--file=timer/x"]))
	t.assert_eq(r["files"], ["pool/", "timer/x"])

func test_parse_args_suite_expands_to_file(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray(["--suite=pool"]))
	t.assert_eq(r["files"], ["pool/"])

func test_parse_args_out_override(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray(["--out=res://out/"]))
	t.assert_eq(r["out"], "res://out/")

func test_parse_args_no_write(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray(["--no-write"]))
	t.assert_eq(r["no_write"], true)

func test_parse_args_unknown_flag_collects_error(t: TestHelpers) -> void:
	var r: Dictionary = RunnerUtil.parse_args(PackedStringArray(["--bogus"]))
	t.assert_eq(r["errors"], ["--bogus"])

# --- match_file ---

func test_match_file_empty_patterns_accepts_all(t: TestHelpers) -> void:
	t.assert_true(RunnerUtil.match_file("pool/test_pool.gd", []))

func test_match_file_prefix_match(t: TestHelpers) -> void:
	t.assert_true(RunnerUtil.match_file("pool/test_pool.gd", ["pool/"]))

func test_match_file_no_match(t: TestHelpers) -> void:
	t.assert_false(RunnerUtil.match_file("pool/test_pool.gd", ["timer/"]))

func test_match_file_or_logic(t: TestHelpers) -> void:
	t.assert_true(RunnerUtil.match_file("pool/test_pool.gd", ["timer/", "pool/"]))

# --- match_method ---

func test_match_method_empty_filters_accepts_all(t: TestHelpers) -> void:
	t.assert_true(RunnerUtil.match_method("test_foo_bar", []))

func test_match_method_substring(t: TestHelpers) -> void:
	t.assert_true(RunnerUtil.match_method("test_acquire_release", ["acquire"]))

func test_match_method_no_match(t: TestHelpers) -> void:
	t.assert_false(RunnerUtil.match_method("test_foo", ["bar"]))

func test_match_method_or_logic(t: TestHelpers) -> void:
	t.assert_true(RunnerUtil.match_method("test_foo", ["xyz", "foo"]))

# --- classify_method ---

func test_classify_method_normal(t: TestHelpers) -> void:
	t.assert_eq(RunnerUtil.classify_method("test_foo"), RunnerUtil.METHOD_NORMAL)

func test_classify_method_focus(t: TestHelpers) -> void:
	t.assert_eq(RunnerUtil.classify_method("ftest_foo"), RunnerUtil.METHOD_FOCUS)

func test_classify_method_skip(t: TestHelpers) -> void:
	t.assert_eq(RunnerUtil.classify_method("xtest_foo"), RunnerUtil.METHOD_SKIP)

func test_classify_method_non_test_is_none(t: TestHelpers) -> void:
	t.assert_eq(RunnerUtil.classify_method("before_each"), RunnerUtil.METHOD_NONE)

# --- format_timestamp_filename ---

func test_format_timestamp_filename_pads_zeros(t: TestHelpers) -> void:
	var dt := {"year": 2026, "month": 1, "day": 2, "hour": 3, "minute": 4, "second": 5}
	t.assert_eq(RunnerUtil.format_timestamp_filename(dt), "2026-01-02_030405")

func test_format_timestamp_filename_full(t: TestHelpers) -> void:
	var dt := {"year": 2026, "month": 12, "day": 31, "hour": 23, "minute": 59, "second": 59}
	t.assert_eq(RunnerUtil.format_timestamp_filename(dt), "2026-12-31_235959")

# --- format_timestamp_iso ---

func test_format_timestamp_iso(t: TestHelpers) -> void:
	var dt := {"year": 2026, "month": 5, "day": 11, "hour": 14, "minute": 32, "second": 1}
	t.assert_eq(RunnerUtil.format_timestamp_iso(dt), "2026-05-11T14:32:01")

# --- format_test_line ---

func test_format_test_line_pass(t: TestHelpers) -> void:
	var line := RunnerUtil.format_test_line(
		RunnerUtil.METHOD_NORMAL, "test_foo", 2, 2, 1.234, false
	)
	t.assert_contains(line, "OK")
	t.assert_contains(line, "test_foo")
	t.assert_contains(line, "1.23ms")
	t.assert_contains(line, "(2/2)")

func test_format_test_line_fail(t: TestHelpers) -> void:
	var line := RunnerUtil.format_test_line(
		RunnerUtil.METHOD_NORMAL, "test_foo", 1, 2, 4.0, true
	)
	t.assert_contains(line, "FAIL")

func test_format_test_line_focus(t: TestHelpers) -> void:
	var line := RunnerUtil.format_test_line(
		RunnerUtil.METHOD_FOCUS, "ftest_foo", 1, 1, 0.5, false
	)
	t.assert_contains(line, "fOK")

func test_format_test_line_skip(t: TestHelpers) -> void:
	var line := RunnerUtil.format_test_line(
		RunnerUtil.METHOD_SKIP, "xtest_foo", 0, 0, 0.0, false
	)
	t.assert_contains(line, "xSKIP")
