extends CharacterBody2D
## The local player's body. The origin is at the character's feet.

signal hurt(amount: int)
signal respawned
signal swung(facing: int)

const MovementRules := preload("res://scripts/player/movement_rules.gd")
const PlayerInput := preload("res://scripts/player/player_input.gd")
const PlayerStats := preload("res://scripts/stats/player_stats.gd")

const RESPAWN_SECONDS := 3.0
const PROTECTION_SECONDS := 1.5

@onready var sprite: Sprite2D = $Sprite
@onready var camera: Camera2D = $Camera
@onready var combat: Node = $Combat

var stats: PlayerStats
var spawn_point := Vector2.ZERO
## Set while a menu is open; attacking is disabled but walking is not.
var menu_open := false
## The direction asked for this frame; online play sends it to the server.
var intent := Vector2.ZERO
var _respawn_left := 0.0
var _protected_left := 0.0
## Online play: the server decides damage, death and respawn.
var server_controlled := false
var _down := false


## Call before adding to the tree.
func setup(player_stats: PlayerStats, start: Vector2) -> void:
	stats = player_stats
	spawn_point = start
	position = start
	stats.died.connect(_on_died)


func _physics_process(delta: float) -> void:
	if stats.is_dead():
		intent = Vector2.ZERO
		if not server_controlled:
			_respawn_left -= delta
			if _respawn_left <= 0.0:
				_respawn()
		return
	if _down:
		_stand_up()
	_protected_left = maxf(0.0, _protected_left - delta)

	var typing := PlayerInput.is_typing(get_viewport())
	var direction := Vector2.ZERO if typing else PlayerInput.direction()
	intent = direction
	velocity = MovementRules.velocity_for(direction)
	var before := position
	move_and_slide()
	# Animate only when the body really moved, not when pushing into a wall.
	var moved := position.distance_squared_to(before) > 0.01
	sprite.animate(direction, moved, delta)

	if not typing and Input.is_action_just_pressed("attack"):
		try_attack()


func try_attack() -> bool:
	if stats.is_dead() or menu_open:
		return false
	if not combat.try_attack(position, sprite.facing_vector(), stats.attack_power()):
		return false
	swung.emit(int(sprite.facing))
	return true


func is_targetable() -> bool:
	return not stats.is_dead()


func receive_attack(attack: int) -> void:
	if _protected_left > 0.0:
		return
	var lost := stats.take_damage(attack)
	if lost > 0:
		hurt.emit(lost)
		if not stats.is_dead():
			_flash()


## Online play: shows a hit the server reported. `hp_left` is the server's value.
func show_hit(amount: int, hp_left: int) -> void:
	hurt.emit(amount)
	if hp_left > 0:
		_flash()


## Online play: the server moved us back to the spawn point.
func respawn_at(at: Vector2) -> void:
	spawn_point = at
	position = at
	_stand_up()
	camera.reset_smoothing()
	respawned.emit()


func set_camera_limits(area: Rect2i) -> void:
	camera.limit_left = area.position.x
	camera.limit_top = area.position.y
	camera.limit_right = area.end.x
	camera.limit_bottom = area.end.y
	camera.reset_smoothing()


func _flash() -> void:
	sprite.modulate = Color(1.0, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)


func _on_died() -> void:
	_respawn_left = RESPAWN_SECONDS
	velocity = Vector2.ZERO
	_down = true
	sprite.rotation = PI / 2.0
	sprite.modulate = Color(0.6, 0.6, 0.7)


func _stand_up() -> void:
	_down = false
	sprite.rotation = 0.0
	sprite.modulate = Color.WHITE


func _respawn() -> void:
	position = spawn_point
	_stand_up()
	_protected_left = PROTECTION_SECONDS
	stats.revive()
	camera.reset_smoothing()
	respawned.emit()
