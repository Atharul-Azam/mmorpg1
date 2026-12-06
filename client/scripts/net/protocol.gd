extends RefCounted
## Network protocol, version 2. Keep in step with server/src/protocol.ts.

const VERSION := 2

const OP_INPUT := 1
const OP_CHAT := 2
const OP_HELLO := 3
const OP_ATTACK := 5
const OP_PICKUP := 6
const OP_ITEM_ACTION := 7

const OP_WELCOME := 101
const OP_SNAPSHOT := 102
const OP_PLAYER_JOIN := 103
const OP_PLAYER_LEAVE := 104
const OP_CHAT_MESSAGE := 105
const OP_ERROR := 106
const OP_MONSTER_SPAWNED := 107
const OP_MONSTER_STATE := 108
const OP_MONSTER_DAMAGED := 109
const OP_MONSTER_DIED := 110
const OP_MONSTER_ATTACK := 111
const OP_CHARACTER := 112
const OP_PLAYER_ATTACK := 113
const OP_LOOT_SPAWNED := 114
const OP_LOOT_REMOVED := 115
const OP_XP := 116
const OP_PLAYER_RESPAWN := 117

## Required fields of the world messages that are plain strings and numbers.
const TEXT_FIELDS := {
	OP_MONSTER_DAMAGED: ["id", "by"], OP_MONSTER_DIED: ["id", "by"], OP_MONSTER_ATTACK: ["id", "sid"],
	OP_PLAYER_ATTACK: ["sid"], OP_LOOT_REMOVED: ["id", "by", "item"], OP_XP: ["monster"],
	OP_PLAYER_RESPAWN: ["sid"],
}
const NUMBER_FIELDS := {
	OP_MONSTER_DAMAGED: ["amount", "hp"], OP_MONSTER_DIED: [], OP_MONSTER_ATTACK: ["amount", "hp"],
	OP_PLAYER_ATTACK: ["facing"], OP_LOOT_REMOVED: ["amount", "remaining"], OP_XP: ["amount"],
	OP_PLAYER_RESPAWN: ["x", "y"],
}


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
			valid = body.get("sid") is String and _all_players(body.get("players")) \
				and _all(body.get("monsters"), _is_monster) and _all(body.get("drops"), _is_drop)
		OP_SNAPSHOT:
			# [sid, x, y, facing, moving, dead]
			valid = _all_rows(body.get("players"), 6)
		OP_PLAYER_JOIN:
			valid = _is_player(body.get("player"))
		OP_PLAYER_LEAVE:
			valid = body.get("sid") is String
		OP_CHAT_MESSAGE:
			valid = body.get("name") is String and body.get("text") is String and _is_number(body.get("ts"))
		OP_ERROR:
			valid = body.get("code") is String and body.get("message") is String
		OP_MONSTER_SPAWNED:
			valid = _is_monster(body.get("monster"))
		OP_MONSTER_STATE:
			# [id, x, y, state, right]
			valid = _all_rows(body.get("monsters"), 5)
		OP_LOOT_SPAWNED:
			valid = _is_drop(body.get("drop"))
		OP_CHARACTER:
			valid = _has_numbers(body, ["level", "xp", "hp", "maxHp", "baseAttack", "baseDefense"]) \
				and body.get("inventory") is Array and body.get("equipment") is Dictionary
		_:
			valid = TEXT_FIELDS.has(op) and _has_text(body, TEXT_FIELDS[op]) \
				and _has_numbers(body, NUMBER_FIELDS[op])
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


static func _has_text(body: Dictionary, keys: Array) -> bool:
	for key: String in keys:
		if not body.get(key) is String:
			return false
	return true


static func _has_numbers(body: Dictionary, keys: Array) -> bool:
	for key: String in keys:
		if not _is_number(body.get(key)):
			return false
	return true


static func _is_monster(value: Variant) -> bool:
	return value is Dictionary and _has_text(value, ["id", "type"]) \
		and _has_numbers(value, ["x", "y", "hp", "maxHp", "state"]) and value.get("right") is bool


static func _is_drop(value: Variant) -> bool:
	return value is Dictionary and _has_text(value, ["id", "item"]) and _has_numbers(value, ["count", "x", "y"])


static func _all(value: Variant, check: Callable) -> bool:
	if not value is Array:
		return false
	for entry: Variant in value:
		if not check.call(entry):
			return false
	return true


## Rows are a string id followed by numbers.
static func _all_rows(value: Variant, size: int) -> bool:
	if not value is Array:
		return false
	for row: Variant in value:
		if not (row is Array and row.size() == size and row[0] is String):
			return false
		for i in range(1, size):
			if not _is_number(row[i]):
				return false
	return true
