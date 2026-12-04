extends Sprite2D
## Presentation only: picks the animation frame from the sprite sheet.
## Sheet layout: 4 walk frames per row; rows are down, left, right, up.

enum Facing { DOWN, LEFT, RIGHT, UP }

const FRAMES_PER_ROW := 4
const FRAMES_PER_SECOND := 8.0

var facing: Facing = Facing.DOWN
var _time := 0.0


func animate(direction: Vector2, moving: bool, delta: float) -> void:
	if not direction.is_zero_approx():
		facing = _facing_for(direction)
	_time = _time + delta if moving else 0.0
	# Column 0 is the standing pose; walking starts on the first stride.
	var column := 0
	if moving:
		column = (1 + int(_time * FRAMES_PER_SECOND)) % FRAMES_PER_ROW
	frame = facing * FRAMES_PER_ROW + column


func facing_vector() -> Vector2:
	match facing:
		Facing.LEFT:
			return Vector2.LEFT
		Facing.RIGHT:
			return Vector2.RIGHT
		Facing.UP:
			return Vector2.UP
	return Vector2.DOWN


func _facing_for(direction: Vector2) -> Facing:
	if absf(direction.x) >= absf(direction.y):
		return Facing.RIGHT if direction.x > 0.0 else Facing.LEFT
	return Facing.DOWN if direction.y > 0.0 else Facing.UP
