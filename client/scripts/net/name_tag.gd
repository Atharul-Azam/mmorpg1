extends Label
## The name above a character.


func setup(player_name: String, color: Color) -> void:
	text = player_name
	position = Vector2(-40, -36)
	size = Vector2(80, 11)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 8)
	add_theme_color_override("font_color", color)
	add_theme_color_override("font_outline_color", Color("221e2c"))
	add_theme_constant_override("outline_size", 3)
