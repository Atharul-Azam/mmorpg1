extends Node2D
## Small bar drawn above a monster.

const WIDTH := 16.0

var _ratio := 1.0


func setup(sprite_height: float) -> void:
	position = Vector2(0, -sprite_height - 3.0)


func set_ratio(value: float) -> void:
	_ratio = clampf(value, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-WIDTH / 2.0 - 1.0, -1.0, WIDTH + 2.0, 4.0), Color("221e2c"))
	draw_rect(Rect2(-WIDTH / 2.0, 0.0, WIDTH * _ratio, 2.0), Color("d8465a"))
