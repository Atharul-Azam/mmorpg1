extends CharacterBody2D
## A monster in the world. The origin is at its feet.

signal died(monster: CharacterBody2D)
signal damaged(monster: CharacterBody2D, amount: int)

const MonsterStats := preload("res://scripts/monsters/monster_stats.gd")
const MonsterBrain := preload("res://scripts/monsters/monster_brain.gd")
const Navigation := preload("res://scripts/world/navigation.gd")

const HOME_RADIUS := 20.0
const REPATH_SECONDS := 0.3
const HIT_RADIUS := 7.0

@onready var view: Sprite2D = $Sprite
@onready var health_bar: Node2D = $HealthBar
@onready var collision: CollisionShape2D = $Collision

var data: Dictionary = {}
var stats: MonsterStats
var brain: MonsterBrain
var home := Vector2.ZERO
var _navigation: Navigation
var _target: CharacterBody2D
var _waypoint := Vector2.ZERO
var _repath_left := 0.0


## Call right after adding to the tree.
func setup(definition: Dictionary, navigation: Navigation, target: CharacterBody2D) -> void:
	data = definition
	stats = MonsterStats.new(definition)
	brain = MonsterBrain.new(definition)
	_navigation = navigation
	_target = target
	home = position
	view.setup(load(definition["sprite"]))
	health_bar.setup(view.height())
	add_to_group("monsters")


func _physics_process(delta: float) -> void:
	if brain == null or brain.state == MonsterBrain.State.DEAD:
		return
	var distance := position.distance_to(_target.position)
	var clear := _navigation.is_line_clear(position, _target.position)
	# Without a clear line, never count as in striking distance (no hits through fences).
	if not clear:
		distance = maxf(distance, float(data["attack_range"]) + 1.0)

	if brain.tick(delta, distance, _target.is_targetable()):
		view.lunge(position.direction_to(_target.position))
		_target.receive_attack(int(data["attack"]))

	velocity = Vector2.ZERO
	if brain.state == MonsterBrain.State.CHASE:
		_head_towards(_target.position, delta)
	elif brain.state == MonsterBrain.State.IDLE and position.distance_to(home) > HOME_RADIUS:
		_head_towards(home, delta)
	move_and_slide()
	view.animate(velocity, delta)


## Returns the damage dealt.
func take_hit(attack: int) -> int:
	if stats == null or stats.is_dead():
		return 0
	var lost := stats.take_damage(attack)
	health_bar.set_ratio(float(stats.hp) / stats.max_hp)
	view.flash()
	damaged.emit(self, lost)
	if stats.is_dead():
		_die()
	else:
		brain.hurt()
	return lost


func _head_towards(goal: Vector2, delta: float) -> void:
	_repath_left -= delta
	if _navigation.is_line_clear(position, goal):
		_waypoint = goal
		_repath_left = 0.0
	elif _repath_left <= 0.0 or position.distance_to(_waypoint) < 1.0:
		_waypoint = _navigation.next_waypoint(position, goal)
		_repath_left = REPATH_SECONDS
	var offset := _waypoint - position
	var speed := minf(float(data["speed"]), offset.length() / delta)
	velocity = offset.normalized() * speed


func _die() -> void:
	brain.die()
	remove_from_group("monsters")
	collision.set_deferred("disabled", true)
	health_bar.hide()
	died.emit(self)
	view.play_death().finished.connect(queue_free)
