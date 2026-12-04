extends RefCounted
## Path finding and line checks on the map grid, for bodies with a 10x6 feet box.

const MapData := preload("res://scripts/world/map_data.gd")
const TILE := 16
const FEET_CORNERS: Array[Vector2] = [Vector2(-4.9, -5.9), Vector2(4.9, -5.9), Vector2(-4.9, -0.1), Vector2(4.9, -0.1)]
const BOX_CENTRE := Vector2(0, -3)

var _map: MapData
var _grid := AStarGrid2D.new()


func _init(map: MapData) -> void:
	_map = map
	_grid.region = Rect2i(Vector2i.ZERO, map.size)
	_grid.cell_size = Vector2(TILE, TILE)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for y in map.size.y:
		for x in map.size.x:
			if map.is_solid(Vector2i(x, y)):
				_grid.set_point_solid(Vector2i(x, y), true)


static func cell_of(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / TILE), floori(point.y / TILE))


## Where a body's origin goes to sit inside a cell.
static func feet_position(cell: Vector2i) -> Vector2:
	return Vector2(cell * TILE) + Vector2(8, 11)


## True if the feet box can slide straight from `from` to `to`.
func is_line_clear(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))
	for i in steps + 1:
		var point := from.lerp(to, float(i) / steps)
		for corner in FEET_CORNERS:
			if _map.is_solid(cell_of(point + corner)):
				return false
	return true


## The next point to walk to on the way around obstacles.
func next_waypoint(from: Vector2, to: Vector2) -> Vector2:
	var start := cell_of(from + BOX_CENTRE)
	var goal := cell_of(to + BOX_CENTRE)
	if _map.is_solid(start) or _map.is_solid(goal):
		return from
	var path: Array = _grid.get_id_path(start, goal)
	if path.size() < 2:
		return to
	var next := feet_position(path[1])
	return next if is_line_clear(from, next) else feet_position(path[0])
