extends Node
## The local player's network state: sends movement intent and corrects drift.
## The player moves immediately; the server's position wins when they disagree.

const Protocol := preload("res://scripts/net/protocol.gd")
const MatchManager := preload("res://scripts/net/match_manager.gd")

const SEND_INTERVAL := 0.1
const SNAP_DISTANCE := 24.0
const SETTLE_AFTER := 0.35
const SETTLE_STEP := 2.0
const HISTORY_SECONDS := 1.0

var active := false
var _player: CharacterBody2D
var _match: MatchManager
var _seq := 0
var _last_sent := Vector2.ZERO
var _since_send := 0.0
var _idle_time := 0.0
var _clock := 0.0
var _ignore_until := 0.0
var _history: Array[Dictionary] = []


func setup(player: CharacterBody2D, match_manager: MatchManager) -> void:
	_player = player
	_match = match_manager
	player.respawned.connect(_on_respawned)


## Called on joining: take the server's position.
func start(at: Vector2) -> void:
	_player.spawn_point = at
	if not _player.stats.is_dead():
		_teleport(at)
	_seq = 0
	_last_sent = Vector2.ZERO
	active = true


func correct(server_position: Vector2) -> void:
	if not active or _clock < _ignore_until or _player.stats.is_dead():
		return
	# The server runs slightly behind, so compare with where we recently were.
	var closest := _player.position.distance_to(server_position)
	for sample in _history:
		closest = minf(closest, server_position.distance_to(sample["at"]))
	if closest > SNAP_DISTANCE:
		_teleport(server_position)
	elif _idle_time > SETTLE_AFTER:
		_player.position = _player.position.move_toward(server_position, SETTLE_STEP)


func _physics_process(delta: float) -> void:
	_clock += delta
	if not active:
		return
	var intent: Vector2 = _player.intent
	_idle_time = _idle_time + delta if intent == Vector2.ZERO else 0.0
	_history.append({"time": _clock, "at": _player.position})
	while not _history.is_empty() and _clock - float(_history[0]["time"]) > HISTORY_SECONDS:
		_history.pop_front()

	_since_send += delta
	if intent != _last_sent or _since_send >= SEND_INTERVAL:
		_seq += 1
		_since_send = 0.0
		_last_sent = intent
		_match.send(Protocol.OP_INPUT, {"seq": _seq, "x": clampf(intent.x, -1.0, 1.0), "y": clampf(intent.y, -1.0, 1.0)})


func _teleport(at: Vector2) -> void:
	_player.position = at
	_player.camera.reset_smoothing()
	_history.clear()


func _on_respawned() -> void:
	if active:
		_history.clear()
		_ignore_until = _clock + 0.5
		_match.send(Protocol.OP_RESPAWN, {})
