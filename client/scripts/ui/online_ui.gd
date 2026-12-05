extends CanvasLayer
## Connection status, reconnect, log out and world chat.

signal chat_submitted(text: String)
signal reconnect_pressed
signal logout_pressed

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const NetworkManager := preload("res://scripts/net/network_manager.gd")
const MAX_LINES := 50

var _status: Label
var _reconnect: Button
var _chat_box: VBoxContainer
var _log: RichTextLabel
var _entry: LineEdit
var _lines: Array[String] = []


func setup() -> void:
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var bar := HBoxContainer.new()
	bar.position = Vector2(236, 4)
	bar.size = Vector2(240, 14)
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	_status = UiStyle.label()
	_status.add_theme_color_override("font_outline_color", UiStyle.INK)
	_status.add_theme_constant_override("outline_size", 3)
	bar.add_child(_status)
	_reconnect = UiStyle.button("Reconnect")
	_reconnect.pressed.connect(func() -> void: reconnect_pressed.emit())
	bar.add_child(_reconnect)
	var logout := UiStyle.button("Log out")
	logout.pressed.connect(func() -> void: logout_pressed.emit())
	bar.add_child(logout)

	_chat_box = VBoxContainer.new()
	_chat_box.position = Vector2(312, 150)
	_chat_box.size = Vector2(164, 98)
	_chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_chat_box)
	# Plain text only, so chat can never inject markup.
	_log = RichTextLabel.new()
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.custom_minimum_size = Vector2(164, 80)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_font_size_override("normal_font_size", 8)
	_log.add_theme_color_override("default_color", UiStyle.TEXT)
	_log.add_theme_color_override("font_outline_color", UiStyle.INK)
	_log.add_theme_constant_override("outline_size", 3)
	_chat_box.add_child(_log)
	_entry = LineEdit.new()
	_entry.placeholder_text = "Enter to chat"
	_entry.max_length = 200
	_entry.text_submitted.connect(_on_text_submitted)
	_entry.gui_input.connect(_on_input_event)
	_chat_box.add_child(_entry)


func show_status(state: NetworkManager.State, message: String) -> void:
	_status.text = message
	_reconnect.visible = state == NetworkManager.State.DISCONNECTED


func add_line(line: String) -> void:
	_lines.append(line)
	if _lines.size() > MAX_LINES:
		_lines.pop_front()
	_log.clear()
	_log.add_text("\n".join(_lines))


func set_chat_hidden(hidden_now: bool) -> void:
	if hidden_now:
		_entry.release_focus()
	_chat_box.visible = not hidden_now


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_entry.release_focus()
	elif _chat_box.visible and not _entry.has_focus() and event.is_action_pressed("chat"):
		_entry.grab_focus()
		# Godot 4.4+ separates focus from editing.
		if _entry.has_method("edit"):
			_entry.call("edit")
		get_viewport().set_input_as_handled()


func _on_text_submitted(text: String) -> void:
	chat_submitted.emit(text)
	_entry.clear()
	_entry.release_focus()


func _on_input_event(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_entry.release_focus()
		_entry.accept_event()
