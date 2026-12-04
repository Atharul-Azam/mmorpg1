extends Node2D
## A short-lived number or word that drifts upward.

var _text := ""
var _color := Color.WHITE


## Call before adding to the tree.
func setup(text: String, color: Color) -> void:
	_text = text
	_color = color


func _ready() -> void:
	var label := Label.new()
	label.text = _text
	label.position = Vector2(-30, -8)
	label.size = Vector2(60, 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", _color)
	label.add_theme_color_override("font_outline_color", Color("221e2c"))
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	var tween := create_tween()
	tween.tween_property(self, "position:y", position.y - 14.0, 0.7)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.3).set_delay(0.4)
	tween.tween_callback(queue_free)
