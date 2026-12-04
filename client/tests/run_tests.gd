extends SceneTree
## Headless smoke test. From the repository root:
##   godot --headless --path client --import
##   godot --headless --path client --script res://tests/run_tests.gd

const MovementRules := preload("res://scripts/player/movement_rules.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(is_equal_approx(MovementRules.velocity_for(Vector2(1, 1)).length(), MovementRules.SPEED),
		"diagonal movement is not faster than straight movement")

	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(3)
	var player: CharacterBody2D = game.player
	_check(player != null, "map loads and player spawns")
	if player == null:
		quit(1)
		return
	var map: RefCounted = game.world.map

	var start := player.position
	await _walk("move_left", 30)
	_check(player.position.x < start.x - 20.0, "player moves on open ground")

	# Column 11, row 20 is open grass just above the pond.
	player.position = Vector2(11 * 16 + 8, 20 * 16 + 11)
	await _frames(2)
	await _walk("move_down", 120)
	var pond_top := 22 * 16
	_check(player.position.y <= pond_top + 0.5 and player.position.y > pond_top - 4.0,
		"water stops the player at the shore (y=%.2f)" % player.position.y)

	# Walk into the western forest border from the main path.
	player.position = Vector2(6 * 16 + 8, 16 * 16 + 11)
	await _frames(2)
	await _walk("move_left", 180)
	_check(player.position.x - 5.0 >= 16.0 and not map.is_solid(Vector2i(player.position / 16.0)),
		"forest border keeps the player inside the map (x=%.2f)" % player.position.x)

	var camera: Camera2D = player.camera
	_check(camera.is_current() and camera.limit_right == map.bounds().end.x
		and camera.limit_bottom == map.bounds().end.y, "camera follows and is limited to the map")

	print("FAILED: %d" % _failures if _failures else "All tests passed")
	quit(1 if _failures else 0)


func _walk(action: String, frames: int) -> void:
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(passed: bool, label: String) -> void:
	print("%s  %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
