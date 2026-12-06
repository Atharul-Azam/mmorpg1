extends RefCounted
## Fixed number of slots holding stacks. Counts can never go negative.

signal changed

const ItemDatabase := preload("res://scripts/items/item_database.gd")
const SLOT_COUNT := 20

var _items: ItemDatabase
var _slots: Array[Dictionary] = []


func _init(items: ItemDatabase) -> void:
	_items = items
	for i in SLOT_COUNT:
		_slots.append({})


## A copy of the stack {"id", "count"}, or {} for an empty or invalid slot.
func stack_at(index: int) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT:
		return {}
	return _slots[index].duplicate()


func count_of(id: String) -> int:
	var total := 0
	for stack in _slots:
		if stack.get("id", "") == id:
			total += int(stack["count"])
	return total


## Adds as much as fits (existing stacks first) and returns what did not fit.
func add(id: String, count: int) -> int:
	if count <= 0:
		return 0
	if not _items.has_item(id):
		push_warning("Tried to add unknown item '%s'" % id)
		return count
	var limit: int = _items.get_item(id)["stack_limit"]
	var left := count
	for stack in _slots:
		if left > 0 and stack.get("id", "") == id:
			var moved := mini(left, limit - int(stack["count"]))
			stack["count"] = int(stack["count"]) + moved
			left -= moved
	for i in SLOT_COUNT:
		if left > 0 and _slots[i].is_empty():
			var moved := mini(left, limit)
			_slots[i] = {"id": id, "count": moved}
			left -= moved
	if left != count:
		changed.emit()
	return left


## Online play: mirror the server's slots. Entries are {"id", "count"} or null.
func replace_all(entries: Array) -> void:
	var slots: Array[Dictionary] = []
	for i in SLOT_COUNT:
		var entry: Variant = entries[i] if i < entries.size() else null
		var stack := {}
		if entry is Dictionary and entry.get("id") is String and _items.has_item(entry["id"]):
			var count := int(entry.get("count", 0))
			if count > 0:
				stack = {"id": entry["id"], "count": count}
		slots.append(stack)
	if slots != _slots:
		_slots = slots
		changed.emit()


## Removes up to `count` from one slot and returns how many were removed.
func remove_at(index: int, count: int) -> int:
	if count <= 0 or stack_at(index).is_empty():
		return 0
	var removed := mini(count, int(_slots[index]["count"]))
	_slots[index]["count"] = int(_slots[index]["count"]) - removed
	if int(_slots[index]["count"]) == 0:
		_slots[index] = {}
	changed.emit()
	return removed
