extends RefCounted
## A monster's health.

const Damage := preload("res://scripts/combat/damage.gd")

var max_hp: int
var hp: int
var defense: int


func _init(data: Dictionary) -> void:
	max_hp = maxi(1, int(data.get("max_hp", 1)))
	hp = max_hp
	defense = int(data.get("defense", 0))


func is_dead() -> bool:
	return hp <= 0


## Returns the HP actually lost; a dead monster loses nothing.
func take_damage(attack: int) -> int:
	if is_dead():
		return 0
	var lost := mini(hp, Damage.calculate(attack, defense))
	hp -= lost
	return lost
