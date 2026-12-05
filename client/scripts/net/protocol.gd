extends RefCounted
## Network protocol, version 1. Keep in step with server/src/protocol.ts.

const VERSION := 1

const OP_INPUT := 1
const OP_CHAT := 2
const OP_HELLO := 3
const OP_RESPAWN := 4

const OP_WELCOME := 101
const OP_SNAPSHOT := 102
const OP_PLAYER_JOIN := 103
const OP_PLAYER_LEAVE := 104
const OP_CHAT_MESSAGE := 105
const OP_ERROR := 106


static func encode(body: Dictionary) -> String:
	var message := body.duplicate()
	message["v"] = VERSION
	return JSON.stringify(message)


## Returns the checked message, or {} if it is malformed or from another version.
static func decode(op: int, text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var body: Dictionary = json.data
	if not _is_number(body.get("v")) or int(body["v"]) != VERSION:
		return {}
	var valid := false
	match op:
		OP_WELCOME:
			valid = body.get("sid") is String and _all_players(body.get("players"))
		OP_SNAPSHOT:
			valid = _all_rows(body.get("players"))
		OP_PLAYER_JOIN:
			valid = _is_player(body.get("player"))
		OP_PLAYER_LEAVE:
			valid = body.get("sid") is String
		OP_CHAT_MESSAGE:
			valid = body.get("name") is String and body.get("text") is String and _is_number(body.get("ts"))
		OP_ERROR:
			valid = body.get("code") is String and body.get("message") is String
	return body if valid else {}


static func _is_number(value: Variant) -> bool:
	return value is float or value is int


static func _is_player(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var player: Dictionary = value
	return player.get("sid") is String and player.get("name") is String \
		and _is_number(player.get("x")) and _is_number(player.get("y")) \
		and _is_number(player.get("facing"))


static func _all_players(value: Variant) -> bool:
	if not value is Array:
		return false
	for player: Variant in value:
		if not _is_player(player):
			return false
	return true


## Snapshot rows are [sid, x, y, facing, moving].
static func _all_rows(value: Variant) -> bool:
	if not value is Array:
		return false
	for row: Variant in value:
		if not (row is Array and row.size() == 5 and row[0] is String):
			return false
		for i in range(1, 5):
			if not _is_number(row[i]):
				return false
	return true
