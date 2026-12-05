extends SceneTree
## Client-side message validation. Needs no server.
##   godot --headless --path client --script res://tests/test_protocol.gd

const Protocol := preload("res://scripts/net/protocol.gd")

var _failures := 0


func _initialize() -> void:
	var encoded: Dictionary = JSON.parse_string(Protocol.encode({"text": "hi"}))
	_check(int(encoded["v"]) == Protocol.VERSION, "outgoing messages carry the version")
	var player := {"v": 1, "player": {"sid": "a", "name": "n", "x": 1.0, "y": 2.0, "facing": 0}}
	_check(not Protocol.decode(Protocol.OP_PLAYER_JOIN, JSON.stringify(player)).is_empty(), "valid join accepted")
	var rows := {"v": 1, "players": [["a", 1.0, 2.0, 0, 1]]}
	_check(not Protocol.decode(Protocol.OP_SNAPSHOT, JSON.stringify(rows)).is_empty(), "valid snapshot accepted")
	for bad: String in ["", "nonsense", "[]", "{\"v\":2,\"sid\":\"a\"}", "{\"sid\":\"a\"}"]:
		_check(Protocol.decode(Protocol.OP_PLAYER_LEAVE, bad).is_empty(), "rejected: %s" % bad)
	_check(Protocol.decode(Protocol.OP_SNAPSHOT, "{\"v\":1,\"players\":[[\"a\",\"x\",0,0,0]]}").is_empty(),
		"snapshot with wrong types rejected")
	_check(Protocol.decode(999, "{\"v\":1}").is_empty(), "unknown op rejected")
	print("FAILED: %d" % _failures if _failures else "All tests passed")
	quit(1 if _failures else 0)


func _check(passed: bool, label: String) -> void:
	print("%s  %s" % ["PASS" if passed else "FAIL", label])
	if not passed:
		_failures += 1
