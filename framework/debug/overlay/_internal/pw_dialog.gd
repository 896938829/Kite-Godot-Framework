# 密码输入对话框（KiteDebug 内部使用）。
#
# 行为：
#   - LineEdit 设 secret=true，输入字符显示为 *
#   - 回车或点确认按钮发出 `submitted(input)` 信号；DebugGate 决定成功/失败
#   - show_error() 用于失败重试时清空输入并显示错误信息
#   - 移动端：focus 触发 LineEdit 自动弹虚拟键盘
#
# 关闭策略：dialog_hide_on_ok = false，避免确认按钮自动关闭——失败时需要保留对话框
# 让用户重输；成功/锁定时由调用方 queue_free()。
extends AcceptDialog

# 输入完毕信号；参数是用户输入的明文密码。
signal submitted(input: String)

var _input: LineEdit = null
var _err: Label = null

func _init() -> void:
	title = "KiteDebug 密码"
	dialog_hide_on_ok = false
	# 为防止用户用 ESC 触发 cancel 后框残留，复用 AcceptDialog 默认 cancel 按钮即可
	add_cancel_button("取消")
	get_ok_button().text = "确认"

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(260, 0)
	add_child(vb)

	var prompt := Label.new()
	prompt.text = "输入调试密码"
	vb.add_child(prompt)

	_input = LineEdit.new()
	_input.secret = true
	_input.custom_minimum_size = Vector2(240, 0)
	# 回车直接提交，避免移动端必须先点确认
	_input.text_submitted.connect(_on_text_submitted)
	vb.add_child(_input)

	_err = Label.new()
	_err.add_theme_color_override("font_color", Color(1, 0.4, 0.4))
	vb.add_child(_err)

	# 主流程：点“确认”→ confirmed 信号 → 转发为 submitted
	confirmed.connect(_on_confirmed)
	# 弹出后立即抓焦点，触发移动端虚拟键盘
	about_to_popup.connect(_on_about_to_popup)

func _on_about_to_popup() -> void:
	_input.grab_focus()

func _on_confirmed() -> void:
	submitted.emit(_input.text)

func _on_text_submitted(_t: String) -> void:
	submitted.emit(_input.text)

# 失败重试时调：清空输入 + 显示错误文案，重新抓焦点。
func show_error(msg: String) -> void:
	_err.text = msg
	_input.clear()
	_input.grab_focus()
