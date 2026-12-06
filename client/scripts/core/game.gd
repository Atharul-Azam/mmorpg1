extends Node2D
## Entry point: creates the systems and connects them. Rules live elsewhere.

const InputActions := preload("res://scripts/core/input_actions.gd")
const ItemDatabase := preload("res://scripts/items/item_database.gd")
const LootRoller := preload("res://scripts/items/loot_roller.gd")
const Character := preload("res://scripts/stats/character.gd")
const Navigation := preload("res://scripts/world/navigation.gd")
const DropManager := preload("res://scripts/world/drop_manager.gd")
const MonsterSpawner := preload("res://scripts/monsters/monster_spawner.gd")
const Hud := preload("res://scripts/ui/hud.gd")
const InventoryUi := preload("res://scripts/ui/inventory_ui.gd")
const FloatingText := preload("res://scripts/effects/floating_text.gd")
const PlayerInput := preload("res://scripts/player/player_input.gd")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const MAP_PATH := "res://maps/grassland.json"

## A server drop was asked for (online play).
signal pickup_requested(server_id: String)

const RemoteCharacter := preload("res://scripts/net/remote_character.gd")

@onready var world: Node2D = $World

## Set before adding to the tree. Online, the server owns monsters, loot and the character.
var online := false

var player: CharacterBody2D
var items: ItemDatabase
var character: Character
var drops: DropManager
var spawner: MonsterSpawner
var hud: Hud
var inventory_ui: InventoryUi
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	InputActions.register()
	_rng.randomize()
	items = ItemDatabase.new()
	if not (items.load_items() and world.load_map(MAP_PATH)):
		return
	if online:
		character = RemoteCharacter.new(items)
	else:
		character = Character.new(items)
		character.inventory.add("wooden_sword", 1)
		character.inventory.add("health_potion", 2)

	player = PLAYER_SCENE.instantiate()
	player.setup(character.stats, world.map.spawn_position())
	player.server_controlled = online
	world.entities.add_child(player)
	player.set_camera_limits(world.map.bounds())
	var navigation := Navigation.new(world.map)
	player.combat.navigation = navigation
	player.combat.effects = world.effects

	_create_ui()

	drops = DropManager.new()
	add_child(drops)
	drops.setup(items, world.map, world.entities)
	if online:
		return
	spawner = MonsterSpawner.new()
	add_child(spawner)
	spawner.setup(world.map, navigation, world.entities, player)
	spawner.monster_spawned.connect(_on_monster_spawned)
	spawner.start()


func _create_ui() -> void:
	hud = Hud.new()
	add_child(hud)
	hud.setup(character.stats)
	inventory_ui = InventoryUi.new()
	add_child(inventory_ui)
	inventory_ui.setup(character)
	inventory_ui.toggled.connect(func(is_open: bool) -> void: player.menu_open = is_open)
	inventory_ui.message.connect(hud.notify)
	inventory_ui.drop_confirmed.connect(_on_drop_confirmed)

	character.stats.leveled_up.connect(_on_leveled_up)
	character.stats.died.connect(func() -> void: hud.show_banner("You have fallen", 2.5))
	player.respawned.connect(func() -> void: hud.notify("You wake at the crossroads"))
	player.hurt.connect(func(amount: int) -> void: float_text(player.position, str(amount), Color("ff8a8a")))


func _process(_delta: float) -> void:
	if drops == null:
		return
	var drop := drops.nearest(player.position)
	if drop == null or character.stats.is_dead():
		hud.set_prompt("")
		return
	hud.set_prompt("E: pick up %s" % items.get_item(drop.item_id)["name"])
	if Input.is_action_just_pressed("interact") and not PlayerInput.is_typing(get_viewport()):
		pick_up_nearest()


## Collects the closest drop in reach. Returns how many items were taken.
func pick_up_nearest() -> int:
	if character.stats.is_dead():
		return 0
	var drop := drops.nearest(player.position)
	if drop == null:
		return 0
	if drop.server_id != "":
		pickup_requested.emit(drop.server_id)
		return 0
	var item_name: String = items.get_item(drop.item_id)["name"]
	var taken := drop.collect_into(character.inventory)
	hud.notify("+%d %s" % [taken, item_name] if taken > 0 else "Inventory full")
	return taken


func _on_monster_spawned(monster: CharacterBody2D) -> void:
	monster.damaged.connect(_on_monster_damaged)
	monster.died.connect(_on_monster_died)


func _on_monster_damaged(monster: CharacterBody2D, amount: int) -> void:
	float_text(monster.position, str(amount), Color("fff3c4"))


func _on_monster_died(monster: CharacterBody2D) -> void:
	var reward := int(monster.data["xp_reward"])
	if not character.stats.is_dead():
		character.stats.gain_xp(reward)
		hud.notify("%s defeated  +%d XP" % [monster.data["name"], reward])
	drops.scatter(LootRoller.roll(monster.data["loot"], _rng), monster.position)


func _on_leveled_up(level: int) -> void:
	hud.show_banner("Level %d!" % level)
	float_text(player.position, "LEVEL UP", Color("e2ac3e"))


func _on_drop_confirmed(index: int) -> void:
	var stack := character.take_stack(index)
	if not stack.is_empty():
		drops.spawn(stack["id"], stack["count"], player.position)


func float_text(at: Vector2, text: String, color: Color) -> void:
	var floating := FloatingText.new()
	floating.setup(text, color)
	floating.position = at + Vector2(0, -20)
	world.effects.add_child(floating)
