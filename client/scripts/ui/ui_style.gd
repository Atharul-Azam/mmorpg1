extends RefCounted
## Shared look for the UI, using colours from the pixel art.

const INK := Color("221e2c")
const PANEL := Color("33293a")
const WOOD := Color("96643e")
const WOOD_LIGHT := Color("b88450")
const GOLD := Color("e2ac3e")
const TEXT := Color("f4ead2")
const HEALTH := Color("cc3e50")
const XP := Color("60aaa4")


static func box(fill: Color, border: Color, margin := 4.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_content_margin_all(margin)
	style.anti_aliasing = false
	return style


static func theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 8
	result.set_color("font_color", "Label", TEXT)
	result.set_stylebox("panel", "PanelContainer", box(PANEL, WOOD))
	for state: String in ["normal", "disabled"]:
		result.set_stylebox(state, "Button", box(INK, WOOD, 2.0))
	result.set_stylebox("hover", "Button", box(PANEL, WOOD_LIGHT, 2.0))
	result.set_stylebox("pressed", "Button", box(PANEL, GOLD, 2.0))
	result.set_color("font_color", "Button", TEXT)
	result.set_stylebox("normal", "LineEdit", box(INK, WOOD, 2.0))
	result.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, GOLD, 2.0))
	result.set_color("font_color", "LineEdit", TEXT)
	result.set_color("font_color", "CheckBox", TEXT)
	return result


static func label(text := "", color := TEXT) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_color_override("font_color", color)
	return node


## Buttons never take keyboard focus, so Space and arrows stay game controls.
static func button(text := "") -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	return node
