extends Node2D
## Another player, drawn from the server's positions.

const PlayerSprite := preload("res://scripts/player/player_sprite.gd")
const Interpolator := preload("res://scripts/net/interpolator.gd")
const NameTag := preload("res://scripts/net/name_tag.gd")
const SHEET := preload("res://assets/characters/player.png")

const DELAY := 0.12
const TINT := Color(0.86, 0.9, 1.0)
const DEAD_TINT := Color(0.55, 0.55, 0.68)

var _sprite: PlayerSprite
var _path := Interpolator.new(DELAY)
var _dead := false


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


func push_state(at: Vector2, facing: int, moving: bool, dead: bool) -> void:
	_path.push(at, {"facing": clampi(facing, 0, 3), "moving": moving})
	_set_dead(dead)


func teleport(at: Vector2) -> void:
	position = at
	_path.reset(at, {"facing": 0, "moving": false})
	_set_dead(false)


func face(facing: int) -> void:
	_sprite.facing = clampi(facing, 0, 3) as PlayerSprite.Facing
	_path.push(position, {"facing": clampi(facing, 0, 3), "moving": false})


func facing_vector() -> Vector2:
	return _sprite.facing_vector()


func flash() -> void:
	if _dead:
		return
	_sprite.modulate = Color(1.0, 0.4, 0.4)
	create_tween().tween_property(_sprite, "modulate", TINT, 0.2)


func _set_dead(dead: bool) -> void:
	if dead == _dead:
		return
	_dead = dead
	_sprite.rotation = PI / 2.0 if dead else 0.0
	_sprite.modulate = DEAD_TINT if dead else TINT


func _process(delta: float) -> void:
	var now := _path.advance(delta)
	if now.is_empty():
		return
	position = now["at"]
	if not _dead:
		_sprite.facing = int(now["info"]["facing"]) as PlayerSprite.Facing
		_sprite.animate(Vector2.ZERO, now["info"]["moving"], delta)
