extends Node
## Connects the network to the running game while playing online. Monsters,
## combat, loot and progression stay local to each client.

signal logout_requested

const NetworkManager := preload("res://scripts/net/network_manager.gd")
const ChatManager := preload("res://scripts/net/chat_manager.gd")
const PlayerSync := preload("res://scripts/net/player_sync.gd")
const RemotePlayer := preload("res://scripts/net/remote_player.gd")
const NameTag := preload("res://scripts/net/name_tag.gd")
const OnlineUi := preload("res://scripts/ui/online_ui.gd")

var _game: Node2D
var _network: NetworkManager
var _chat: ChatManager
var _sync: PlayerSync
var _ui: OnlineUi
var _remotes: Dictionary = {}
var _names: Dictionary = {}
var _own_sid := ""
var _own_tag: NameTag


## Call after both this node and the game are in the tree.
func setup(game: Node2D, network: NetworkManager) -> void:
	_game = game
	_network = network
	var match_manager := network.match_manager
	_chat = ChatManager.new(match_manager)
	_sync = PlayerSync.new()
	add_child(_sync)
	_sync.setup(game.player, match_manager)
	_own_tag = NameTag.new()
	game.player.add_child(_own_tag)
	_own_tag.setup(network.auth.session.username, Color("e2ac3e"))

	_ui = OnlineUi.new()
	add_child(_ui)
	_ui.setup()
	_ui.chat_submitted.connect(_chat.submit)
	_ui.reconnect_pressed.connect(network.connect_to_world)
	_ui.logout_pressed.connect(func() -> void: logout_requested.emit())
	_chat.line_added.connect(_ui.add_line)
	game.inventory_ui.toggled.connect(_ui.set_chat_hidden)

	match_manager.welcomed.connect(_on_welcomed)
	match_manager.snapshot_received.connect(_on_snapshot)
	match_manager.player_joined.connect(_on_player_joined)
	match_manager.player_left.connect(_on_player_left)
	match_manager.server_error.connect(_on_server_error)
	network.state_changed.connect(_on_state_changed)
	network.connect_to_world()


func _on_state_changed(state: NetworkManager.State, message: String) -> void:
	_ui.show_status(state, message)
	if state != NetworkManager.State.CONNECTED:
		_sync.active = false
	if state == NetworkManager.State.DISCONNECTED:
		_clear_remotes()
		_chat.add_notice(message)


func _on_welcomed(own_sid: String, players: Array) -> void:
	_own_sid = own_sid
	_clear_remotes()
	for player: Dictionary in players:
		if player["sid"] == own_sid:
			_sync.start(Vector2(player["x"], player["y"]))
		else:
			_add_remote(player)
	_chat.add_notice("Joined the meadow (%d online)." % players.size())


func _on_snapshot(rows: Array) -> void:
	for row: Array in rows:
		var at := Vector2(row[1], row[2])
		if row[0] == _own_sid:
			_sync.correct(at)
		elif _remotes.has(row[0]):
			_remotes[row[0]].push_state(at, int(row[3]), int(row[4]) == 1)


func _on_player_joined(player: Dictionary) -> void:
	if player["sid"] == _own_sid:
		return
	_add_remote(player)
	_chat.add_notice("%s arrived." % player["name"])


func _on_player_left(sid: String) -> void:
	if not _remotes.has(sid):
		return
	_remotes[sid].queue_free()
	_remotes.erase(sid)
	_chat.add_notice("%s left." % _names.get(sid, "Someone"))
	_names.erase(sid)


func _on_server_error(code: String, message: String) -> void:
	_chat.add_notice(message)
	if code == "replaced" or code == "server_shutdown":
		_network.disconnect_from_world.call_deferred(message)


func _add_remote(player: Dictionary) -> void:
	var sid: String = player["sid"]
	if _remotes.has(sid):
		return
	var remote := RemotePlayer.new()
	remote.setup(player["name"], Vector2(player["x"], player["y"]), int(player["facing"]))
	_game.world.entities.add_child(remote)
	_remotes[sid] = remote
	_names[sid] = player["name"]


func _clear_remotes() -> void:
	for sid: String in _remotes:
		_remotes[sid].queue_free()
	_remotes.clear()
	_names.clear()
