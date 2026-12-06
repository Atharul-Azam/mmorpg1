extends RefCounted
## Joins the world match and turns its messages into signals.

signal welcomed(own_sid: String, players: Array, monsters: Array, drops: Array)
signal snapshot_received(rows: Array)
signal player_joined(player: Dictionary)
signal player_left(sid: String)
signal chat_received(sender: String, text: String, unix_ms: float)
signal server_error(code: String, message: String)
## Monsters, loot, combat and character messages, already validated.
signal world_event(op: int, body: Dictionary)

const Protocol := preload("res://scripts/net/protocol.gd")

var match_id := ""
var _socket: NakamaSocket


func bind(socket: NakamaSocket) -> void:
	_socket = socket
	match_id = ""
	socket.received_match_state.connect(_on_match_state.bind(socket.get_instance_id()))


func unbind() -> void:
	_socket = null
	match_id = ""


## Returns "" on success or a message. Retries once if the match filled up meanwhile.
func join(client: NakamaClient, session: NakamaSession) -> String:
	var socket := _socket
	var reason := "Could not join a match."
	for attempt in 2:
		var rpc: Variant = await client.rpc_async(session, "find_match")
		if socket != _socket:
			return "Cancelled."
		if rpc.is_exception():
			return "Matchmaking failed: %s" % rpc.get_exception().message
		var found: Variant = JSON.parse_string(rpc.payload)
		if not (found is Dictionary and found.get("matchId") is String):
			return "The server sent an invalid reply."
		var joined: Variant = await socket.join_match_async(found["matchId"], {"v": str(Protocol.VERSION)})
		if socket != _socket:
			return "Cancelled."
		if not joined.is_exception():
			match_id = joined.match_id
			send(Protocol.OP_HELLO, {})
			return ""
		reason = "Could not join: %s" % joined.get_exception().message
	return reason


func send(op: int, body: Dictionary) -> void:
	if _socket == null or match_id == "" or not _socket.is_connected_to_host():
		return
	_socket.send_match_state_async(match_id, op, Protocol.encode(body))


func _on_match_state(data: Variant, socket_id: int) -> void:
	if _socket == null or _socket.get_instance_id() != socket_id or data.match_id != match_id:
		return
	var op: int = data.op_code
	var body := Protocol.decode(op, data.data)
	if body.is_empty():
		push_warning("Ignored an invalid server message (op %d)" % op)
		return
	match op:
		Protocol.OP_WELCOME:
			welcomed.emit(body["sid"], body["players"], body["monsters"], body["drops"])
		Protocol.OP_SNAPSHOT:
			snapshot_received.emit(body["players"])
		Protocol.OP_PLAYER_JOIN:
			player_joined.emit(body["player"])
		Protocol.OP_PLAYER_LEAVE:
			player_left.emit(body["sid"])
		Protocol.OP_CHAT_MESSAGE:
			chat_received.emit(body["name"], body["text"], float(body["ts"]))
		Protocol.OP_ERROR:
			server_error.emit(body["code"], body["message"])
		_:
			world_event.emit(op, body)
