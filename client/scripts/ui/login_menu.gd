extends CanvasLayer
## Sign in, register, or play offline. Only collects input and shows messages.

signal login_requested(email: String, password: String, remember: bool)
signal register_requested(email: String, password: String, username: String, remember: bool)
signal offline_requested

const UiStyle := preload("res://scripts/ui/ui_style.gd")

var _registering := false
var _title: Label
var _email: LineEdit
var _password: LineEdit
var _username: LineEdit
var _remember: CheckBox
var _submit: Button
var _switch: Button
var _offline: Button
var _message: Label


func _ready() -> void:
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var back := ColorRect.new()
	back.color = UiStyle.INK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)

	var panel := PanelContainer.new()
	panel.position = Vector2(130, 24)
	panel.custom_minimum_size = Vector2(220, 0)
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	panel.add_child(column)
	_title = UiStyle.label("", UiStyle.GOLD)
	column.add_child(_title)
	_email = _field(column, "Email")
	_password = _field(column, "Password (8+ characters)")
	_password.secret = true
	_username = _field(column, "Username (a-z, 0-9, _)")
	_username.max_length = 16
	_remember = CheckBox.new()
	_remember.text = "Stay signed in"
	column.add_child(_remember)
	_submit = _button(column)
	_submit.pressed.connect(_on_submit)
	_switch = _button(column)
	_switch.pressed.connect(_on_switch)
	_offline = _button(column)
	_offline.text = "Play offline"
	_offline.pressed.connect(func() -> void: offline_requested.emit())
	_message = UiStyle.label()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(210, 24)
	column.add_child(_message)
	for field: LineEdit in [_email, _password, _username]:
		field.text_submitted.connect(func(_text: String) -> void: _on_submit())
	_apply_mode()
	_email.grab_focus()


func show_message(text: String) -> void:
	_message.text = text


func set_busy(busy: bool, text := "") -> void:
	for button: Button in [_submit, _switch, _offline]:
		button.disabled = busy
	if busy:
		_message.text = text


func _on_submit() -> void:
	if _submit.disabled:
		return
	var email := _email.text.strip_edges().to_lower()
	var password := _password.text
	_password.clear()
	if _registering:
		register_requested.emit(email, password, _username.text.strip_edges(), _remember.button_pressed)
	else:
		login_requested.emit(email, password, _remember.button_pressed)


func _on_switch() -> void:
	_registering = not _registering
	_message.text = ""
	_apply_mode()


func _apply_mode() -> void:
	_title.text = "Mosswater - Create account" if _registering else "Mosswater - Sign in"
	_username.visible = _registering
	_submit.text = "Create account" if _registering else "Sign in"
	_switch.text = "I already have an account" if _registering else "New here? Register"


func _field(parent: Control, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	parent.add_child(field)
	return field


func _button(parent: Control) -> Button:
	var button := Button.new()
	parent.add_child(button)
	return button
