extends Node2D
## Another player: draws their server positions slightly in the past, smoothly.

const PlayerSprite := preload("res://scripts/player/player_sprite.gd")
const NameTag := preload("res://scripts/net/name_tag.gd")
const SHEET := preload("res://assets/characters/player.png")

const DELAY := 0.12
const TINT := Color(0.86, 0.9, 1.0)

var _sprite: PlayerSprite
var _samples: Array[Dictionary] = []
var _clock := 0.0


## Call before adding to the tree.
func setup(player_name: String, at: Vector2, facing: int) -> void:
	position = at
	_sprite = PlayerSprite.new()
	_sprite.texture = SHEET
	_sprite.hframes = 4
	_sprite.vframes = 4
	_sprite.position = Vector2(0, -11)
	_sprite.modulate = TINT
	_sprite.facing = clampi(facing, 0, 3) as PlayerSprite.Facing
	_sprite.frame = clampi(facing, 0, 3) * 4
	add_child(_sprite)
	var tag := NameTag.new()
	tag.setup(player_name, Color.WHITE)
	add_child(tag)


func push_state(at: Vector2, facing: int, moving: bool) -> void:
	_samples.append({"time": _clock, "at": at, "facing": clampi(facing, 0, 3), "moving": moving})
	if _samples.size() > 30:
		_samples.pop_front()


func _process(delta: float) -> void:
	_clock += delta
	if _samples.is_empty():
		return
	var render_time := _clock - DELAY
	while _samples.size() > 1 and float(_samples[1]["time"]) <= render_time:
		_samples.pop_front()
	var from := _samples[0]
	var target: Vector2 = from["at"]
	if _samples.size() > 1:
		var to := _samples[1]
		var span := maxf(0.001, float(to["time"]) - float(from["time"]))
		var weight := clampf((render_time - float(from["time"])) / span, 0.0, 1.0)
		target = target.lerp(to["at"], weight)
	position = target
	_sprite.facing = int(from["facing"]) as PlayerSprite.Facing
	_sprite.animate(Vector2.ZERO, from["moving"], delta)
