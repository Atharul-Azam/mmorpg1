extends RefCounted
## Turns local input into intents.


static func direction() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## True while a text field has focus, when game keys must be ignored.
static func is_typing(viewport: Viewport) -> bool:
	var focused := viewport.gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit
