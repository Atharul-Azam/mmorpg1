extends "res://scripts/stats/character.gd"
## The character while online. Its values are the server's; actions are only requests.

signal requested(action: Dictionary)

const ItemDatabase := preload("res://scripts/items/item_database.gd")

var _synced := false


func _init(database: ItemDatabase) -> void:
	super(database)


## Applies a CHARACTER message.
func apply(state: Dictionary) -> void:
	inventory.replace_all(state["inventory"])
	equipment.replace_all(state["equipment"])
	stats.apply_state(int(state["level"]), int(state["xp"]), int(state["hp"]), int(state["maxHp"]),
		int(state["baseAttack"]), int(state["baseDefense"]), _synced)
	_synced = true


func equip(index: int) -> bool:
	return _request_slot("equip", index)


## Returns true when asked; a refusal arrives as a server message.
func unequip(slot: String) -> bool:
	var id := equipment.item_in(slot)
	if stats.is_dead() or id == "":
		return false
	requested.emit({"action": "unequip", "slot": slot})
	return true


## Returns false only at full health, matching the offline message.
func use(index: int) -> bool:
	if stats.hp >= stats.max_hp:
		return false
	_request_slot("use", index)
	return true


## Nothing is removed here: the server drops the stack and sends it back as loot.
func take_stack(index: int) -> Dictionary:
	_request_slot("drop", index)
	return {}


func _request_slot(action: String, index: int) -> bool:
	var stack := inventory.stack_at(index)
	if stats.is_dead() or stack.is_empty():
		return false
	requested.emit({"action": action, "index": index, "item": stack["id"]})
	return true
