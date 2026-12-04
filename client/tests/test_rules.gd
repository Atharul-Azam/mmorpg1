extends SceneTree
## Unit tests for the gameplay rules (no scenes).
##   godot --headless --path client --script res://tests/test_rules.gd

const Damage := preload("res://scripts/combat/damage.gd")
const AttackArea := preload("res://scripts/combat/attack_area.gd")
const ItemDatabase := preload("res://scripts/items/item_database.gd")
const Inventory := preload("res://scripts/items/inventory.gd")
const ItemDrop := preload("res://scripts/world/item_drop.gd")
const LootRoller := preload("res://scripts/items/loot_roller.gd")
const Character := preload("res://scripts/stats/character.gd")
const PlayerStats := preload("res://scripts/stats/player_stats.gd")
const MonsterStats := preload("res://scripts/monsters/monster_stats.gd")
const MonsterBrain := preload("res://scripts/monsters/monster_brain.gd")
const MonsterDatabase := preload("res://scripts/monsters/monster_database.gd")

var _failures := 0
var _items := ItemDatabase.new()


func _initialize() -> void:
	_check(_items.load_items(), "item data loads")
	_test_damage_and_health()
	_test_progression()
	_test_monsters()
	_test_loot()
	_test_inventory()
	_test_equipment()
	print("FAILED: %d" % _failures if _failures else "All tests passed")
	quit(1 if _failures else 0)


func _test_damage_and_health() -> void:
	_check(Damage.calculate(10, 3) == 7, "damage subtracts defense")
	_check(Damage.calculate(2, 50) == 1, "an attack always does at least 1")
	_check(Damage.calculate(0, 0) == 0 and Damage.calculate(-5, 0) == 0, "no attack, no damage")
	var stats := PlayerStats.new()
	_check(stats.take_damage(12) == 10 and stats.hp == 90, "player takes reduced damage")
	_check(stats.heal(500) == 10 and stats.hp == 100, "healing stops at max HP")
	_check(stats.heal(-5) == 0 and stats.hp == 100, "negative healing is ignored")
	var deaths: Array = []
	stats.died.connect(func() -> void: deaths.append(true))
	stats.take_damage(9999)
	stats.take_damage(9999)
	_check(stats.hp == 0 and stats.is_dead() and deaths.size() == 1, "HP stops at zero, one death")
	_check(stats.heal(10) == 0, "the dead cannot be healed")
	stats.revive()
	_check(stats.hp == stats.max_hp and not stats.is_dead(), "revive restores full HP")
	_check(AttackArea.contains(Vector2.ZERO, Vector2.RIGHT, Vector2(20, 0), 7.0), "target ahead is hit")
	_check(not AttackArea.contains(Vector2.ZERO, Vector2.RIGHT, Vector2(-20, 0), 7.0), "target behind is not")


func _test_progression() -> void:
	var stats := PlayerStats.new()
	stats.gain_xp(49)
	_check(stats.level == 1 and stats.xp == 49, "XP accumulates below the threshold")
	stats.take_damage(30)
	stats.gain_xp(11)
	_check(stats.level == 2 and stats.xp == 10, "spare XP carries over")
	_check(stats.max_hp == 120 and stats.hp == 120, "level-up raises max HP and heals")
	_check(stats.base_attack == 12 and stats.base_defense == 3, "level-up raises attack and defense")
	_check(stats.xp_to_next_level() == 90, "next level needs more XP")
	stats.gain_xp(-100)
	_check(stats.xp == 10, "negative XP is ignored")
	stats.gain_xp(80 + 130)
	_check(stats.level == 4, "one reward can grant several levels")


func _test_monsters() -> void:
	var definitions := MonsterDatabase.load_all()
	_check(definitions.has("slime") and definitions.has("goblin") and definitions.has("wolf"),
		"three monster types are defined")
	var monster := MonsterStats.new(definitions["slime"])
	monster.take_damage(9999)
	_check(monster.is_dead() and monster.hp == 0, "monster dies at zero HP")
	_check(monster.take_damage(10) == 0, "a dead monster cannot be damaged again")

	var brain := MonsterBrain.new(definitions["slime"])
	brain.tick(0.1, 500.0, true)
	_check(brain.state == MonsterBrain.State.IDLE, "idle when the player is far")
	brain.tick(0.1, 50.0, true)
	_check(brain.state == MonsterBrain.State.CHASE, "chases a nearby player")
	_check(not brain.tick(0.1, 10.0, true) and brain.state == MonsterBrain.State.ATTACK, "winds up first")
	var strikes := 0
	for i in 30:
		# Being hit every 0.45 s must not lock the monster out of attacking.
		if i % 9 == 0:
			brain.hurt()
		if brain.tick(0.05, 10.0, true):
			strikes += 1
	_check(strikes >= 1, "still attacks while being hit")
	brain.tick(1.0, 500.0, true)
	_check(brain.state == MonsterBrain.State.IDLE, "gives up outside aggro range")
	brain.die()
	_check(not brain.tick(5.0, 1.0, true) and brain.state == MonsterBrain.State.DEAD, "dead stays dead")


