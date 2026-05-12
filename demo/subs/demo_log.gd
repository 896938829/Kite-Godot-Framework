extends "res://demo/common/sub_demo_base.gd"

const _LogDemoLayer := preload("res://demo/layers/log_demo_layer.gd")

@onready var _tag_edit: LineEdit = $Layout/TagBar/TagEdit
@onready var _msg_edit: LineEdit = $Layout/TagBar/MsgEdit
@onready var _allow_edit: LineEdit = $Layout/FilterBar/AllowEdit
@onready var _block_edit: LineEdit = $Layout/FilterBar/BlockEdit
@onready var _opt_level: OptionButton = $Layout/LevelBar/OptLevel
@onready var _cb_to_file: CheckBox = $Layout/FileBar/CbToFile
@onready var _file_edit: LineEdit = $Layout/FileBar/FileEdit

var _orig_min_level: int = 0
var _orig_filter: PackedStringArray = PackedStringArray()
var _orig_block: PackedStringArray = PackedStringArray()
var _orig_to_file: bool = false

func _build_demo() -> void:
	demo_root_layer = _LogDemoLayer.new(root)
	_orig_min_level = KiteLog.min_level
	_orig_filter = KiteLog.tag_filter
	_orig_block = KiteLog.tag_block
	_orig_to_file = KiteLog.to_file
	_opt_level.clear()
	_opt_level.add_item("DEBUG", KiteLog.Level.DEBUG)
	_opt_level.add_item("INFO",  KiteLog.Level.INFO)
	_opt_level.add_item("WARN",  KiteLog.Level.WARN)
	_opt_level.add_item("ERROR", KiteLog.Level.ERROR)
	_opt_level.select(0)
	_opt_level.item_selected.connect(_on_level_selected)
	_cb_to_file.toggled.connect(_on_to_file_toggled)

func _exit_tree() -> void:
	KiteLog.min_level = _orig_min_level
	KiteLog.tag_filter = _orig_filter
	KiteLog.tag_block = _orig_block
	KiteLog.to_file = _orig_to_file
	super._exit_tree()

func _on_level_selected(idx: int) -> void:
	if demo_root_layer != null:
		demo_root_layer.apply_min_level(_opt_level.get_item_id(idx))

func _on_to_file_toggled(b: bool) -> void:
	if demo_root_layer != null:
		demo_root_layer.apply_file(b, _file_edit.text)

func _on_btn_apply_filter_pressed() -> void:
	if demo_root_layer != null:
		demo_root_layer.apply_filter(_allow_edit.text, _block_edit.text)

func _on_btn_debug_pressed() -> void: _emit(KiteLog.Level.DEBUG)
func _on_btn_info_pressed() -> void:  _emit(KiteLog.Level.INFO)
func _on_btn_warn_pressed() -> void:  _emit(KiteLog.Level.WARN)
func _on_btn_error_pressed() -> void: _emit(KiteLog.Level.ERROR)

func _emit(level: int) -> void:
	if demo_root_layer != null:
		demo_root_layer.log_at(level, _tag_edit.text, _msg_edit.text)
