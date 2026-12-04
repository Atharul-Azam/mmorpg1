extends RefCounted
## Item definitions loaded from data/items.json.

const JsonFile := preload("res://scripts/core/json_file.gd")
const PATH := "res://data/items.json"

var _items: Dictionary = {}


func load_items() -> bool:
	_items = JsonFile.read_object(PATH)
	for id: String in _items:
		var item: Dictionary = _items[id]
		item["id"] = id
		item["stack_limit"] = maxi(1, int(item.get("stack_limit", 1)))
		for key: String in ["attack_bonus", "defense_bonus", "heal"]:
			item[key] = int(item.get(key, 0))
	return not _items.is_empty()


func has_item(id: String) -> bool:
	return _items.has(id)


## Returns an empty Dictionary for unknown ids.
func get_item(id: String) -> Dictionary:
	return _items.get(id, {})