func _test_loot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var table: Array = [
		{"item": "gold_coins", "chance": 1.0, "min": 3, "max": 5},
		{"item": "rusty_sword", "chance": 0.0},
	]
	var valid := true
	for i in 100:
		var loot := LootRoller.roll(table, rng)
		valid = valid and loot.size() == 1 and loot[0]["id"] == "gold_coins" \
			and loot[0]["count"] >= 3 and loot[0]["count"] <= 5
	_check(valid, "loot respects chances and quantity range")


func _test_inventory() -> void:
	var bag := Inventory.new(_items)
	bag.add("health_potion", 7)
	bag.add("health_potion", 7)
	_check(bag.stack_at(0)["count"] == 10 and bag.stack_at(1)["count"] == 4, "stacks split at the limit")
	_check(bag.add("nonsense", 1) == 1 and bag.add("gold_coins", -5) == 0 and bag.count_of("gold_coins") == 0,
		"unknown items and negative counts are rejected")
	_check(bag.remove_at(1, 99) == 4 and bag.stack_at(1).is_empty(), "removal never goes negative")
	_check(bag.remove_at(1, 1) == 0 and bag.remove_at(0, -3) == 0 and bag.count_of("health_potion") == 10,
		"invalid removal changes nothing")
	var copy := bag.stack_at(0)
	copy["count"] = 999
	_check(bag.count_of("health_potion") == 10, "callers cannot edit slots directly")

	var full := Inventory.new(_items)
	_check(full.add("wooden_sword", 25) == 5 and full.count_of("wooden_sword") == 20, "capacity is 20 slots")

	var drop := ItemDrop.new()
	drop.item_id = "wooden_sword"
	drop.count = 1
	_check(drop.collect_into(full) == 0 and not drop.collected, "a full bag leaves the drop")
	full.remove_at(0, 1)
	_check(drop.collect_into(full) == 1 and drop.collect_into(full) == 0, "a drop is collected only once")
	_check(full.count_of("wooden_sword") == 20, "no duplicate from the second attempt")


func _test_equipment() -> void:
	var hero := Character.new(_items)
	hero.inventory.add("wooden_sword", 1)
	hero.inventory.add("rusty_sword", 1)
	hero.inventory.add("leather_armor", 1)
	_check(hero.equip(0) and hero.stats.attack_power() == 14, "weapon adds attack")
	_check(hero.inventory.count_of("wooden_sword") == 0, "equipped item leaves the inventory")
	_check(hero.equip(1) and hero.stats.attack_power() == 16, "swapping replaces the bonus")
	_check(hero.inventory.count_of("wooden_sword") == 1 and hero.inventory.count_of("rusty_sword") == 0,
		"swap returns the old weapon exactly once")
	_check(hero.equip(2) and hero.stats.defense() == 5, "armor adds defense")
	_check(hero.unequip("weapon") and hero.stats.attack_power() == 10, "unequip removes the bonus")
	_check(not hero.unequip("weapon") and hero.inventory.count_of("rusty_sword") == 1, "no double unequip")
	hero.inventory.add("wooden_sword", 30)
	_check(not hero.unequip("chest") and hero.equipment.item_in("chest") == "leather_armor",
		"cannot unequip into a full inventory")

	var other := Character.new(_items)
	other.inventory.add("health_potion", 2)
	_check(not other.equip(0), "a potion cannot be equipped")
	_check(not other.use(0) and other.inventory.count_of("health_potion") == 2, "no potion used at full HP")
	other.stats.take_damage(52)
	_check(other.use(0) and other.stats.hp == 90 and other.inventory.count_of("health_potion") == 1,
		"potion heals and is consumed")
	_check(other.take_stack(0)["count"] == 1 and other.take_stack(0).is_empty(), "a stack is dropped once")


func _check(passed: bool, label: String) -> void:
	print("%s  %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
