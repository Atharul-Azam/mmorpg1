extends Node2D
## A server monster. It only draws what the server says; it has no rules of its own.
## It is deliberately not in the "monsters" group, so local combat cannot touch it.

const MonsterView := preload("res://scripts/monsters/monster_view.gd")
const HealthBar := preload("res://scripts/monsters/health_bar.gd")
const Interpolator := preload("res://scripts/net/interpolator.gd")

## Longer than the interval between monster updates.
const DELAY := 0.18

var _view: MonsterView
var _health_bar: HealthBar
var _path := Interpolator.new(DELAY)
var _max_hp := 1
var _dying := false


## Call before adding to the tree. `data` is the server's monster description.
func setup(definition: Dictionary, data: Dictionary) -> void:
	position = Vector2(data["x"], data["y"])
	_max_hp = maxi(1, int(data["maxHp"]))
	_view = MonsterView.new()
	_view.setup(load(definition["sprite"]))
	_view.flip_h = data["right"]
	add_child(_view)
	_health_bar = HealthBar.new()
	_health_bar.setup(_view.height())
	_health_bar.set_ratio(float(data["hp"]) / _max_hp)
	add_child(_health_bar)
	_path.push(position, {"right": data["right"]})


func push_state(at: Vector2, right: bool) -> void:
	_path.push(at, {"right": right})


func show_damage(hp_left: int) -> void:
	_health_bar.set_ratio(float(hp_left) / _max_hp)
	_view.flash()


func attack_towards(point: Vector2) -> void:
	_view.lunge(position.direction_to(point))


## Plays the death animation and frees the node.
func die() -> void:
	if _dying:
		return
	_dying = true
	_health_bar.hide()
	_view.play_death().finished.connect(queue_free)


func _process(delta: float) -> void:
	var now := _path.advance(delta)
	if now.is_empty() or _dying:
		return
	var movement: Vector2 = (now["at"] - position) / maxf(delta, 0.001)
	position = now["at"]
	_view.animate(movement, delta)
	if absf(movement.x) <= 1.0:
		_view.flip_h = now["info"]["right"]
