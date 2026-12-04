extends Node
## Creates world drops and finds the one nearest the player.

const ItemDatabase := preload("res://scripts/items/item_database.gd")
const ItemDrop := preload("res://scripts/world/item_drop.gd")
const MapData := preload("res://scripts/world/map_data.gd")
const Navigation := preload("res://scripts/world/navigation.gd")

const PICKUP_RADIUS := 20.0

var _items: ItemDatabase
var _map: MapData
var _parent: Node2D


func setup(items: ItemDatabase, map: MapData, parent: Node2D) -> void:
	_items = items
	_map = map
	_parent = parent


func spawn(id: String, count: int, at: Vector2) -> ItemDrop:
	if count <= 0 or not _items.has_item(id):
		return null
	var drop := ItemDrop.new()
	drop.position = at
	drop.add_to_group("item_drops")
	_parent.add_child(drop)
	drop.setup(id, count, load(_items.get_item(id)["icon"]))
	return drop


## Spreads several drops around a point, never into solid tiles.
func scatter(loot: Array[Dictionary], at: Vector2) -> void:
	for i in loot.size():
		var spot := at + Vector2.from_angle(TAU * i / loot.size()) * (8.0 if loot.size() > 1 else 0.0)
		if _map.is_solid(Navigation.cell_of(spot + Navigation.BOX_CENTRE)):
			spot = at
		spawn(loot[i]["id"], loot[i]["count"], spot)


func nearest(point: Vector2) -> ItemDrop:
	var best: ItemDrop = null
	var best_distance := PICKUP_RADIUS
	for node in get_tree().get_nodes_in_group("item_drops"):
		var drop := node as ItemDrop
		if drop == null or drop.collected:
			continue
		var distance := drop.position.distance_to(point)
		if distance <= best_distance:
			best = drop
			best_distance = distance
	return best
