extends SceneTree
## Integration test in the real scene.
##   godot --headless --path client --script res://tests/test_gameplay.gd

const Navigation := preload("res://scripts/world/navigation.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(3)
	var player: CharacterBody2D = game.player
	var stats: RefCounted = game.character.stats
	_check(get_nodes_in_group("monsters").size() == 9, "spawn areas fill to their limits")
	game.spawner.clear()
	await _frames(2)

	# Face down and put a slime just below the player.
	player.sprite.animate(Vector2.DOWN, false, 0.0)
	var slime: CharacterBody2D = game.spawner.spawn_monster("slime", player.position + Vector2(0, 16))
	_check(player.try_attack() and slime.stats.hp == 20, "one swing damages once")
	_check(not player.try_attack() and slime.stats.hp == 20, "cooldown blocks a second swing")
	await _frames(35)
	game.inventory_ui.set_open(true)
	_check(not player.try_attack(), "no attacking with the inventory open")
	game.inventory_ui.set_open(false)
	slime.take_hit(9999)
	slime.take_hit(9999)
	_check(stats.xp == 15, "a kill rewards XP exactly once")
	await _frames(45)
	_check(not is_instance_valid(slime), "dead monster is removed")

	# Ignore whatever the slime happened to drop.
	for node in get_nodes_in_group("item_drops"):
		node.collected = true
	game.drops.spawn("gold_coins", 5, player.position)
	var before: int = game.character.inventory.count_of("gold_coins")
	_check(game.pick_up_nearest() == 5 and game.pick_up_nearest() == 0, "drop is picked up once")
	_check(game.character.inventory.count_of("gold_coins") == before + 5, "coins are in the inventory")

	var start := player.position
	var wolf: CharacterBody2D = game.spawner.spawn_monster("wolf", start + Vector2(60, 0))
	await _frames(150)
	_check(wolf.position.distance_to(player.position) < 30.0, "wolf chases the player")
	_check(stats.hp < stats.max_hp, "wolf attacks the player")

	stats.take_damage(9999)
	_check(stats.is_dead() and not player.try_attack(), "dead player cannot attack")
	await _frames(200)
	_check(not stats.is_dead() and stats.hp == stats.max_hp, "player respawns with full HP")
	_check(player.position.distance_to(player.spawn_point) < 1.0, "player respawns at the spawn point")

	# A fence lies between these two cells; the path must go round it.
	var navigation := Navigation.new(game.world.map)
	var inside := Navigation.feet_position(Vector2i(12, 8))
	var outside := Navigation.feet_position(Vector2i(8, 8))
	_check(not navigation.is_line_clear(outside, inside), "fence blocks the straight line")
	_check(navigation.next_waypoint(outside, inside) != outside, "a way around is found")

	print("FAILED: %d" % _failures if _failures else "All tests passed")
	quit(1 if _failures else 0)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(passed: bool, label: String) -> void:
	print("%s  %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
