extends SceneTree
## Client-side message validation. Needs no server.
##   godot --headless --path client --script res://tests/test_protocol.gd

const Protocol := preload("res://scripts/net/protocol.gd")

var _failures := 0


func _initialize() -> void:
	var encoded: Dictionary = JSON.parse_string(Protocol.encode({"text": "hi"}))
	_check(int(encoded["v"]) == Protocol.VERSION, "outgoing messages carry the version")
	var player := {"v": 2, "player": {"sid": "a", "name": "n", "x": 1.0, "y": 2.0, "facing": 0}}
	_accepts(Protocol.OP_PLAYER_JOIN, player)
	_accepts(Protocol.OP_SNAPSHOT, {"v": 2, "players": [["a", 1.0, 2.0, 0, 1, 0]]})
	var monster := {"id": "m1", "type": "slime", "x": 1.0, "y": 2.0, "hp": 30, "maxHp": 30, "state": 0, "right": false}
	var drop := {"id": "d1", "item": "gold_coins", "count": 3, "x": 1.0, "y": 2.0}
	_accepts(Protocol.OP_WELCOME, {"v": 2, "sid": "a", "players": [], "monsters": [monster], "drops": [drop]})
	_accepts(Protocol.OP_MONSTER_STATE, {"v": 2, "monsters": [["m1", 1.0, 2.0, 1, 0]]})
	_accepts(Protocol.OP_MONSTER_DAMAGED, {"v": 2, "id": "m1", "by": "a", "amount": 8, "hp": 22})
	_accepts(Protocol.OP_LOOT_SPAWNED, {"v": 2, "drop": drop})
	_accepts(Protocol.OP_CHARACTER, {"v": 2, "level": 1, "xp": 0, "hp": 100, "maxHp": 100, "baseAttack": 10,
		"baseDefense": 2, "inventory": [null], "equipment": {}})
	for bad: String in ["", "nonsense", "[]", "{\"v\":1,\"sid\":\"a\"}", "{\"sid\":\"a\"}"]:
		_check(Protocol.decode(Protocol.OP_PLAYER_LEAVE, bad).is_empty(), "rejected: %s" % bad)
	_rejects(Protocol.OP_SNAPSHOT, {"v": 2, "players": [["a", "x", 0, 0, 0, 0]]})
	_rejects(Protocol.OP_MONSTER_DAMAGED, {"v": 2, "id": "m1", "by": "a", "amount": "8", "hp": 22})
	_rejects(Protocol.OP_MONSTER_SPAWNED, {"v": 2, "monster": {"id": "m1"}})
	_rejects(Protocol.OP_CHARACTER, {"v": 2, "level": 1})
	_rejects(999, {"v": 2})
	print("FAILED: %d" % _failures if _failures else "All tests passed")
	quit(1 if _failures else 0)


func _accepts(op: int, body: Dictionary) -> void:
	_check(not Protocol.decode(op, JSON.stringify(body)).is_empty(), "accepted: op %d" % op)


func _rejects(op: int, body: Dictionary) -> void:
	_check(Protocol.decode(op, JSON.stringify(body)).is_empty(), "rejected: op %d" % op)


func _check(passed: bool, label: String) -> void:
	print("%s  %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
