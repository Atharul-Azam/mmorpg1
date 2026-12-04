extends RefCounted
## Chooses where a monster may appear.

const MapData := preload("res://scripts/world/map_data.gd")
const Navigation := preload("res://scripts/world/navigation.gd")
const NO_CELL := Vector2i(-1, -1)


## A random walkable cell in `area` at least `min_distance` pixels from `avoid`.
static func pick_cell(map: MapData, area: Rect2i, avoid: Vector2, min_distance: float,
		rng: RandomNumberGenerator) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if not map.is_solid(cell) and Navigation.feet_position(cell).distance_to(avoid) >= min_distance:
				candidates.append(cell)
	if candidates.is_empty():
		return NO_CELL
	return candidates[rng.randi_range(0, candidates.size() - 1)]
