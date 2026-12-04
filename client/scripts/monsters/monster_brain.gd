extends RefCounted
## AI state machine. It decides; monster.gd moves and monster_view.gd draws.

enum State { IDLE, CHASE, ATTACK, HURT, DEAD }

const Cooldown := preload("res://scripts/combat/cooldown.gd")
const HURT_TIME := 0.2
const WIND_UP := 0.35

var state: State = State.IDLE
var _detect_range: float
var _aggro_range: float
var _attack_range: float
var _cooldown: Cooldown
var _hurt_left := 0.0
## True once in striking distance, so being hit does not restart the wind-up.
var _engaged := false


func _init(data: Dictionary) -> void:
	_detect_range = float(data["detect_range"])
	_aggro_range = float(data["aggro_range"])
	_attack_range = float(data["attack_range"])
	_cooldown = Cooldown.new(float(data["attack_cooldown"]))


## Advances the state and returns true when the monster should strike now.
func tick(delta: float, distance: float, target_alive: bool) -> bool:
	if state == State.DEAD:
		return false
	_cooldown.tick(delta)
	if state == State.HURT:
		_hurt_left -= delta
		if _hurt_left > 0.0:
			return false
		state = State.CHASE  # being hit provokes the monster

	if not target_alive:
		state = State.IDLE
	elif state == State.IDLE:
		if distance <= _detect_range:
			state = State.CHASE
	elif distance > _aggro_range:
		state = State.IDLE

	if state == State.IDLE:
		_engaged = false
		return false

	if distance > _attack_range:
		state = State.CHASE
		_engaged = false
		return false

	state = State.ATTACK
	if not _engaged:
		_engaged = true
		_cooldown.delay(WIND_UP)
	return _cooldown.try_use()


func hurt() -> void:
	if state != State.DEAD:
		state = State.HURT
		_hurt_left = HURT_TIME


func die() -> void:
	state = State.DEAD
