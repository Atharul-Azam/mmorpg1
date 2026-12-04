extends Sprite2D
## Monster visuals: 2-frame animation, hit flash, lunge and death.

const FRAMES_PER_SECOND := 5.0
const HIT_TINT := Color(1.0, 0.35, 0.35)

var _time := 0.0
var _rest := Vector2.ZERO


func setup(sheet: Texture2D) -> void:
	texture = sheet
	hframes = 2
	_rest = Vector2(0, -sheet.get_height() / 2.0 + 1.0)
	position = _rest


func height() -> float:
	return float(texture.get_height())


func animate(movement: Vector2, delta: float) -> void:
	_time += delta
	frame = int(_time * FRAMES_PER_SECOND) % 2
	if absf(movement.x) > 1.0:
		flip_h = movement.x > 0.0


func flash() -> void:
	modulate = HIT_TINT
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.2)


func lunge(direction: Vector2) -> void:
	if absf(direction.x) > 0.1:
		flip_h = direction.x > 0.0
	var tween := create_tween()
	tween.tween_property(self, "position", _rest + direction * 4.0, 0.08)
	tween.tween_property(self, "position", _rest, 0.12)


func play_death() -> Tween:
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(1.3, 0.2), 0.25)
	tween.parallel().tween_property(self, "position", Vector2(0, -2), 0.25)
	tween.tween_property(self, "modulate:a", 0.0, 0.25)
	return tween
