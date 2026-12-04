extends RefCounted
## One character's stats, inventory and equipment, and the actions between them.

const ItemDatabase := preload("res://scripts/items/item_database.gd")
const Inventory := preload("res://scripts/items/inventory.gd")
const Equipment := preload("res://scripts/items/equipment.gd")
const PlayerStats := preload("res://scripts/stats/player_stats.gd")

var items: ItemDatabase
var stats: PlayerStats
var inventory: Inventory
var equipment: Equipment


func _init(database: ItemDatabase) -> void:
	items = database
	stats = PlayerStats.new()
	inventory = Inventory.new(database)
	equipment = Equipment.new(database)
	equipment.changed.connect(_apply_equipment)


func equip(index: int) -> bool:
	return not stats.is_dead() and equipment.equip(inventory, index)


func unequip(slot: String) -> bool:
	return not stats.is_dead() and equipment.unequip(slot, inventory)


## Drinks a potion. Nothing is consumed at full health.
func use(index: int) -> bool:
	var stack := inventory.stack_at(index)
	if stack.is_empty():
		return false
	var amount: int = items.get_item(stack["id"]).get("heal", 0)
	if stats.heal(amount) == 0:
		return false
	inventory.remove_at(index, 1)
	return true


## Removes a whole stack so it can be placed in the world.
func take_stack(index: int) -> Dictionary:
	var stack := inventory.stack_at(index)
	if stats.is_dead() or stack.is_empty():
		return {}
	inventory.remove_at(index, stack["count"])
	return stack


func _apply_equipment() -> void:
	stats.set_equipment_bonus(equipment.total("attack_bonus"), equipment.total("defense_bonus"))
