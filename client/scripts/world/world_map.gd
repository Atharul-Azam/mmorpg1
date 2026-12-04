extends Node2D
## Builds the visible map and its collision shapes from MapData.

const MapData := preload("res://scripts/world/map_data.gd")
const ATLAS := preload("res://assets/tiles/grassland_tiles.png")
const PROP_TEXTURES := {
	"tree": preload("res://assets/props/tree.png"),
	"rock": preload("res://assets/props/rock.png"),
	"bush": preload("res://assets/props/bush.png"),
	"fence": preload("res://assets/props/fence.png"),
	"sign": preload("res://assets/props/sign.png"),
}

@onready var ground: TileMapLayer = $Ground
@onready var solids: StaticBody2D = $Solids
## Y-sorted parent for props and characters.
@onready var entities: Node2D = $Entities
@onready var effects: Node2D = $Effects

var map: MapData


func load_map(path: String) -> bool:
	var data := MapData.new()
	if not data.load_from(path):
		return false
	map = data
	_build_ground()
	_build_props()
	_build_collision()
	return true


func _build_ground() -> void:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(map.tile_size, map.tile_size)
	var source := TileSetAtlasSource.new()
	source.texture = ATLAS
	source.texture_region_size = tile_set.tile_size
	for column in int(ATLAS.get_width() / float(map.tile_size)):
		source.create_tile(Vector2i(column, 0))
	var source_id := tile_set.add_source(source)
	ground.tile_set = tile_set

	for y in map.size.y:
		for x in map.size.x:
			var cell := Vector2i(x, y)
			ground.set_cell(cell, source_id, Vector2i(_ground_column(cell), 0))


## Water uses its shore tile where land lies directly above it.
func _ground_column(cell: Vector2i) -> int:
	var tile := map.tile_at(cell)
	if tile.has("shore") and cell.y > 0:
		var above := map.symbol_at(cell + Vector2i.UP)
		if above != map.symbol_at(cell) and above != "b":
			return int(tile["shore"])
	return int(tile["ground"])


func _build_props() -> void:
	for y in map.size.y:
		for x in map.size.x:
			var tile := map.tile_at(Vector2i(x, y))
			if not tile.has("prop"):
				continue
			var sprite := Sprite2D.new()
			sprite.texture = PROP_TEXTURES[tile["prop"]]
			sprite.centered = false
			sprite.offset = Vector2(-sprite.texture.get_width() / 2.0, -sprite.texture.get_height())
			sprite.position = Vector2((x + 0.5) * map.tile_size, (y + 1) * map.tile_size - 1)
			entities.add_child(sprite)


## One rectangle per horizontal run of solid tiles, so collision matches
## MapData.is_solid() exactly and there are no seams to snag on within a row.
func _build_collision() -> void:
	for y in map.size.y:
		var start := -1
		for x in map.size.x + 1:
			var solid := x < map.size.x and map.is_solid(Vector2i(x, y))
			if solid and start < 0:
				start = x
			elif not solid and start >= 0:
				_add_box(Rect2(start, y, x - start, 1))
				start = -1


func _add_box(cells: Rect2) -> void:
	var shape := RectangleShape2D.new()
	shape.size = cells.size * map.tile_size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.position = cells.get_center() * map.tile_size
	solids.add_child(collider)
