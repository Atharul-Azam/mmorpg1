extends Node
## Keeps each spawn area populated. Knows nothing about how monsters behave.

signal monster_spawned(monster: CharacterBody2D)

const JsonFile := preload("res://scripts/core/json_file.gd")
const MonsterDatabase := preload("res://scripts/monsters/monster_database.gd")
const SpawnRules := preload("res://scripts/monsters/spawn_rules.gd")
const MapData := preload("res://scripts/world/map_data.gd")
const Navigation := preload("res://scripts/world/navigation.gd")
const MONSTER_SCENE := preload("res://scenes/monsters/monster.tscn")

const SPAWNS_PATH := "res://data/spawns.json"
const MIN_PLAYER_DISTANCE := 96.0
const RETRY_SECONDS := 1.0

var _definitions: Dictionary = {}
var _areas: Array[Dictionary] = []
var _map: MapData
var _navigation: Navigation
var _parent: Node2D
var _player: CharacterBody2D
var _rng := RandomNumberGenerator.new()


func setup(map: MapData, navigation: Navigation, parent: Node2D, player: CharacterBody2D) -> void:
	_map = map
	_navigation = navigation
	_parent = parent
	_player = player
	_rng.randomize()
	_definitions = MonsterDatabase.load_all()


## Reads the spawn areas and fills each one.
func start() -> void:
	for entry: Dictionary in JsonFile.read_object(SPAWNS_PATH).get("areas", []):
		var id := str(entry["monster"])
		if not _definitions.has(id):
			push_error("Spawn area uses unknown monster '%s'" % id)
			continue
		var rect: Array = entry["rect"]
		var area := {
			"monster": id,
			"rect": Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3])),
			"max_alive": int(entry["max_alive"]),
			"respawn_delay": float(entry["respawn_delay"]),
			"alive": [],
			"wait": 0.0,
		}
		_areas.append(area)
		for i in int(area["max_alive"]):
			_spawn_in(area)


## Removes every monster and stops respawning (used by tests).
func clear() -> void:
	_areas.clear()
	for monster in get_tree().get_nodes_in_group("monsters"):
		monster.remove_from_group("monsters")
		monster.queue_free()


func spawn_monster(id: String, at: Vector2) -> CharacterBody2D:
	var monster: CharacterBody2D = MONSTER_SCENE.instantiate()
	monster.position = at
	_parent.add_child(monster)
	monster.setup(_definitions[id], _navigation, _player)
	monster_spawned.emit(monster)
	return monster


func _process(delta: float) -> void:
	for area in _areas:
		var alive: Array = area["alive"]
		if alive.size() >= int(area["max_alive"]):
			continue
		area["wait"] = float(area["wait"]) - delta
		if float(area["wait"]) <= 0.0:
			# One at a time; try again soon if the player is standing in the area.
			var spawned := _spawn_in(area)
			area["wait"] = float(area["respawn_delay"]) if spawned else RETRY_SECONDS


func _spawn_in(area: Dictionary) -> bool:
	var cell := SpawnRules.pick_cell(_map, area["rect"], _player.position, MIN_PLAYER_DISTANCE, _rng)
	if cell == SpawnRules.NO_CELL:
		return false
	var monster := spawn_monster(area["monster"], Navigation.feet_position(cell))
	var alive: Array = area["alive"]
	alive.append(monster)
	monster.died.connect(_on_monster_died.bind(area))
	return true


func _on_monster_died(monster: CharacterBody2D, area: Dictionary) -> void:
	var alive: Array = area["alive"]
	# Start the full delay only if the area was full; otherwise one is already counting.
	if alive.size() >= int(area["max_alive"]):
		area["wait"] = float(area["respawn_delay"])
	alive.erase(monster)
