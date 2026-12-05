extends RefCounted
## World chat: sending, and formatting what arrives. The server enforces limits.

signal line_added(line: String)

const Protocol := preload("res://scripts/net/protocol.gd")
const MatchManager := preload("res://scripts/net/match_manager.gd")
const MAX_LENGTH := 200

var _match: MatchManager


func _init(match_manager: MatchManager) -> void:
	_match = match_manager
	_match.chat_received.connect(_on_chat_received)


func submit(text: String) -> void:
	var message := text.strip_edges().left(MAX_LENGTH)
	if message.is_empty():
		return
	if _match.match_id == "":
		line_added.emit("* Not connected.")
		return
	_match.send(Protocol.OP_CHAT, {"text": message})


func add_notice(text: String) -> void:
	line_added.emit("* " + text)


func _on_chat_received(sender: String, text: String, unix_ms: float) -> void:
	var bias: int = Time.get_time_zone_from_system()["bias"]
	var time := Time.get_time_dict_from_unix_time(int(unix_ms / 1000.0) + bias * 60)
	line_added.emit("%02d:%02d %s: %s" % [time["hour"], time["minute"], sender, text])
