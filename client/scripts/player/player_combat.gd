extends Node
## The player's melee swing: cooldown, effect and one damage check per swing.

const Cooldown := preload("res://scripts/combat/cooldown.gd")
const AttackArea := preload("res://scripts/combat/attack_area.gd")
const SlashEffect := preload("res://scripts/effects/slash_effect.gd")
const Navigation := preload("res://scripts/world/navigation.gd")
const Monster := preload("res://scripts/monsters/monster.gd")

const ATTACK_COOLDOWN := 0.45
const BODY_CENTRE := Vector2(0, -6)

var navigation: Navigation
var effects: Node2D
var _cooldown := Cooldown.new(ATTACK_COOLDOWN)


func _physics_process(delta: float) -> void:
	_cooldown.tick(delta)


## Returns false while cooling down. Each monster is checked once, so one swing hits once.
func try_attack(feet: Vector2, facing: Vector2, attack: int) -> bool:
	if not _cooldown.try_use():
		return false
	var origin := feet + BODY_CENTRE
	if effects != null:
		var slash := SlashEffect.new()
		slash.setup(facing)
		slash.position = origin
		effects.add_child(slash)
	for monster in get_tree().get_nodes_in_group("monsters"):
		if not AttackArea.contains(origin, facing, monster.position + BODY_CENTRE, Monster.HIT_RADIUS):
			continue
		if navigation == null or navigation.is_line_clear(feet, monster.position):
			monster.take_hit(attack)
	return true
