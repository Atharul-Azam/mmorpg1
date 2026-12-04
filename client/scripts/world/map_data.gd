extends RefCounted
## Map layout and walkability, with no rendering. The same JSON files are meant
## to be read by the server later for movement validation.

const LEGEND_PATH := "res://maps/tile_legend.json"

var tile_size: int = 16
var size := Vector2i.ZERO
var spawn := Vector2i.ZERO
var _rows: Array = []
var _legend: Dictionary = {}


## Returns false and logs the reason if the files are missing or malformed.
func load_from(map_path: String) -> bool:
	var legend: Variant = _read_json(LEGEND_PATH)
	var data: Variant = _read_json(map_path)
	if not (legend is Dictionary and data is Dictionary):
		return false
	for key: String in ["tile_size", "spawn", "rows"]:
		if not data.has(key):
			push_error("Map %s is missing '%s'" % [map_path, key])
			return false
	_legend = legend
	_rows = data["rows"]
	if _rows.is_empty():
		push_error("Map %s has no rows" % map_path)
		return false
	tile_size = int(data["tile_size"])
	size = Vector2i(str(_rows[0]).length(), _rows.size())
	spawn = Vector2i(int(data["spawn"][0]), int(data["spawn"][1]))
	for y in size.y:
		var row := str(_rows[y])
		if row.length() != size.x:
			push_error("Map %s: row %d has the wrong width" % [map_path, y])
			return false
		for x in size.x:
			if not _legend.has(row[x]):
				push_error("Map %s: unknown tile '%s' at %d,%d" % [map_path, row[x], x, y])
				return false
	if is_solid(spawn):
		push_error("Map %s: spawn point is not walkable" % map_path)
		return false
	return true


func symbol_at(cell: Vector2i) -> String:
	return str(_rows[cell.y])[cell.x]


func tile_at(cell: Vector2i) -> Dictionary:
	return _legend[symbol_at(cell)]


## Everything outside the map counts as solid.
func is_solid(cell: Vector2i) -> bool:
	if not Rect2i(Vector2i.ZERO, size).has_point(cell):
		return true
	return tile_at(cell).get("solid", false)


func bounds() -> Rect2i:
	return Rect2i(Vector2i.ZERO, size * tile_size)


## Feet position that centres the player's collision box in the spawn tile.
func spawn_position() -> Vector2:
	return Vector2(spawn * tile_size) + Vector2(tile_size / 2.0, 11.0)


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("Missing file: %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		push_error("Invalid JSON: %s" % path)
	return parsed
