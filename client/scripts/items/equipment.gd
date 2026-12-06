extends RefCounted
## Worn items. An item is either here or in the inventory, never both.

signal changed

const ItemDatabase := preload("res://scripts/items/item_database.gd")
const Inventory := preload("res://scripts/items/inventory.gd")
const SLOTS: Array[String] = ["weapon", "helmet", "chest"]

var _items: ItemDatabase
var _worn: Dictionary = {}


func _init(items: ItemDatabase) -> void:
	_items = items


func item_in(slot: String) -> String:
	return _worn.get(slot, "")


func equip(inventory: Inventory, index: int) -> bool:
	var stack := inventory.stack_at(index)
	if stack.is_empty():
		return false
	var id: String = stack["id"]
	var slot: String = _items.get_item(id).get("category", "")
	if not slot in SLOTS:
		return false
	var previous := item_in(slot)
	inventory.remove_at(index, 1)
	if previous != "" and inventory.add(previous, 1) > 0:
		inventory.add(id, 1)
		return false
	_worn[slot] = id
	changed.emit()
	return true


## Fails, leaving the item worn, when the inventory is full.
func unequip(slot: String, inventory: Inventory) -> bool:
	var id := item_in(slot)
	if id == "" or inventory.add(id, 1) > 0:
		return false
	_worn.erase(slot)
	changed.emit()
	return true


## Online play: mirror the server's worn items, given as {slot: id}.
func replace_all(worn: Dictionary) -> void:
	var next := {}
	for slot in SLOTS:
		var id: Variant = worn.get(slot)
		if id is String and _items.has_item(id):
			next[slot] = id
	if next != _worn:
		_worn = next
		changed.emit()


func total(stat: String) -> int:
	var sum := 0
	for id: String in _worn.values():
		sum += int(_items.get_item(id).get(stat, 0))
	return sum
