# 测试 test_helpers.gd 自身（新增断言）。用一个 helpers 实例当 SUT，另一个当 reporter。
extends RefCounted

const TestHelpers := preload("res://tests/test_helpers.gd")

func _sut() -> TestHelpers:
	return TestHelpers.new()

# --- assert_ne ---

func test_assert_ne_passes_when_different(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_ne(1, 2)
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 0)

func test_assert_ne_fails_when_equal(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_ne(1, 1)
	t.assert_eq(h.failures, 1)

# --- fail / pass_ ---

func test_fail_increments_failures(t: TestHelpers) -> void:
	var h := _sut()
	h.fail("nope")
	t.assert_eq(h.failures, 1)

func test_pass_increments_passes(t: TestHelpers) -> void:
	var h := _sut()
	h.pass_("yep")
	t.assert_eq(h.passes, 1)

# --- gt / lt / ge / le ---

func test_assert_gt(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_gt(2, 1)
	h.assert_gt(1, 1)  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

func test_assert_lt(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_lt(1, 2)
	h.assert_lt(2, 1)  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

func test_assert_ge(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_ge(2, 1)
	h.assert_ge(1, 1)
	h.assert_ge(0, 1)  # fail
	t.assert_eq(h.passes, 2)
	t.assert_eq(h.failures, 1)

func test_assert_le(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_le(1, 2)
	h.assert_le(1, 1)
	h.assert_le(2, 1)  # fail
	t.assert_eq(h.passes, 2)
	t.assert_eq(h.failures, 1)

# --- assert_almost_eq ---

func test_assert_almost_eq_default_eps(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_almost_eq(1.0, 1.0 + 1e-7)
	h.assert_almost_eq(1.0, 1.001)  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

func test_assert_almost_eq_custom_eps(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_almost_eq(1.0, 1.05, 0.1)
	t.assert_eq(h.passes, 1)

# --- assert_in / not_in ---

func test_assert_in_array(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_in(2, [1, 2, 3])
	h.assert_in(9, [1, 2, 3])  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

func test_assert_in_dict_key(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_in("k", {"k": 1, "j": 2})
	t.assert_eq(h.passes, 1)

func test_assert_in_string(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_in("ll", "hello")
	t.assert_eq(h.passes, 1)

func test_assert_not_in(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_not_in(9, [1, 2, 3])
	h.assert_not_in(2, [1, 2, 3])  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

# --- assert_size / empty / not_empty ---

func test_assert_size(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_size([1, 2, 3], 3)
	h.assert_size([1], 5)  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

func test_assert_empty(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_empty([])
	h.assert_empty({})
	h.assert_empty("")
	h.assert_empty([1])  # fail
	t.assert_eq(h.passes, 3)
	t.assert_eq(h.failures, 1)

func test_assert_not_empty(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_not_empty([1])
	h.assert_not_empty([])  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

# --- assert_is ---

class _Foo extends RefCounted:
	pass

func test_assert_is_script(t: TestHelpers) -> void:
	var h := _sut()
	var inst := _Foo.new()
	h.assert_is(inst, _Foo)
	t.assert_eq(h.passes, 1)

# --- assert_contains / match ---

func test_assert_contains(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_contains("hello world", "world")
	h.assert_contains("hello", "xyz")  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

func test_assert_match_regex(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_match("abc123", "^[a-z]+\\d+$")
	h.assert_match("abc", "^\\d+$")  # fail
	t.assert_eq(h.passes, 1)
	t.assert_eq(h.failures, 1)

# --- assert_log / assert_logged_error ---
# 注意：KiteLog 是 autoload，自测期间共享。每个测试用前 clear_recent。

func test_assert_log_warn_via_new_api(t: TestHelpers) -> void:
	var h := _sut()
	KiteLog.clear_recent()
	KiteLog.warn(&"test_helpers_self", "hello_warn_xyz")
	h.assert_log(KiteLog.Level.WARN, &"test_helpers_self", "hello_warn_xyz")
	t.assert_eq(h.passes, 1)
	KiteLog.clear_recent()

func test_assert_log_error_level(t: TestHelpers) -> void:
	var h := _sut()
	KiteLog.clear_recent()
	KiteLog.error(&"test_helpers_self", "boom_marker")
	h.assert_log(KiteLog.Level.ERROR, &"test_helpers_self", "boom_marker")
	t.assert_eq(h.passes, 1)
	KiteLog.clear_recent()

func test_assert_log_no_match_fails(t: TestHelpers) -> void:
	var h := _sut()
	KiteLog.clear_recent()
	h.assert_log(KiteLog.Level.WARN, &"nope", "nope")
	t.assert_eq(h.failures, 1)

func test_assert_log_warn_alias_still_works(t: TestHelpers) -> void:
	var h := _sut()
	KiteLog.clear_recent()
	KiteLog.warn(&"test_helpers_self", "alias_marker")
	h.assert_log_warn(&"test_helpers_self", "alias_marker")
	t.assert_eq(h.passes, 1)
	KiteLog.clear_recent()

func test_assert_logged_error_callable(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_logged_error(
		func(): KiteLog.error(&"sut", "trigger_marker"),
		&"sut",
		"trigger_marker"
	)
	t.assert_eq(h.passes, 1)

func test_assert_logged_error_callable_no_error(t: TestHelpers) -> void:
	var h := _sut()
	h.assert_logged_error(
		func(): pass,
		&"sut",
		"missing"
	)
	t.assert_eq(h.failures, 1)
