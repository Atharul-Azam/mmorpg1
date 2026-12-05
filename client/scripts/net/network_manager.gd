extends Node
## Owns the Nakama client and the single socket, and tracks the connection state.

signal state_changed(state: State, message: String)
signal session_expired

enum State { DISCONNECTED, CONNECTING, CONNECTED }

const NetConfig := preload("res://scripts/net/net_config.gd")
const AuthManager := preload("res://scripts/net/auth_manager.gd")
const MatchManager := preload("res://scripts/net/match_manager.gd")

const HTTP_TIMEOUT := 5
const CONNECT_TIMEOUT := 5
const JOIN_TIMEOUT := 20.0
const SILENCE_TIMEOUT := 6.0

var state: State = State.DISCONNECTED
var auth: AuthManager
var match_manager := MatchManager.new()
var client: NakamaClient
var _socket: NakamaSocket
## Kept until the next connect so pending SDK calls can finish safely.
var _closed_socket: NakamaSocket
var _attempt := 0
var _waited := 0.0


func _ready() -> void:
	var config := NetConfig.new()
	config.load_file()
	# Log errors only: the SDK's debug level would print tokens.
	client = Nakama.create_client(config.server_key, config.host, config.port, config.scheme,
		HTTP_TIMEOUT, NakamaLogger.LOG_LEVEL.ERROR)
	client.auto_retry = false
	auth = AuthManager.new(client)
	match_manager.snapshot_received.connect(func(_rows: Array) -> void: _waited = 0.0)


## Does nothing if already connecting or connected, so there is only ever one socket.
func connect_to_world() -> void:
	if state != State.DISCONNECTED:
		return
	_attempt += 1
	var attempt := _attempt
	_waited = 0.0
	_set_state(State.CONNECTING, "Connecting...")

	var check: AuthManager.SessionCheck = await auth.ensure_session()
	if attempt != _attempt:
		return
	if check == AuthManager.SessionCheck.EXPIRED:
		disconnect_from_world("Your session expired.")
		session_expired.emit()
		return
	if check == AuthManager.SessionCheck.UNREACHABLE:
		disconnect_from_world("Cannot reach the server.")
		return

	_closed_socket = null
	_socket = Nakama.create_socket_from(client)
	var socket := _socket
	# Pass the id, not the socket: a socket holding itself would never be freed.
	var id := socket.get_instance_id()
	socket.closed.connect(_on_socket_lost.bind(id))
	socket.connection_error.connect(func(_error: Variant) -> void: _on_socket_lost(id))
	var result: Variant = await socket.connect_async(auth.session, false, CONNECT_TIMEOUT)
	if attempt != _attempt:
		return
	if result.is_exception():
		disconnect_from_world("Could not connect to the server.")
		return

	match_manager.bind(socket)
	var problem: String = await match_manager.join(client, auth.session)
	if attempt != _attempt:
		return
	if problem != "":
		disconnect_from_world(problem)
		return
	_waited = 0.0
	_set_state(State.CONNECTED, "Connected")


## Safe to call in any state. Cancels a connection attempt in progress.
func disconnect_from_world(message := "Disconnected") -> void:
	_attempt += 1
	match_manager.unbind()
	if _socket != null:
		_closed_socket = _socket
		_socket = null
		_closed_socket.close()
	_set_state(State.DISCONNECTED, message)


func logout() -> void:
	disconnect_from_world("Signed out")
	await auth.logout()


func _process(delta: float) -> void:
	if state == State.DISCONNECTED:
		return
	_waited += delta
	if state == State.CONNECTING and _waited > JOIN_TIMEOUT:
		disconnect_from_world("Connection timed out.")
	elif state == State.CONNECTED and _waited > SILENCE_TIMEOUT:
		disconnect_from_world("Connection lost.")


func _exit_tree() -> void:
	if _socket != null:
		_socket.close()


func _on_socket_lost(id: int) -> void:
	# Deferred so the socket is not torn down from inside its own signal.
	if _socket != null and _socket.get_instance_id() == id:
		disconnect_from_world.call_deferred("Connection lost.")


func _set_state(new_state: State, message: String) -> void:
	state = new_state
	state_changed.emit(new_state, message)
