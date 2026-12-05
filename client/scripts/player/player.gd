extends CharacterBody2D
## The local player's body. The origin is at the character's feet.

signal hurt(amount: int)
signal respawned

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


## Call before adding to the tree.
func setup(player_stats: PlayerStats, start: Vector2) -> void:
	stats = player_stats
	spawn_point = start
	position = start
	stats.died.connect(_on_died)


func _physics_process(delta: float) -> void:
	if stats.is_dead():
		intent = Vector2.ZERO
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_respawn()
		return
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
	return combat.try_attack(position, sprite.facing_vector(), stats.attack_power())


func is_targetable() -> bool:
	return not stats.is_dead()


func receive_attack(attack: int) -> void:
	if _protected_left > 0.0:
		return
	var lost := stats.take_damage(attack)
	if lost > 0:
		hurt.emit(lost)
		if not stats.is_dead():
			sprite.modulate = Color(1.0, 0.4, 0.4)
			create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)


func set_camera_limits(area: Rect2i) -> void:
	camera.limit_left = area.position.x
	camera.limit_top = area.position.y
	camera.limit_right = area.end.x
	camera.limit_bottom = area.end.y
	camera.reset_smoothing()


func _on_died() -> void:
	_respawn_left = RESPAWN_SECONDS
	velocity = Vector2.ZERO
	sprite.rotation = PI / 2.0
	sprite.modulate = Color(0.6, 0.6, 0.7)


func _respawn() -> void:
	position = spawn_point
	sprite.rotation = 0.0
	sprite.modulate = Color.WHITE
	_protected_left = PROTECTION_SECONDS
	stats.revive()
	camera.reset_smoothing()
	respawned.emit()
