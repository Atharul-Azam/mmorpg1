extends RefCounted
## Monster definitions loaded from data/monsters.json. Add new monsters there.

const JsonFile := preload("res://scripts/core/json_file.gd")
const PATH := "res://data/monsters.json"


static func load_all() -> Dictionary:
	return JsonFile.read_object(PATH)
