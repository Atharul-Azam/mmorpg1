extends Node2D
## The arc shown when the player swings.

var _angle := 0.0


func setup(facing: Vector2) -> void:
	_angle = facing.angle()


func _ready() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.16)
	tween.tween_callback(queue_free)


func _draw() -> void:
	draw_arc(Vector2.ZERO, 15.0, _angle - 1.0, _angle + 1.0, 12, Color("fff3c4"), 3.0)
	draw_arc(Vector2.ZERO, 11.0, _angle - 0.7, _angle + 0.7, 8, Color("e2ac3e"), 1.0)
