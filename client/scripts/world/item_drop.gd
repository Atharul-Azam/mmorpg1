extends Node2D
## A stack of items lying in the world.

const Inventory := preload("res://scripts/items/inventory.gd")

var item_id := ""
var count := 0
var collected := false
## Set for drops owned by the server; those are only collected through it.
var server_id := ""


func setup(id: String, amount: int, icon: Texture2D) -> void:
	item_id = id
	count = amount
	var sprite := Sprite2D.new()
	sprite.texture = icon
	sprite.scale = Vector2(0.75, 0.75)
	sprite.position = Vector2(0, -6)
	add_child(sprite)


## Moves what fits into the inventory and returns that amount. Safe to call twice.
func collect_into(inventory: Inventory) -> int:
	if collected or count <= 0:
		return 0
	var left := inventory.add(item_id, count)
	var taken := count - left
	count = left
	if count == 0:
		collected = true
		queue_free()
	return taken
