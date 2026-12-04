extends CanvasLayer
## Health, level, XP and short messages. Reads state, never changes it.

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const PlayerStats := preload("res://scripts/stats/player_stats.gd")

const MAX_MESSAGES := 4

var _stats: PlayerStats
var _title: Label
var _hp_bar: ProgressBar
var _hp_text: Label
var _xp_bar: ProgressBar
var _xp_text: Label
var _combat_text: Label
var _messages: VBoxContainer
var _prompt: Label
var _banner: Label
var _banner_tween: Tween


func setup(stats: PlayerStats) -> void:
	_stats = stats
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var panel := PanelContainer.new()
	panel.position = Vector2(4, 4)
	panel.custom_minimum_size = Vector2(132, 0)
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	panel.add_child(column)
	_title = UiStyle.label("", UiStyle.GOLD)
	column.add_child(_title)
	_hp_bar = _bar(column, UiStyle.HEALTH)
	_hp_text = _bar_text(_hp_bar)
	_xp_bar = _bar(column, UiStyle.XP)
	_xp_text = _bar_text(_xp_bar)
	_combat_text = UiStyle.label()
	column.add_child(_combat_text)

	_messages = VBoxContainer.new()
	_messages.position = Vector2(4, 190)
	root.add_child(_messages)
	_prompt = _centred(root, 232.0)
	_banner = _centred(root, 66.0)
	_banner.add_theme_font_size_override("font_size", 16)
	_banner.add_theme_color_override("font_color", UiStyle.GOLD)
	var help := _centred(root, 254.0)
	help.text = "WASD move   Space attack   E pick up   I inventory"

	stats.changed.connect(refresh)
	refresh()


func refresh() -> void:
	var status := "Healthy"
	if _stats.is_dead():
		status = "Fallen"
	elif _stats.hp * 10 < _stats.max_hp * 3:
		status = "Wounded"
	_title.text = "Lv %d  %s" % [_stats.level, status]
	_hp_bar.max_value = _stats.max_hp
	_hp_bar.value = _stats.hp
	_hp_text.text = "HP %d / %d" % [_stats.hp, _stats.max_hp]
	_xp_bar.max_value = _stats.xp_to_next_level()
	_xp_bar.value = _stats.xp
	_xp_text.text = "XP %d / %d" % [_stats.xp, _stats.xp_to_next_level()]
	_combat_text.text = "ATK %d   DEF %d" % [_stats.attack_power(), _stats.defense()]


func notify(text: String) -> void:
	var line := UiStyle.label(text)
	line.add_theme_color_override("font_outline_color", UiStyle.INK)
	line.add_theme_constant_override("outline_size", 3)
	_messages.add_child(line)
	if _messages.get_child_count() > MAX_MESSAGES:
		var oldest := _messages.get_child(0)
		_messages.remove_child(oldest)
		oldest.queue_free()
	var tween := line.create_tween()
	tween.tween_interval(2.5)
	tween.tween_property(line, "modulate:a", 0.0, 0.5)
	tween.tween_callback(line.queue_free)


func show_banner(text: String, seconds := 2.0) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	_banner.text = text
	_banner.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(seconds)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.4)


func set_prompt(text: String) -> void:
	_prompt.text = text


func _bar(parent: Control, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(122, 11)
	bar.add_theme_stylebox_override("background", UiStyle.box(UiStyle.INK, UiStyle.WOOD, 0.0))
	bar.add_theme_stylebox_override("fill", UiStyle.box(color, UiStyle.INK, 0.0))
	parent.add_child(bar)
	return bar


func _bar_text(bar: ProgressBar) -> Label:
	var text := UiStyle.label()
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(text)
	return text


func _centred(parent: Control, y: float) -> Label:
	var node := UiStyle.label()
	node.position = Vector2(0, y)
	node.size = Vector2(480, 12)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_color_override("font_outline_color", UiStyle.INK)
	node.add_theme_constant_override("outline_size", 3)
	parent.add_child(node)
	return node
