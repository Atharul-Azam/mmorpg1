extends RefCounted
## Player health, level and XP. Change values only through these methods.

signal changed
signal leveled_up(new_level: int)
signal died

const Damage := preload("res://scripts/combat/damage.gd")

const MAX_LEVEL := 50
const HP_PER_LEVEL := 20
const ATTACK_PER_LEVEL := 2
const DEFENSE_PER_LEVEL := 1

var level := 1
var max_hp := 100
var hp := 100
var xp := 0
var base_attack := 10
var base_defense := 2
var attack_bonus := 0
var defense_bonus := 0


func attack_power() -> int:
	return base_attack + attack_bonus


func defense() -> int:
	return base_defense + defense_bonus


func xp_to_next_level() -> int:
	return 50 + (level - 1) * 40


func is_dead() -> bool:
	return hp <= 0


## Returns the HP actually lost.
func take_damage(attack: int) -> int:
	if is_dead():
		return 0
	var lost := mini(hp, Damage.calculate(attack, defense()))
	if lost == 0:
		return 0
	hp -= lost
	changed.emit()
	if hp == 0:
		died.emit()
	return lost


## Returns the HP actually restored. The dead cannot be healed, only revived.
func heal(amount: int) -> int:
	if is_dead() or amount <= 0:
		return 0
	var restored := mini(amount, max_hp - hp)
	if restored > 0:
		hp += restored
		changed.emit()
	return restored


func revive() -> void:
	hp = max_hp
	changed.emit()


func gain_xp(amount: int) -> void:
	if is_dead() or amount <= 0 or level >= MAX_LEVEL:
		return
	xp += amount
	while level < MAX_LEVEL and xp >= xp_to_next_level():
		xp -= xp_to_next_level()
		level += 1
		max_hp += HP_PER_LEVEL
		base_attack += ATTACK_PER_LEVEL
		base_defense += DEFENSE_PER_LEVEL
		hp = max_hp
		leveled_up.emit(level)
	if level >= MAX_LEVEL:
		xp = 0
	changed.emit()


func set_equipment_bonus(attack: int, armor: int) -> void:
	attack_bonus = maxi(0, attack)
	defense_bonus = maxi(0, armor)
	changed.emit()
